defmodule LigrettholWeb.Hologram.ScreensFlowTest do
  @moduledoc """
  End-to-end journey across the three Hologram screens, driven the way the
  browser drives them: HTTP page loads through the real endpoint plug stack,
  the commands the client actions dispatch, and the Hologram realtime
  broadcasts that reconcile every connected screen.
  """

  use ExUnit.Case, async: false

  import Phoenix.ConnTest

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
  alias LigrettholWeb.Hologram.GamePage
  alias LigrettholWeb.Hologram.HomePage
  alias LigrettholWeb.Hologram.PlayerPage

  @endpoint LigrettholWeb.Endpoint

  setup do
    unless Process.whereis(Hologram.PubSub) do
      start_supervised!({Phoenix.PubSub, name: Hologram.PubSub})
    end

    :ok
  end

  test "home -> create -> lobby -> join -> player -> start -> play" do
    # Screen 1: the home page, served over HTTP by Hologram.Router.
    conn = get(build_conn(), "/")
    body = html_response(conn, 200)
    assert body =~ "Démarrer une partie"
    assert body =~ "/hologram/page-LigrettholWeb.Hologram.HomePage"

    # Click "Démarrer une partie": action :create_game dispatches command
    # :create_game, the server answers with action :game_created + game_id.
    assert %{next_command: %{name: :create_game}} =
             HomePage.action(:create_game, %{}, %Hologram.Component{})

    server = HomePage.command(:create_game, %{}, %Hologram.Server{})
    assert %{name: :game_created, params: %{game_id: game_id}} = server.next_action
    assert GameServer.game_exists?(game_id)

    # Screen 2: the waiting room, served over HTTP.
    conn = get(build_conn(), "/game/#{game_id}")
    body = html_response(conn, 200)
    assert body =~ "Rejoindre la partie"
    assert body =~ "Mode Spectateur"
    assert body =~ "/hologram/page-LigrettholWeb.Hologram.GamePage"

    # Join form submit: action :join_submitted -> command :join_game ->
    # action :join_succeeded -> put_page(PlayerPage).
    lobby = %Hologram.Component{props: %{game_id: game_id}}

    assert %{next_command: %{name: :join_game, params: %{pseudo: "alice"}}} =
             GamePage.action(:join_submitted, %{event: %{pseudo: "alice"}}, lobby)

    join_server =
      GamePage.command(:join_game, %{game_id: game_id, pseudo: "alice"}, %Hologram.Server{})

    assert %{name: :join_succeeded, params: %{player_id: player_id}} = join_server.next_action

    assert %{next_page: {PlayerPage, [game_id: ^game_id, player_id: ^player_id]}} =
             GamePage.action(:join_succeeded, %{player_id: player_id}, lobby)

    # Screen 3: the player page, served over HTTP once a second player joined.
    {:ok, _game, _bob} = GameServer.add_player(game_id, "bob")

    conn = get(build_conn(), "/game/#{game_id}/#{player_id}")
    body = html_response(conn, 200)
    assert body =~ "alice"
    assert body =~ "bob"
    assert body =~ "Démarrez le jeu"
    assert body =~ "/hologram/page-LigrettholWeb.Hologram.PlayerPage"

    # From here the screens live on the realtime channel: subscribe like a
    # connected page would, then start the game through the page's command.
    :ok = Phoenix.PubSub.subscribe(Hologram.PubSub, "hologram:channel:game:#{game_id}")

    assert %Hologram.Server{} =
             PlayerPage.command(
               :start_game,
               %{game_id: game_id, player_id: player_id},
               %Hologram.Server{}
             )

    assert_receive {:broadcast_action, {:game, ^game_id}, :countdown, %{value: 3, start: 3}, []}

    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated, %{game: pending}, []}
    assert GameState.state(pending) == :round_pending

    # The countdown ticks server-side for 3s, then the round starts and every
    # subscribed screen receives the :game_updated broadcast.
    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated, %{game: playing}, []},
                   8_000

    assert GameState.state(playing) == :round_playing

    # The player screen applies that broadcast in its :game_updated action.
    # The framework sets a page's params as its props; do the same by hand.
    {component, _server} =
      PlayerPage.init(
        %{game_id: game_id, player_id: player_id},
        %Hologram.Component{},
        %Hologram.Server{cid: "page"}
      )

    component = %{component | props: %{game_id: game_id, player_id: player_id}}

    assert component.state.game_state == :round_playing

    # A play (click or keyboard) dispatches a command; the resulting broadcast
    # reconciles the screen through the same :game_updated action.
    assert %Hologram.Server{} =
             PlayerPage.command(
               :show_three,
               %{game_id: game_id, player_id: player_id},
               %Hologram.Server{}
             )

    assert_receive {:broadcast_action, {:game, ^game_id}, :game_updated, %{game: updated}, []}

    component = PlayerPage.action(:game_updated, %{game: updated}, component)

    assert component.state.game == updated
    assert length(component.state.current_player_data.deck.displayed) == 3
    assert is_map(component.state.slot_animations)
  end
end
