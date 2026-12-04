defmodule LigrettholWeb.Hologram.PlayerPage do
  @moduledoc """
  Player page - the game itself.

  Replaces `PlayerLive`. Actions dispatch commands to the authoritative
  `GameServer`, which answers the command directly with the new state (~1
  RTT) and broadcasts it to the other players over realtime. Broadcasts are
  split in two: the sanitized game on `{:game, game_id}` (`:game_updated`)
  and the player's real deck on `{:player, game_id, player_id}`
  (`:my_deck_updated`), so hidden cards never leave the server. The
  `:countdown` broadcast rides on the same channel.
  """

  use Hologram.Page

  @refresh_interval :timer.seconds(10)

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
    public_game = GameState.public_game(game)
    my_deck = GameState.get_player_deck(game, params.player_id)
    revision = GameServer.get_revision(params.game_id)
    view_game = merge_my_deck(public_game, my_deck, params.player_id)
    scene = BoardLogic.svg_scene(view_game, params.player_id)

    component =
      component
      |> put_view_state(view_game, params.player_id, scene)
      |> put_state(:public_game, public_game)
      |> put_state(:my_deck, my_deck)
      |> put_state(:game, view_game)
      |> put_state(:revision, revision)
      |> put_state(:countdown, nil)
      |> put_state(:countdown_progress, nil)
      |> put_state(:invite_url, BoardLogic.invite_url(params.game_id))
      |> put_state(:game_id_short, String.slice(params.game_id, 0, 8))
      |> put_action(name: :tick, delay: @refresh_interval)

    server =
      server
      |> put_subscription({:game, params.game_id})
      |> put_subscription({:player, params.game_id, params.player_id})

    {component, server}
  end

  def template do
    ~HOLO"""
    <div class="min-h-screen bg-gray-900 text-white">
      {%if @game_state == :round_playing}
        <window
          $key_down.i="play_ligretto"
          $key_down.o="play_displayed"
          $key_down.p="show_three"
          $key_down.a={:play_serie, serie: 1}
          $key_down.z={:play_serie, serie: 2}
          $key_down.e={:play_serie, serie: 3}
          $key_down.r={:play_serie, serie: 4}
          $key_down.t={:play_serie, serie: 5}
        />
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
          <div class="h-[calc(100vh-4rem)]">
            <Board scene={@scene} />
          </div>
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

  # Public broadcast: `params.game` is the sanitized game. Commands also
  # answer directly with `my_deck` (the player's real deck) and `revision`.
  def action(:game_updated, params, component) do
    apply_game_update(component, params.game, params[:my_deck], params[:revision])
  end

  # Private broadcast on {:player, game_id, player_id}: only this player's
  # real deck changed (or needs a resync).
  def action(:my_deck_updated, params, component) do
    apply_game_update(
      component,
      Map.get(component.state, :public_game),
      params.deck,
      params[:revision]
    )
  end

  # The server rejected the play (e.g. card not playable): the local state
  # was never changed, so there is nothing to roll back.
  def action(:play_rejected, _params, component), do: component

  # Removes the destination-slot flash once its CSS animation has played.
  def action(:clear_flashes, _params, component) do
    game = Map.get(component.state, :game)
    put_state(component, :scene, BoardLogic.svg_scene(game, component.props.player_id))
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

  # Realtime delivery is at-most-once: the tick re-syncs from the
  # authoritative GameServer so a missed broadcast cannot stale the page.
  # It only asks for updates newer than the last applied revision.
  def action(:tick, _params, component) do
    component
    |> put_command(:refresh_state,
      game_id: component.props.game_id,
      player_id: component.props.player_id,
      since: Map.get(component.state, :revision)
    )
    |> put_action(name: :tick, delay: @refresh_interval)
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

  # Resync asked by the tick: answer only when the server revision moved past
  # what the client already has, so an idle game costs an empty round trip.
  def command(:refresh_state, params, server) do
    if GameServer.game_exists?(params.game_id) do
      revision = GameServer.get_revision(params.game_id)

      if is_integer(params[:since]) and params[:since] >= revision do
        server
      else
        reply_game_updated(server, params, GameServer.get_game(params.game_id), revision)
      end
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

  # The GameServer also broadcasts the new state for the other players, but
  # the caller gets the authoritative result directly in the command reply
  # (~1 RTT) instead of waiting for the at-most-once SSE broadcast.
  defp guarded_play(server, params, fun) do
    if GameServer.game_exists?(params.game_id) do
      case fun.() do
        {:ok, %GameState{} = game} ->
          reply_game_updated(server, params, game, GameServer.get_revision(params.game_id))

        {:ok, %GameState{} = game, _extra} ->
          reply_game_updated(server, params, game, GameServer.get_revision(params.game_id))

        %GameState{} = game ->
          reply_game_updated(server, params, game, GameServer.get_revision(params.game_id))

        {:error, _reason} ->
          put_action(server, :play_rejected)

        _other ->
          server
      end
    else
      server
    end
  end

  defp reply_game_updated(server, params, game, revision) do
    put_action(server, :game_updated,
      game: GameState.public_game(game),
      my_deck: GameState.get_player_deck(game, params.player_id),
      revision: revision
    )
  end

  # Rebuilds the effective game seen by this player: the public game with
  # their own real deck merged back in.
  defp merge_my_deck(public_game, nil, _player_id), do: public_game

  defp merge_my_deck(public_game, my_deck, player_id) do
    %{public_game | players_decks: Map.put(public_game.players_decks, player_id, my_deck)}
  end

  defp apply_game_update(component, public_game, my_deck, revision) do
    player_id = component.props.player_id
    my_deck = my_deck || Map.get(component.state, :my_deck)
    game = merge_my_deck(public_game, my_deck, player_id)
    new_scene = BoardLogic.svg_scene(game, player_id)

    # Slots that received a card flash once; the flying cards themselves are
    # animated by the CSS transition on their transform.
    flashes = BoardLogic.flash_slots(Map.get(component.state, :scene), new_scene)
    scene = BoardLogic.with_flashes(new_scene, flashes)

    component =
      component
      |> put_state(:public_game, public_game)
      |> put_state(:my_deck, my_deck)
      |> put_state(:game, game)
      |> put_state(:revision, revision || Map.get(component.state, :revision))
      |> put_view_state(game, player_id, scene)

    if flashes == %{} do
      component
    else
      put_action(component, :clear_flashes, delay: 700)
    end
  end

  defp player_in_game?(game_id, player_id) do
    game_id
    |> GameServer.get_game()
    |> GameState.players_full()
    |> Enum.any?(&(&1.id == player_id))
  end

  defp put_view_state(component, game, player_id, scene) do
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
    |> put_state(:scene, scene)
  end
end
