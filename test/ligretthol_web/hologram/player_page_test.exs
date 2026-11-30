defmodule LigrettholWeb.Hologram.PlayerPageTest do
  @moduledoc """
  Server-side tests of the Hologram player page: init, middleware, commands
  and the client actions that are pure struct operations (testable directly).
  """

  use ExUnit.Case, async: true

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
  alias Ligretthol.GameSupervisor
  alias LigrettholWeb.Hologram.PlayerPage

  setup do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    {:ok, _game, player} = GameServer.add_player(game_id, "alice")
    %{game_id: game_id, player: player}
  end

  test "init/3 sets up the full view state and subscription", %{
    game_id: game_id,
    player: player
  } do
    {component, server} =
      PlayerPage.init(
        %{game_id: game_id, player_id: player.id},
        %Hologram.Component{},
        %Hologram.Server{cid: "page"}
      )

    assert component.state.game_state == :joining
    assert component.state.current_player.pseudo == "alice"
    assert component.state.current_player_data.player.id == player.id
    assert component.state.player_count == 1
    assert component.state.can_start == false
    assert map_size(component.state.stacks_data) == 16
    # public channel + private deck channel (put_subscription prepends)
    assert server.subscriptions == [
             {{:player, game_id, player.id}, "page"},
             {{:game, game_id}, "page"}
           ]

    assert component.state.revision == GameServer.get_revision(game_id)
    assert component.next_action.name == :tick
  end

  test "ensure_game_and_player redirects to home when the game is unknown" do
    server =
      PlayerPage.ensure_game_and_player(%Hologram.Server{path: "/game/nope/some-player"}, [])

    assert server.status == 302
    assert {"location", "/"} in Enum.to_list(server.response_headers)
  end

  test "ensure_game_and_player redirects to the lobby when the player is unknown", %{
    game_id: game_id
  } do
    server =
      PlayerPage.ensure_game_and_player(%Hologram.Server{path: "/game/#{game_id}/nope"}, [])

    assert server.status == 302
    assert {"location", "/game/#{game_id}"} in Enum.to_list(server.response_headers)
  end

  test "ensure_game_and_player passes when game and player exist", %{
    game_id: game_id,
    player: player
  } do
    server =
      PlayerPage.ensure_game_and_player(
        %Hologram.Server{path: "/game/#{game_id}/#{player.id}"},
        []
      )

    assert server.status == nil
  end

  test "play commands return the server unchanged and never crash on a dead game" do
    for command <- [
          :play_ligretto,
          :play_displayed,
          :show_three,
          :switch_stuck,
          :start_game,
          :start_next_round,
          :play_serie
        ] do
      params = %{game_id: "dead-game", player_id: "p", serie: 1}
      assert %Hologram.Server{} = PlayerPage.command(command, params, %Hologram.Server{})
    end
  end

  test "command :start_game starts the game when players are enough", %{game_id: game_id} do
    {:ok, _, _} = GameServer.add_player(game_id, "bob")

    assert %Hologram.Server{} =
             PlayerPage.command(
               :start_game,
               %{game_id: game_id, player_id: "x"},
               %Hologram.Server{}
             )

    assert GameServer.state(GameServer.get_game(game_id)) == :round_pending
  end

  test "command :play_serie outside the existing series answers :play_rejected directly", %{
    game_id: game_id,
    player: player
  } do
    # In :joining there are no series, so the play is refused server-side and
    # the command reply carries the rejection instead of waiting for a
    # broadcast.
    server =
      PlayerPage.command(
        :play_serie,
        %{game_id: game_id, player_id: player.id, serie: 1},
        %Hologram.Server{}
      )

    assert %{name: :play_rejected} = server.next_action
  end

  test "command :switch_stuck answers directly with the sanitized game, own deck and revision", %{
    game_id: game_id,
    player: player
  } do
    server =
      PlayerPage.command(
        :switch_stuck,
        %{game_id: game_id, player_id: player.id},
        %Hologram.Server{}
      )

    assert %{name: :game_updated, params: %{game: public, my_deck: _my_deck, revision: revision}} =
             server.next_action

    assert public.id == game_id
    assert revision == GameServer.get_revision(game_id)
  end

  test "command :refresh_state answers nothing when the client is up to date", %{
    game_id: game_id,
    player: player
  } do
    server =
      PlayerPage.command(
        :refresh_state,
        %{game_id: game_id, player_id: player.id, since: GameServer.get_revision(game_id)},
        %Hologram.Server{}
      )

    assert server.next_action == nil
  end

  test "command :refresh_state resyncs when the client revision is stale", %{
    game_id: game_id,
    player: player
  } do
    server =
      PlayerPage.command(
        :refresh_state,
        %{game_id: game_id, player_id: player.id, since: 0},
        %Hologram.Server{}
      )

    assert %{name: :game_updated, params: %{game: _game, revision: revision}} = server.next_action
    assert revision == GameServer.get_revision(game_id)
  end

  test "action :tick schedules the next tick and asks for updates since the current revision", %{
    game_id: game_id,
    player: player
  } do
    component =
      %Hologram.Component{props: %{game_id: game_id, player_id: player.id}}
      |> Hologram.Component.put_state(:revision, 42)

    result = PlayerPage.action(:tick, %{}, component)

    assert result.next_command.name == :refresh_state
    assert result.next_command.params == %{game_id: game_id, player_id: player.id, since: 42}
    assert result.next_action.name == :tick
  end

  test "action :my_deck_updated merges the private deck into the public game", %{
    game_id: game_id,
    player: player
  } do
    {component, _server} =
      PlayerPage.init(
        %{game_id: game_id, player_id: player.id},
        %Hologram.Component{},
        %Hologram.Server{cid: "page"}
      )

    # The framework sets a page's params as its props; do the same by hand.
    component = %{component | props: %{game_id: game_id, player_id: player.id}}

    fake_deck = %{deck: [{player.id, :red, 1}], ligretto: [], displayed: [], series: %{}}

    component =
      PlayerPage.action(:my_deck_updated, %{deck: fake_deck, revision: 99}, component)

    assert component.state.my_deck == fake_deck
    assert component.state.revision == 99
    assert GameState.get_player_deck(component.state.game, player.id) == fake_deck
  end

  test "action :play_serie dispatches a command with game_id, player_id and serie", %{
    game_id: game_id,
    player: player
  } do
    component = %Hologram.Component{props: %{game_id: game_id, player_id: player.id}}

    result = PlayerPage.action(:play_serie, %{serie: 3}, component)

    assert result.next_command.name == :play_serie
    assert result.next_command.params == %{game_id: game_id, player_id: player.id, serie: 3}
  end
end
