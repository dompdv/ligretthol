defmodule LigrettholWeb.Hologram.SSRTest do
  @moduledoc """
  Feature tests over the real endpoint plug stack: Hologram pages are
  server-side rendered and the remaining Phoenix/LiveView routes keep working.
  """

  use ExUnit.Case, async: false
  import Phoenix.ConnTest

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
  alias Ligretthol.GameSupervisor

  @endpoint LigrettholWeb.Endpoint

  test "GET / serves the Hologram home page" do
    conn = get(build_conn(), "/")

    assert html_response(conn, 200) =~ "Démarrer une partie"
    assert conn.resp_body =~ "/hologram/page-LigrettholWeb.Hologram.HomePage"
  end

  test "GET /game/:id serves the Hologram waiting room for an existing game" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    GameServer.add_player(game_id, "alice")

    conn = get(build_conn(), "/game/#{game_id}")
    body = html_response(conn, 200)

    assert body =~ "Rejoindre la partie"
    assert body =~ "alice"
    assert body =~ "Libre"
    assert body =~ "copy-invitation-link"
    assert body =~ "/hologram/page-LigrettholWeb.Hologram.GamePage"
  end

  test "GET /game/:id redirects home when the game does not exist" do
    conn = get(build_conn(), "/game/unknown-game")

    assert redirected_to(conn) == "/"
  end

  test "GET /game/:game_id/:player_id serves the Hologram player page" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    {:ok, _game, player} = GameServer.add_player(game_id, "alice")
    GameServer.add_player(game_id, "bob")

    conn = get(build_conn(), "/game/#{game_id}/#{player.id}")
    body = html_response(conn, 200)

    assert body =~ "alice"
    assert body =~ "bob"
    assert body =~ "Démarrez le jeu"
    assert body =~ "/hologram/page-LigrettholWeb.Hologram.PlayerPage"
  end

  test "GET /game/:game_id/:player_id redirects to the lobby when the player is unknown" do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())

    conn = get(build_conn(), "/game/#{game_id}/unknown-player")

    assert redirected_to(conn) == "/game/#{game_id}"
  end

  test "GET /game/:id during a round shows the game read-only to the spectator" do
    unless Process.whereis(Hologram.PubSub) do
      start_supervised!({Phoenix.PubSub, name: Hologram.PubSub})
    end

    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    {:ok, _game, _alice} = GameServer.add_player(game_id, "alice")
    {:ok, _game, _bob} = GameServer.add_player(game_id, "bob")
    :ok = GameServer.start_game(game_id)

    # Wait for the countdown to end and the round to start.
    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated, %{game: playing}, []},
                   8_000

    assert GameState.state(playing) == :round_playing

    conn = get(build_conn(), "/game/#{game_id}")
    body = html_response(conn, 200)

    # The spectator sees the board: players in the sidebar, empty stacks.
    assert body =~ "Mode Spectateur"
    assert body =~ "alice"
    assert body =~ "bob"
    assert body =~ "Vide"

    # ...but cannot act: no join form, no start button once the game started.
    refute body =~ "Rejoindre la partie"
    refute body =~ "Démarrez le jeu"
  end
end
