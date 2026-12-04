defmodule Ligretthol.GameServerBroadcastTest do
  @moduledoc """
  Tests that `Ligretthol.GameServer` emits game updates and countdowns on the
  Hologram realtime channel `{:game, game_id}`.
  """

  use ExUnit.Case, async: false

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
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

  test "add_player/2 emits :game_updated with a revision on the Hologram channel" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())

    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    assert {:ok, _game, _player} = GameServer.add_player(game_id, "bob")

    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated,
                    %{game: game, revision: revision}, []}

    assert game.id == game_id
    assert revision == GameServer.get_revision(game_id)
  end

  test "broadcast/1 sends the sanitized game publicly and each real deck on its private channel" do
    game_id = Ligretthol.UUID.uuid4()

    {:ok, game, alice} = GameState.new(game_id) |> GameState.add_player("alice")
    {:ok, game, _bob} = GameState.add_player(game, "bob")
    game = game |> GameState.start_game() |> GameState.start_new_round()
    game = GameState.show_three(game, alice.id)

    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    :ok =
      Phoenix.PubSub.subscribe(
        Hologram.PubSub,
        "hologram:channel:player:#{game_id}:#{alice.id}"
      )

    _ = GameServer.broadcast(%GameServer{game_state: game, revision: 7})

    # Public channel: hidden cards are masked, pile lengths preserved.
    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated,
                    %{game: public, revision: 7}, []}

    public_deck = GameState.get_player_deck(public, alice.id)
    assert Enum.all?(public_deck.deck, &(&1 == :hidden))
    assert length(public_deck.ligretto) == 10
    assert tl(public_deck.ligretto) |> Enum.all?(&(&1 == :hidden))

    # Private channel: the player's real deck, full hand included.
    assert_receive {:broadcast_action, {:player, ^game_id, player_id}, :my_deck_updated,
                    %{deck: deck, revision: 7}, []}

    assert player_id == alice.id
    assert deck == GameState.get_player_deck(game, alice.id)
    assert length(deck.displayed) == 3
    assert deck.deck != []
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
