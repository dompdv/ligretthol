defmodule LigrettholWeb.Hologram.PlayerPageTest do
  @moduledoc """
  Server-side tests of the Hologram player page: init, middleware, commands
  and the client actions that are pure struct operations (testable directly).
  """

  use ExUnit.Case, async: true

  alias Ligretthol.GameServer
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
    assert server.subscriptions == [{{:game, game_id}, "page"}]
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

  test "action :key_pressed maps keys to play commands", %{game_id: game_id, player: player} do
    component = %Hologram.Component{props: %{game_id: game_id, player_id: player.id}}

    for {key, name, serie} <- [
          {"i", :play_ligretto, nil},
          {"O", :play_displayed, nil},
          {"p", :show_three, nil},
          {"a", :play_serie, 1},
          {"T", :play_serie, 5}
        ] do
      result = PlayerPage.action(:key_pressed, %{event: %{key: key}}, component)

      assert result.next_action.name == if(serie, do: :play_serie, else: name)

      if serie do
        assert result.next_action.params == %{serie: serie}
      end
    end
  end

  test "action :key_pressed ignores unmapped keys", %{game_id: game_id, player: player} do
    component = %Hologram.Component{props: %{game_id: game_id, player_id: player.id}}

    result = PlayerPage.action(:key_pressed, %{event: %{key: "x"}}, component)

    assert result.next_action == nil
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
