defmodule LigrettholWeb.Hologram.GamePageTest do
  @moduledoc """
  Server-side tests of the Hologram game (waiting room) page.
  """

  use ExUnit.Case, async: true

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
  alias Ligretthol.GameSupervisor
  alias LigrettholWeb.Hologram.GamePage

  setup do
    {:ok, game_id} = GameSupervisor.create_game(Ligretthol.UUID.uuid4())
    %{game_id: game_id}
  end

  test "init/3 on an existing game sets up lobby state and subscription", %{game_id: game_id} do
    {component, server} =
      GamePage.init(%{game_id: game_id}, %Hologram.Component{}, %Hologram.Server{cid: "page"})

    assert component.state.game_state == :joining
    assert component.state.player_count == 0
    assert length(component.state.slots) == 4
    assert Enum.all?(component.state.slots, &is_nil/1)
    assert component.state.game_id_short == String.slice(game_id, 0, 8)
    assert String.ends_with?(component.state.invite_url, "/game/" <> game_id)
    assert server.subscriptions == [{{:game, game_id}, "page"}]
  end

  test "init/3 on an unknown game falls back to a :not_found state" do
    component = GamePage.init(%{game_id: "unknown"}, %Hologram.Component{}, %Hologram.Server{})

    assert component.state.game_state == :not_found
  end

  test "command :join_game adds the player and queues :join_succeeded", %{game_id: game_id} do
    server =
      GamePage.command(:join_game, %{game_id: game_id, pseudo: "bob"}, %Hologram.Server{})

    assert %{name: :join_succeeded, params: %{player_id: player_id}} = server.next_action
    assert is_binary(player_id)

    game = GameServer.get_game(game_id)
    assert [%{pseudo: "bob"}] = GameServer.players_full(game)
  end

  test "command :join_game with a taken pseudo queues :join_failed", %{game_id: game_id} do
    GamePage.command(:join_game, %{game_id: game_id, pseudo: "bob"}, %Hologram.Server{})

    server =
      GamePage.command(:join_game, %{game_id: game_id, pseudo: "bob"}, %Hologram.Server{})

    assert %{name: :join_failed, params: %{reason: "Ce pseudo est déjà pris"}} =
             server.next_action
  end

  test "command :join_game on a full game queues :join_failed", %{game_id: game_id} do
    for i <- 1..4, do: GameServer.add_player(game_id, "player-#{i}")

    server = GamePage.command(:join_game, %{game_id: game_id, pseudo: "bob"}, %Hologram.Server{})

    assert %{name: :join_failed, params: %{reason: "Le jeu est complet"}} = server.next_action
  end

  test "command :join_game on a dead game queues :join_failed instead of crashing" do
    server =
      GamePage.command(:join_game, %{game_id: "dead-game", pseudo: "bob"}, %Hologram.Server{})

    assert %{name: :join_failed, params: %{reason: "Jeu non trouvé"}} = server.next_action
  end

  test "command :refresh_state re-derives the lobby state from the game", %{game_id: game_id} do
    GameServer.add_player(game_id, "alice")

    server = GamePage.command(:refresh_state, %{game_id: game_id}, %Hologram.Server{})

    assert %{name: :game_updated, params: %{game: game, revision: revision}} = server.next_action
    assert [%{pseudo: "alice"}] = GameServer.players_full(game)
    assert revision == GameServer.get_revision(game_id)
  end

  test "command :refresh_state answers nothing when the client revision is current", %{
    game_id: game_id
  } do
    server =
      GamePage.command(
        :refresh_state,
        %{game_id: game_id, since: GameServer.get_revision(game_id)},
        %Hologram.Server{}
      )

    assert server.next_action == nil
  end

  test "action :game_updated stores the sanitized game and its revision", %{game_id: game_id} do
    {component, _server} =
      GamePage.init(%{game_id: game_id}, %Hologram.Component{}, %Hologram.Server{cid: "page"})

    game = GameState.public_game(GameServer.get_game(game_id))

    component = GamePage.action(:game_updated, %{game: game, revision: 12}, component)

    assert component.state.game == game
    assert component.state.revision == 12
    assert component.state.game_state == :joining
  end

  test "command :refresh_state on a dead game queues :game_not_found" do
    server = GamePage.command(:refresh_state, %{game_id: "dead-game"}, %Hologram.Server{})

    assert %{name: :game_not_found, params: %{}} = server.next_action
  end

  test "command :join_game is refused once the game has started", %{game_id: game_id} do
    GameServer.add_player(game_id, "alice")
    :ok = GameServer.start_game(game_id)
    assert GameServer.state(GameServer.get_game(game_id)) == :round_pending

    server = GamePage.command(:join_game, %{game_id: game_id, pseudo: "bob"}, %Hologram.Server{})

    assert %{name: :join_failed, params: %{reason: "La partie a déjà commencé"}} =
             server.next_action

    # the spectator did not become a player
    assert [%{pseudo: "alice"}] = GameServer.players_full(GameServer.get_game(game_id))
  end

  test "init/3 sets up an empty animation map for the spectator board", %{game_id: game_id} do
    {component, _server} =
      GamePage.init(%{game_id: game_id}, %Hologram.Component{}, %Hologram.Server{cid: "page"})

    assert component.state.slot_animations == %{}
    assert map_size(component.state.stacks_data) == 16
    assert component.state.other_players_data == []
  end

  test "action :game_updated on a playing game derives the read-only spectator board", %{
    game_id: game_id
  } do
    {component, _server} =
      GamePage.init(%{game_id: game_id}, %Hologram.Component{}, %Hologram.Server{cid: "page"})

    component = %{component | props: %{game_id: game_id}}

    # Build a round in progress purely, then simulate a card played on stack 1.
    {:ok, g1, alice} = GameState.add_player(GameState.new(game_id), "alice")
    {:ok, g2, _bob} = GameState.add_player(g1, "bob")
    playing = g2 |> GameState.start_game() |> GameState.start_new_round()
    played = %{playing | stacks: Map.put(playing.stacks, 1, [{alice.id, :red, 1}])}
    public = GameState.public_game(played)

    component = GamePage.action(:game_updated, %{game: public, revision: 7}, component)

    assert component.state.game_state == :round_playing
    assert component.state.revision == 7
    assert map_size(component.state.stacks_data) == 16
    assert component.state.stacks_data[1].top_card == {alice.id, :red, 1}
    assert component.state.series_count == 5
    assert component.state.match_stats.target_score == 99

    # every player is shown in the sidebar, with a sanitized deck
    assert length(component.state.other_players_data) == 2

    for player_data <- component.state.other_players_data do
      assert player_data.deck.deck == []
      assert length(player_data.deck.ligretto) == 10
      [_top | rest] = player_data.deck.ligretto
      assert Enum.all?(rest, &(&1 == :hidden))
    end

    # the stack change is flashed, then cleared
    assert component.state.slot_animations == %{"central_stack_1" => true}
    assert component.next_action.name == :clear_animations

    component = GamePage.action(:clear_animations, %{}, component)
    assert component.state.slot_animations == %{}
  end

  test "action :game_updated with no change leaves the animations empty", %{game_id: game_id} do
    {component, _server} =
      GamePage.init(%{game_id: game_id}, %Hologram.Component{}, %Hologram.Server{cid: "page"})

    component = %{component | props: %{game_id: game_id}}

    {:ok, g1, _alice} = GameState.add_player(GameState.new(game_id), "alice")
    playing = g1 |> GameState.start_game() |> GameState.start_new_round()
    public = GameState.public_game(playing)

    component = %{component | state: Map.put(component.state, :game, public)}
    component = GamePage.action(:game_updated, %{game: public, revision: 3}, component)

    assert component.state.slot_animations == %{}
    assert component.state.game_state == :round_playing
  end
end
