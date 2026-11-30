defmodule LigrettholWeb.GameLive do
  @moduledoc """
  Game LiveView - handles both game viewing and player participation.
  """
  use LigrettholWeb, :live_view
  import LigrettholWeb.GameTable

  alias Ligretthol.GameServer
  require Logger

  @impl true
  def mount(%{"game_id" => game_id}, _session, socket) do
    if GameServer.game_exists?(game_id) do
      game = GameServer.get_game(game_id)

      if connected?(socket) do
        Logger.info("Broadcast subscribed game:#{game_id}")
        Phoenix.PubSub.subscribe(Ligretthol.PubSub, "game:#{game_id}")
      end

      socket =
        socket
        |> assign(game: game, game_id: game_id, countdown: nil)
        |> prepare_game_display_data()

      {:ok, socket}
    else
      {:ok,
       socket
       |> put_flash(:error, "Jeu non trouvé")
       |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def handle_event("join_game", %{"pseudo" => pseudo}, socket) do
    game_id = socket.assigns.game_id

    case GameServer.add_player(game_id, pseudo) do
      {:ok, _updated_game, player} ->
        {:noreply, push_navigate(socket, to: ~p"/game/#{game_id}/#{player.id}")}

      {:error, :pseudo_taken} ->
        {:noreply, put_flash(socket, :error, "Ce pseudo est déjà pris")}

      {:error, :game_full} ->
        {:noreply, put_flash(socket, :error, "Le jeu est complet")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Erreur lors de l'ajout du joueur")}
    end
  end

  @impl true
  def handle_info({:game_updated, game}, socket) do
    socket =
      socket
      |> assign(:game, game)
      |> prepare_game_display_data()

    {:noreply, socket}
  end

  def handle_info({:countdown, countdown}, socket) do
    {:noreply, assign(socket, :countdown, countdown)}
  end

  def handle_info(msg, socket) do
    Logger.info("handle_info Catch_all #{inspect(msg)}")
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-gray-900 text-white">
      <!-- Top navigation bar -->
      <div class="fixed top-0 left-0 right-0 z-50 bg-gray-800 border-b border-gray-700">
        <div class="flex items-center justify-between px-6 py-3">
          <a href="/" class="text-blue-400 text-xl font-bold hover:text-blue-300">Ligretthol</a>
          <div class="flex items-center gap-6">
            <div class="text-lg font-medium text-orange-400">
              Mode Spectateur - Jeu {@game_id |> String.slice(0, 8)}
            </div>
            <.invite_link
              game_id={@game_id}
              game_state={@game_display.game_state}
              player_count={@game_display.player_count}
            />
          </div>
        </div>
      </div>

      <!-- Main content area -->
      <div class="pt-16 h-screen">
        <%= if @game_display.game_state == :joining do %>
          <div class="flex flex-col items-center justify-center h-full">
            <.game_table game_id={@game_id} game={@game} game_display={@game_display} />
            <%= if @game_display.player_count < 4 do %>
              <div class="mt-8">
                <.join_form game_id={@game_id} game={@game} />
              </div>
            <% else %>
              <div class="mt-8 text-center">
                <div class="bg-orange-800 text-orange-200 px-6 py-4 rounded-lg border border-orange-700">
                  <div class="text-lg font-medium">Partie complète</div>
                  <div class="text-sm mt-1">Aucune place disponible pour rejoindre cette partie</div>
                </div>
              </div>
            <% end %>
          </div>
        <% end %>

        <%= if @game_display.game_state == :round_pending and @countdown do %>
          <div class="flex items-center justify-center h-full">
            <.countdown countdown={@countdown} />
          </div>
        <% end %>

        <%= if @game_display.game_state == :round_playing do %>
          <.game
            game={@game}
            current_player={nil}
            current_player_data={nil}
            other_players_data={@all_players_data}
            game_display={@game_display}
            slot_animations={%{}}
          />
        <% end %>

        <%= if @game_display.game_state == :round_over do %>
          <div class="p-6">
            <.score_table game={@game} current_player={nil} game_display={@game_display} />
          </div>
        <% end %>

        <%= if @game_display.game_state == :over do %>
          <div class="p-6">
            <div class="text-center mb-6">
              <button class="bg-green-600 hover:bg-green-700 text-white font-bold py-3 px-6 rounded-lg transition-colors">
                Partie terminée !!
              </button>
            </div>
            <.score_table game={@game} game_display={@game_display} />
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  # Data preprocessing functions (spectator version)
  defp prepare_game_display_data(%{assigns: %{game: game}} = socket) do
    game_display_data = %{
      game_state: GameServer.state(game),
      players_full: GameServer.players_full(game),
      player_count: GameServer.player_count(game),
      series_count: GameServer.series(game),
      stacks_data: prepare_stacks_data(game),
      match_stats: GameServer.match_stats(game),
      last_event_formatted: format_datetime(GameServer.last_event(game))
    }

    # For spectators, prepare all players data
    all_players_data =
      GameServer.players_full(game)
      |> Enum.map(fn player ->
        deck = GameServer.get_player_deck(game, player.id)

        %{
          player: player,
          deck: deck,
          ligretto_count: if(deck, do: length(deck.ligretto), else: 0),
          displayed_top:
            if(deck && length(deck.displayed) > 0, do: hd(deck.displayed), else: nil),
          ligretto_top: if(deck && length(deck.ligretto) > 0, do: hd(deck.ligretto), else: nil)
        }
      end)

    socket
    |> assign(:game_display, game_display_data)
    |> assign(:all_players_data, all_players_data)
  end

  defp prepare_stacks_data(game) do
    stacks = GameServer.stacks(game)

    for stack_id <- 1..16, into: %{} do
      stack = Map.get(stacks, stack_id, [])
      top_card = if not Enum.empty?(stack), do: hd(stack), else: nil
      {stack_id, %{top_card: top_card, is_empty: Enum.empty?(stack)}}
    end
  end

  defp format_datetime(datetime) do
    datetime
    |> DateTime.truncate(:second)
    |> DateTime.to_string()
    |> String.replace("T", " ")
    |> String.replace("Z", "")
  end
end
