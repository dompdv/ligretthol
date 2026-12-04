defmodule LigrettholWeb.Hologram.GamePage do
  @moduledoc """
  Salle d'attente / vue spectateur : liste des joueurs, lien d'invitation,
  join et countdown.

  En mode spectateur, la partie est visible en lecture seule : le plateau
  (Board) pendant :round_playing, le récapitulatif (ScoreTable) pendant
  :round_over et :over. Aucune action de jeu n'est exposée ici (pas de
  commandes de play, pas de raccourcis clavier, aucune carte cliquable) et
  rejoindre n'est possible qu'en :joining. Les joueurs jouent sur PlayerPage.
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

  route "/game/:game_id"

  param :game_id, :string

  layout LigrettholWeb.Hologram.MainLayout

  # Gate: a game that does not exist never renders - the visitor is sent back
  # to the home page. Middleware is the only way to answer a page request
  # without rendering (a put_redirect in init/3 is ignored at render time).
  middleware :ensure_game_exists

  def init(%{game_id: game_id} = _params, component, server) do
    if GameServer.game_exists?(game_id) do
      # Spectators only ever receive the sanitized game.
      game = GameState.public_game(GameServer.get_game(game_id))
      scene = BoardLogic.svg_scene(game, nil)

      component =
        component
        |> put_view_state(game, scene)
        |> put_state(:game, game)
        |> put_state(:revision, GameServer.get_revision(game_id))
        |> put_state(:countdown, nil)
        |> put_state(:countdown_progress, nil)
        |> put_state(:error, nil)
        |> put_state(:invite_url, BoardLogic.invite_url(game_id))
        |> put_state(:game_id_short, String.slice(game_id, 0, 8))
        |> put_action(name: :tick, delay: @refresh_interval)

      {component, put_subscription(server, {:game, game_id})}
    else
      # Defensive: the ensure_game_exists middleware normally redirects before
      # init runs. Only the header renders - the game-state branches stay closed.
      put_not_found_state(component, game_id)
    end
  end

  def template do
    ~HOLO"""
    <div class="min-h-screen bg-gray-900 text-white">
      <div class="fixed top-0 left-0 right-0 z-50 bg-gray-800 border-b border-gray-700">
        <div class="flex items-center justify-between px-6 py-3">
          <Hologram.UI.Link to={LigrettholWeb.Hologram.HomePage} class="text-blue-400 text-xl font-bold hover:text-blue-300">
            Ligrett-Hol
          </Hologram.UI.Link>
          <div class="flex items-center gap-6">
            <div class="text-lg font-medium text-orange-400">
              Mode Spectateur - Jeu {@game_id_short}
            </div>
            <InviteLink cid="invite-link" invite_url={@invite_url} />
          </div>
        </div>
      </div>

      <div class="pt-16 h-screen">
        {%if @game_state == :joining}
          <div class="flex flex-col items-center justify-center h-full">
            <PlayerSlots slots={@slots} />

            {%if @player_count < 4}
              <div class="mt-8">
                <form
                  $submit.once="join_submitted"
                  id="join-form"
                  class="max-w-md mx-auto px-4 space-y-4 bg-gray-800 p-6 rounded-lg border border-gray-600"
                >
                  <input
                    id="pseudo-input"
                    name="pseudo"
                    placeholder="Entrez votre pseudo"
                    required
                    class="w-full bg-gray-700 border-gray-600 text-white placeholder-gray-400 rounded-lg px-4 py-2"
                  />
                  <button
                    type="submit"
                    id="join-button"
                    class="w-full bg-green-600 hover:bg-green-700 text-white font-bold py-2 px-4 rounded-lg"
                  >
                    Rejoindre la partie
                  </button>
                </form>
              </div>
            {%else}
              <div class="mt-8 text-center">
                <div class="bg-orange-800 text-orange-200 px-6 py-4 rounded-lg border border-orange-700">
                  <div class="text-lg font-medium">Partie complète</div>
                  <div class="text-sm mt-1">Aucune place disponible pour rejoindre cette partie</div>
                </div>
              </div>
            {/if}

            {%if @error}
              <div id="join-error" class="mt-4 bg-red-800 text-red-200 px-6 py-4 rounded-lg border border-red-700">
                {@error}
              </div>
            {/if}
          </div>
        {/if}

        {%if @game_state == :round_pending and @countdown}
          <div class="flex items-center justify-center h-full">
            <Countdown countdown={@countdown} progress={@countdown_progress} />
          </div>
        {/if}

        {%if @game_state == :round_playing}
          <!-- Lecture seule : scène calculée avec player_id=nil, aucune carte cliquable -->
          <div class="h-[calc(100vh-4rem)]">
            <Board scene={@scene} />
          </div>
        {/if}

        {%if @game_state == :round_over}
          <div class="p-6">
            <div class="text-3xl font-bold text-green-400 text-center mb-6">Manche terminée !</div>
            <ScoreTable match_stats={@match_stats} players_full={@players_full} />
          </div>
        {/if}

        {%if @game_state == :over}
          <div class="p-6">
            <div class="text-center mb-6">
              <div class="inline-block bg-green-600 text-white font-bold py-3 px-6 rounded-lg">
                Partie terminée !!
              </div>
            </div>
            <ScoreTable match_stats={@match_stats} players_full={@players_full} />
          </div>
        {/if}
      </div>
    </div>
    """
  end

  # Broadcast-driven actions (client side)

  def action(:game_updated, params, component) do
    new_scene = BoardLogic.svg_scene(params.game, nil)
    flashes = BoardLogic.flash_slots(Map.get(component.state, :scene), new_scene)

    component =
      component
      |> put_state(:game, params.game)
      |> put_state(:revision, params[:revision] || Map.get(component.state, :revision))
      |> put_view_state(params.game, BoardLogic.with_flashes(new_scene, flashes))

    if flashes == %{} do
      component
    else
      put_action(component, :clear_flashes, delay: 700)
    end
  end

  # Removes the destination-slot flash once its CSS animation has played.
  def action(:clear_flashes, _params, component) do
    game = Map.get(component.state, :game)
    put_state(component, :scene, BoardLogic.svg_scene(game, nil))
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

  # Refresh loop: realtime delivery is at-most-once, so a missed broadcast
  # (SSE gap, laptop sleep) would otherwise leave the lobby stale until the
  # next event. The tick re-syncs from the authoritative GameServer, asking
  # only for updates newer than the last applied revision.
  def action(:tick, _params, component) do
    component
    |> put_command(:refresh_state,
      game_id: component.props.game_id,
      since: Map.get(component.state, :revision)
    )
    |> put_action(name: :tick, delay: @refresh_interval)
  end

  # Join flow

  def action(:join_submitted, params, component) do
    put_command(component, :join_game,
      game_id: component.props.game_id,
      pseudo: params.event["pseudo"]
    )
  end

  def action(:join_succeeded, params, component) do
    put_page(component, LigrettholWeb.Hologram.PlayerPage,
      game_id: component.props.game_id,
      player_id: params.player_id
    )
  end

  def action(:join_failed, params, component) do
    put_state(component, :error, params.reason)
  end

  def action(:game_not_found, _params, component) do
    put_page(component, LigrettholWeb.Hologram.HomePage)
  end

  # Server side

  def ensure_game_exists(server, _opts) do
    case game_id_from_path(server.path) do
      nil ->
        server

      game_id ->
        if GameServer.game_exists?(game_id) do
          server
        else
          put_redirect(server, LigrettholWeb.Hologram.HomePage)
        end
    end
  end

  def command(:join_game, params, server) do
    if GameServer.game_exists?(params.game_id) do
      join_game(params, server)
    else
      put_action(server, :join_failed, reason: "Jeu non trouvé")
    end
  end

  def command(:refresh_state, params, server) do
    if GameServer.game_exists?(params.game_id) do
      revision = GameServer.get_revision(params.game_id)

      if is_integer(params[:since]) and params[:since] >= revision do
        server
      else
        put_action(server, :game_updated,
          game: GameState.public_game(GameServer.get_game(params.game_id)),
          revision: revision
        )
      end
    else
      put_action(server, :game_not_found)
    end
  end

  defp join_game(params, server) do
    # A spectator can watch but not act: joining is only possible while the
    # game is still in the lobby, never once a round has started.
    if GameState.state(GameServer.get_game(params.game_id)) != :joining do
      put_action(server, :join_failed, reason: "La partie a déjà commencé")
    else
      join_lobby(params, server)
    end
  end

  defp join_lobby(params, server) do
    case GameServer.add_player(params.game_id, params.pseudo) do
      {:ok, _updated_game, player} ->
        put_action(server, :join_succeeded, player_id: player.id)

      {:error, :pseudo_taken} ->
        put_action(server, :join_failed, reason: "Ce pseudo est déjà pris")

      {:error, :game_full} ->
        put_action(server, :join_failed, reason: "Le jeu est complet")

      {:error, _reason} ->
        put_action(server, :join_failed, reason: "Erreur lors de l'ajout du joueur")
    end
  end

  # The spectator view is derived with a nil player_id: no current player,
  # so the board's action zone never renders. Decks come from the sanitized
  # public game, so hidden cards never reach this page.
  defp put_view_state(component, game, scene) do
    view = BoardLogic.view_data(game, nil)

    component
    |> put_state(:game_state, view.game_state)
    |> put_state(:players_full, view.players_full)
    |> put_state(:player_count, view.player_count)
    |> put_state(:slots, view.slots)
    |> put_state(:series_count, view.series_count)
    |> put_state(:stacks_data, view.stacks_data)
    |> put_state(:match_stats, view.match_stats)
    |> put_state(:other_players_data, view.other_players_data)
    |> put_state(:scene, scene)
  end

  defp put_not_found_state(component, game_id) do
    component
    |> put_state(:game_state, :not_found)
    |> put_state(:invite_url, BoardLogic.invite_url(game_id))
    |> put_state(:game_id_short, String.slice(game_id, 0, 8))
  end

  defp game_id_from_path(path) when is_binary(path) do
    case String.split(path, "/", trim: true) do
      ["game", game_id] -> game_id
      _ -> nil
    end
  end

  defp game_id_from_path(_path), do: nil
end
