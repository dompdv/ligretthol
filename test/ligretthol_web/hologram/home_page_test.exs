defmodule LigrettholWeb.Hologram.HomePageTest do
  @moduledoc """
  Server-side tests of the Hologram home page command.
  """

  use ExUnit.Case, async: true

  alias Ligretthol.GameServer
  alias LigrettholWeb.Hologram.HomePage

  test "command :create_game creates a game and queues :game_created" do
    server = HomePage.command(:create_game, %{}, %Hologram.Server{})

    assert %{name: :game_created, params: %{game_id: game_id}} = server.next_action
    assert is_binary(game_id)
    assert GameServer.game_exists?(game_id)
  end
end
