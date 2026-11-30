defmodule LigrettholWeb.Hologram.PlayerPage do
  @moduledoc """
  Player page - the game itself.

  Replaces `PlayerLive`. Actions dispatch commands to the authoritative
  `GameServer`; the `:game_updated` / `:countdown` broadcasts on the
  `{:game, game_id}` channel update the client state and drive the flash
  animations (diffed against the previous game state, cleared after 700 ms
  like the old `Process.send_after`).
  """

  use Hologram.Page

  @refresh_interval :timer.seconds(10)

  @key_to_action %{
    "I" => :play_ligretto,
    "O" => :play_displayed,
    "P" => :show_three,
    "A" => {:play_serie, 1},
    "Z" => {:play_serie, 2},
    "E" => {:play_serie, 3},
    "R" => {:play_serie, 4},
    "T" => {:play_serie, 5}
  }

  alias Ligretthol.GameServer
  alias Ligretthol.GameState
  alias LigrettholWeb.Hologram.BoardLogic
  alias LigrettholWeb.Hologram.Components.Board
  alias LigrettholWeb.Hologram.Components.Countdown
  alias LigrettholWeb.Hologram.Components.InviteLink
  alias LigrettholWeb.Hologram.Components.PlayerSlots
  alias LigrettholWeb.Hologram.Components.ScoreTable

  route "/game/:game_id/:player_id"

  param :game_id, :string
  param :player_id, :string

  layout LigrettholWeb.Hologram.MainLayout

  # Gate: unknown game -> home, unknown player -> back to the lobby.
  # Middleware is the only way to answer a page request without rendering.
  middleware :ensure_game_and_player

  def init(params, component, server) do
    game = GameServer.get_game(params.game_id)

    component =
      component
      |> put_view_state(game, params.player_id)
      |> put_state(:game, game)
      |> put_state(:countdown, nil)
      |> put_state(:countdown_progress, nil)
      |> put_state(:slot_animations, %{})
      |> put_state(:invite_url, BoardLogic.invite_url(params.game_id))
      |> put_state(:game_id_short, String.slice(params.game_id, 0, 8))
      |> put_action(name: :tick, delay: @refresh_interval)

    {component, put_subscription(server, {:game, params.game_id})}
  end

  def template do
    ~HOLO"""
    <div class="min-h-screen bg-gray-900 text-white">
      {%if @game_state == :round_playing}
        <window $key_down="key_pressed" />
      {/if}

      <div class="fixed top-0 left-0 right-0 z-50 bg-gray-800 border-b border-gray-700">
        <div class="flex items-center justify-between px-6 py-3">
          <Hologram.UI.Link to={LigrettholWeb.Hologram.HomePage} class="text-blue-400 text-xl font-bold hover:text-blue-300">
            Ligretthol
          </Hologram.UI.Link>
          <div class="flex items-center gap-6">
            <div class="text-lg font-medium">
              <span class="text-green-400">{@current_player.pseudo}</span>
              <span class="text-gray-400">- Jeu {@game_id_short}</span>
            </div>
            <InviteLink cid="invite-link" invite_url={@invite_url} />
          </div>
        </div>
      </div>

      <div class="pt-16 h-screen">
        {%if @game_state == :joining}
          <div class="flex flex-col items-center justify-center h-full">
            <PlayerSlots slots={@slots} />
            {%if @can_start}
              <button
                $click="start_game"
                class="mt-8 bg-red-600 hover:bg-red-700 text-white font-bold text-lg py-4 px-8 rounded-lg transition-colors"
              >
                Démarrez le jeu
              </button>
            {/if}
          </div>
        {/if}

        {%if @game_state == :round_pending and @countdown}
          <div class="flex items-center justify-center h-full">
            <Countdown countdown={@countdown} progress={@countdown_progress} />
          </div>
        {/if}

        {%if @game_state == :round_playing}
          <Board
            stacks_data={@stacks_data}
            series_count={@series_count}
            current_player={@current_player}
            current_player_data={@current_player_data}
            other_players_data={@other_players_data}
            slot_animations={@slot_animations}
          />
        {/if}

        {%if @game_state == :round_over}
          <div class="p-6">
            <ScoreTable match_stats={@match_stats} players_full={@players_full} />
            <div class="mt-6 text-center">
              <button
                $click="start_next_round"
                class="bg-green-600 hover:bg-green-700 text-white font-bold py-3 px-6 rounded-lg transition-colors"
              >
                Démarrer la Prochaine Manche
              </button>
            </div>
          </div>
        {/if}

        {%if @game_state == :over}
          <div class="p-6">
            <div class="text-center mb-6">
              <button class="bg-green-600 hover:bg-red-700 text-white font-bold py-3 px-6 rounded-lg transition-colors">
                Partie terminée !!
              </button>
            </div>
            <ScoreTable match_stats={@match_stats} players_full={@players_full} />
          </div>
        {/if}
      </div>
    </div>
    """
  end

  ## Broadcast-driven and UI actions (client side)

  def action(:game_updated, params, component) do
    game = params.game

    animations =
      BoardLogic.detect_slot_changes(component.state.game, game, component.props.player_id)

    component =
      component
      |> put_state(:game, game)
      |> put_view_state(game, component.props.player_id)
      |> put_state(:slot_animations, animations)

    if map_size(animations) > 0 do
      put_action(component, name: :clear_animations, delay: 700)
    else
      component
    end
  end

  def action(:countdown, params, component) do
    start = params.start
    value = params.value

    # 0% at the start of the countdown, 100% on its last second
    progress = if start > 1, do: div((start - value) * 100, start - 1), else: 100

    component
    |> put_state(:countdown, value)
    |> put_state(:countdown_progress, progress)
  end

  def action(:clear_animations, _params, component) do
    put_state(component, :slot_animations, %{})
  end

  # Realtime delivery is at-most-once: the tick re-syncs from the
  # authoritative GameServer so a missed broadcast cannot stale the page.
  def action(:tick, _params, component) do
    component
    |> put_command(:refresh_state, game_id: component.props.game_id)
    |> put_action(name: :tick, delay: @refresh_interval)
  end

  def action(:key_pressed, params, component) do
    case Map.get(@key_to_action, String.upcase(params.event.key)) do
      nil ->
        component

      {:play_serie, serie} ->
        put_action(component, :play_serie, serie: serie)

      action when is_atom(action) ->
        put_action(component, action)
    end
  end

  # Plays: dispatch a command to the authoritative GameServer. The
  # :game_updated broadcast then reconciles every client, this one included.
  def action(:play_ligretto, _params, component), do: play_command(component, :play_ligretto)
  def action(:play_displayed, _params, component), do: play_command(component, :play_displayed)
  def action(:show_three, _params, component), do: play_command(component, :show_three)
  def action(:switch_stuck, _params, component), do: play_command(component, :switch_stuck)
  def action(:start_game, _params, component), do: play_command(component, :start_game)

  def action(:start_next_round, _params, component),
    do: play_command(component, :start_next_round)

  def action(:play_serie, params, component),
    do: play_command(component, :play_serie, %{serie: params.serie})

  defp play_command(component, name, extra \\ %{}) do
    params =
      Map.merge(%{game_id: component.props.game_id, player_id: component.props.player_id}, extra)

    put_command(component, name, params)
  end

  ## Server side

  def ensure_game_and_player(server, _opts) do
    case String.split(server.path || "", "/", trim: true) do
      ["game", game_id, player_id] ->
        cond do
          not GameServer.game_exists?(game_id) ->
            put_redirect(server, LigrettholWeb.Hologram.HomePage)

          not player_in_game?(game_id, player_id) ->
            put_redirect(server, LigrettholWeb.Hologram.GamePage, game_id: game_id)

          true ->
            server
        end

      _ ->
        server
    end
  end

  def command(:refresh_state, params, server) do
    if GameServer.game_exists?(params.game_id) do
      put_action(server, :game_updated, game: GameServer.get_game(params.game_id))
    else
      server
    end
  end

  def command(:play_ligretto, params, server),
    do:
      guarded_play(server, params, fn ->
        GameServer.play_ligretto(params.game_id, params.player_id)
      end)

  def command(:play_displayed, params, server),
    do:
      guarded_play(server, params, fn ->
        GameServer.play_displayed(params.game_id, params.player_id)
      end)

  def command(:show_three, params, server),
    do:
      guarded_play(server, params, fn ->
        GameServer.show_three(params.game_id, params.player_id)
      end)

  def command(:switch_stuck, params, server),
    do:
      guarded_play(server, params, fn ->
        GameServer.switch_stuck_player(params.game_id, params.player_id)
      end)

  def command(:play_serie, params, server),
    do:
      guarded_play(server, params, fn ->
        GameServer.play_serie(params.game_id, params.player_id, params.serie)
      end)

  def command(:start_game, params, server),
    do: guarded_play(server, params, fn -> GameServer.start_game(params.game_id) end)

  def command(:start_next_round, params, server),
    do: guarded_play(server, params, fn -> GameServer.start_another_round(params.game_id) end)

  # The GameServer broadcasts the new state on success; the result is only
  # guarded against a game that died between render and command.
  defp guarded_play(server, params, fun) do
    if GameServer.game_exists?(params.game_id), do: fun.()
    server
  end

  defp player_in_game?(game_id, player_id) do
    game_id
    |> GameServer.get_game()
    |> GameState.players_full()
    |> Enum.any?(&(&1.id == player_id))
  end

  defp put_view_state(component, game, player_id) do
    view = BoardLogic.view_data(game, player_id)

    component
    |> put_state(:game_state, view.game_state)
    |> put_state(:players_full, view.players_full)
    |> put_state(:player_count, view.player_count)
    |> put_state(:can_start, view.can_start)
    |> put_state(:series_count, view.series_count)
    |> put_state(:stacks_data, view.stacks_data)
    |> put_state(:match_stats, view.match_stats)
    |> put_state(:slots, view.slots)
    |> put_state(:current_player, view.current_player)
    |> put_state(:current_player_data, view.current_player_data)
    |> put_state(:other_players_data, view.other_players_data)
  end
end
