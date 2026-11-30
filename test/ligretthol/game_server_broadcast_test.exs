defmodule Ligretthol.GameServerBroadcastTest do
  @moduledoc """
  Tests that `Ligretthol.GameServer` emits game updates and countdowns on the
  Hologram realtime channel `{:game, game_id}`.
  """

  use ExUnit.Case, async: false

  alias Ligretthol.GameServer
  alias Ligretthol.GameSupervisor

  # Hologram's own PubSub is normally started by Hologram.Test.setup/0 in the
  # test helper; this keeps the test self-sufficient if that ever changes.
  # The topic string and message shape below are Hologram internals: they are
  # asserted on purpose, as a canary for breaking changes across upgrades.
  setup do
    unless Process.whereis(Hologram.PubSub) do
      start_supervised!({Phoenix.PubSub, name: Hologram.PubSub})
    end

    :ok
  end

  test "add_player/2 emits :game_updated on the Hologram channel" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())

    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    assert {:ok, _game, _player} = GameServer.add_player(game_id, "bob")

    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated, %{game: game}, []}
    assert game.id == game_id
  end

  test "start_game/1 emits :countdown on the Hologram channel" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    {:ok, _, _} = GameServer.add_player(game_id, "alice")
    {:ok, _, _} = GameServer.add_player(game_id, "bob")

    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    assert :ok = GameServer.start_game(game_id)

    assert_receive {:broadcast_action, {:game, ^game_id}, :countdown, %{value: 3, start: 3}, []}
  end
end
