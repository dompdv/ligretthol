defmodule LigrettholWeb.Hologram.SSRTest do
  @moduledoc """
  Feature tests over the real endpoint plug stack: Hologram pages are
  server-side rendered and the remaining Phoenix/LiveView routes keep working.
  """

  use ExUnit.Case, async: false
  import Phoenix.ConnTest

  alias Ligretthol.GameServer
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
end
