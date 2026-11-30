defmodule LigrettholWeb.PlayerLive do
  @moduledoc """
  Game LiveView - handles both game viewing and player participation.
  """

  use LigrettholWeb, :live_view
  alias Ligretthol.GameServer
  import LigrettholWeb.GameTable
  require Logger

  @key_to_event %{
    "I" => "ligretto",
    "O" => "displayed",
    "P" => "show_three",
    "A" => "serie_1",
    "Z" => "serie_2",
    "E" => "serie_3",
    "R" => "serie_4",
    "T" => "serie_5"
  }
  @impl true
  def mount(%{"game_id" => game_id, "player_id" => player_id}, _session, socket) do
    if GameServer.game_exists?(game_id) do
      game = GameServer.get_game(game_id)

      if connected?(socket) do
        Phoenix.PubSub.subscribe(Ligretthol.PubSub, "game:#{game_id}")
      end

      current_player = get_current_player(game, player_id)

      if current_player == nil do
        {:ok,
         socket
         |> put_flash(:error, "Joueur non trouvé")
         |> push_navigate(to: ~p"/game/#{game_id}")}
      else
        socket =
          socket
          |> assign(:game, game)
          |> assign(:game_id, game_id)
          |> assign(:player_id, player_id)
          |> assign(:current_player, current_player)
          |> assign(:countdown, nil)
          |> assign(:slot_animations, %{})
          |> assign(:previous_game_state, nil)
          |> prepare_game_display_data()

        {:ok, socket}
      end
    else
      {:ok,
       socket
       |> put_flash(:error, "Jeu non trouvé")
       |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def handle_params(%{"game_id" => _game_id} = params, _url, socket) do
    player_id = Map.get(params, "player_id")

    socket =
      socket
      |> assign(:player_id, player_id)
      |> assign(:current_player, get_current_player(socket.assigns.game, player_id))

    {:noreply, socket}
  end

  @impl true
  def handle_event("join_game", %{"pseudo" => pseudo}, socket) do
    game_id = socket.assigns.game_id

    case GameServer.add_player(game_id, pseudo) do
      {:ok, _updated_game, player} ->
        {:noreply, push_patch(socket, to: ~p"/game/#{game_id}/#{player.id}")}

      {:error, :pseudo_taken} ->
        {:noreply, put_flash(socket, :error, "Ce pseudo est déjà pris")}

      {:error, :game_full} ->
        {:noreply, put_flash(socket, :error, "Le jeu est complet")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Erreur lors de l'ajout du joueur")}
    end
  end

  @impl true
  def handle_event("start_game", _params, socket) do
    game_id = socket.assigns.game_id
    GameServer.start_game(game_id)
    {:noreply, socket}
  end

  def handle_event("ligretto", _params, socket) do
    case GameServer.play_ligretto(socket.assigns.game_id, socket.assigns.player_id) do
      {:ok, updated_game} ->
        {:noreply, assign(socket, :game, updated_game)}

      {:error, _} ->
        Logger.warning("impossible de jouer le ligretto")
        {:noreply, socket}
    end
  end

  def handle_event("show_three", _params, socket) do
    updated_game = GameServer.show_three(socket.assigns.game_id, socket.assigns.player_id)
    {:noreply, assign(socket, :game, updated_game)}
  end

  def handle_event("displayed", _params, socket) do
    case GameServer.play_displayed(socket.assigns.game_id, socket.assigns.player_id) do
      {:ok, updated_game} ->
        {:noreply, assign(socket, :game, updated_game)}

      {:error, _} ->
        Logger.warning("impossible de jouer le displayed")
        {:noreply, socket}
    end
  end

  def handle_event("serie_" <> r, _params, socket) do
    case Integer.parse(r) do
      :error ->
        {:noreply, socket}

      {s, _} ->
        case GameServer.play_serie(socket.assigns.game_id, socket.assigns.player_id, s) do
          {:ok, updated_game} ->
            {:noreply, assign(socket, :game, updated_game)}

          {:error, _} ->
            Logger.warning("impossible de jouer la serie")
            {:noreply, socket}
        end
    end
  end

  def handle_event("switch_stuck", _params, socket) do
    updated_game =
      GameServer.switch_stuck_player(socket.assigns.game_id, socket.assigns.player_id)

    {:noreply, assign(socket, :game, updated_game)}
  end

  def handle_event("key_press", %{"key" => key}, socket) do
    case Map.get(@key_to_event, String.upcase(key), nil) do
      nil ->
        {:noreply, socket}

      event ->
        handle_event(event, %{}, socket)
    end
  end

  def handle_event("start_next_round", _params, socket) do
    GameServer.start_another_round(socket.assigns.game_id)
    {:noreply, socket}
  end

  def handle_event(event, _unsigned_params, socket) do
    Logger.info("catchall #{inspect(event)}")
    {:noreply, socket}
  end

  @impl true
  def handle_info({:game_updated, game}, socket) do
    previous_game = socket.assigns.previous_game_state
    slot_animations = detect_slot_changes(previous_game, game, socket.assigns.player_id)

    socket =
      socket
      |> assign(:game, game)
      |> assign(:previous_game_state, game)
      |> assign(:slot_animations, slot_animations)
      |> prepare_game_display_data()

    # Clear animations after a delay
    if map_size(slot_animations) > 0 do
      Process.send_after(self(), :clear_animations, 700)
    end

    {:noreply, socket}
  end

  def handle_info({:countdown, countdown}, socket) do
    {:noreply, assign(socket, :countdown, countdown)}
  end

  def handle_info(:clear_animations, socket) do
    {:noreply, assign(socket, :slot_animations, %{})}
  end

  def handle_info(msg, socket) do
    Logger.info("handle_info Catch_all #{inspect(msg)}")
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      class="min-h-screen bg-gray-900 text-white"
      {if @game_display.game_state == :round_playing, do: [{"phx-window-keydown", "key_press"}], else: []}
    >
      <!-- Top navigation bar -->
      <div class="fixed top-0 left-0 right-0 z-50 bg-gray-800 border-b border-gray-700">
        <div class="flex items-center justify-between px-6 py-3">
          <a href="/" class="text-blue-400 text-xl font-bold hover:text-blue-300">Ligretthol</a>
          <div class="flex items-center gap-6">
            <div class="text-lg font-medium">
              <span class="text-green-400">{@current_player.pseudo}</span>
              <span class="text-gray-400">- Jeu {@game_id |> String.slice(0, 8)}</span>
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
            <%= if @game_display.can_start do %>
              <button
                class="mt-8 bg-red-600 hover:bg-red-700 text-white font-bold text-lg py-4 px-8 rounded-lg transition-colors"
                phx-click="start_game"
              >
                Démarrez le jeu
              </button>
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
            current_player={@current_player}
            current_player_data={@current_player_data}
            other_players_data={@other_players_data}
            game_display={@game_display}
            slot_animations={@slot_animations}
          />
        <% end %>

        <%= if @game_display.game_state == :round_over do %>
          <div class="p-6">
            <.score_table
              game={@game}
              current_player={@current_player}
              game_display={@game_display}
            />
            <div class="mt-6 text-center">
              <button
                class="bg-green-600 hover:bg-green-700 text-white font-bold py-3 px-6 rounded-lg transition-colors"
                phx-click="start_next_round"
              >
                Démarrer la Prochaine Manche
              </button>
            </div>
          </div>
        <% end %>

        <%= if @game_display.game_state == :over do %>
          <div class="p-6">
            <div class="text-center mb-6">
              <button class="bg-green-600 hover:bg-red-700 text-white font-bold py-3 px-6 rounded-lg transition-colors">
                Partie terminée !!
              </button>
            </div>
            <.score_table
              game={@game}
              current_player={@current_player}
              game_display={@game_display}
            />
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  # Helper functions
  defp get_current_player(_game, nil), do: nil

  defp get_current_player(game, player_id) do
    Enum.find(GameServer.players(game), fn player -> player.id == player_id end)
  end

  # Data preprocessing functions
  defp prepare_game_display_data(%{assigns: %{game: game}} = socket) do
    game_display_data = %{
      game_state: GameServer.state(game),
      players_full: GameServer.players_full(game),
      player_count: GameServer.player_count(game),
      can_start: GameServer.can_start?(game),
      series_count: GameServer.series(game),
      stacks_data: prepare_stacks_data(game),
      match_stats: GameServer.match_stats(game),
      last_event_formatted: format_datetime(GameServer.last_event(game))
    }

    socket
    |> assign(:game_display, game_display_data)
    |> prepare_player_deck_data()
  end

  defp prepare_stacks_data(game) do
    stacks = GameServer.stacks(game)

    for stack_id <- 1..16, into: %{} do
      stack = Map.get(stacks, stack_id, [])
      top_card = if not Enum.empty?(stack), do: hd(stack), else: nil
      {stack_id, %{top_card: top_card, is_empty: Enum.empty?(stack)}}
    end
  end

  defp prepare_player_deck_data(
         %{assigns: %{game: game, current_player: current_player}} = socket
       ) do
    if current_player do
      current_player_data = build_current_player_data(game, current_player)
      other_players_data = build_other_players_data(game, current_player.id)

      socket
      |> assign(:current_player_data, current_player_data)
      |> assign(:other_players_data, other_players_data)
    else
      socket
      |> assign(:current_player_data, nil)
      |> assign(:other_players_data, [])
    end
  end

  defp build_current_player_data(game, current_player) do
    current_deck = GameServer.get_player_deck(game, current_player.id)
    player_stuck = GameServer.player_stuck?(game, current_player.id)

    %{
      deck: current_deck,
      is_stuck: player_stuck,
      ligretto_count: get_ligretto_count(current_deck),
      displayed_top: get_displayed_top(current_deck),
      ligretto_top: get_ligretto_top(current_deck)
    }
  end

  defp build_other_players_data(game, current_player_id) do
    GameServer.players_full(game)
    |> Enum.filter(&(&1.id != current_player_id))
    |> Enum.map(&build_other_player_data(game, &1))
  end

  defp build_other_player_data(game, player) do
    deck = GameServer.get_player_deck(game, player.id)

    %{
      player: player,
      deck: deck,
      ligretto_count: get_ligretto_count(deck),
      displayed_top: get_displayed_top(deck),
      ligretto_top: get_ligretto_top(deck)
    }
  end

  defp get_ligretto_count(deck) when is_nil(deck), do: 0
  defp get_ligretto_count(deck), do: length(deck.ligretto)

  defp get_displayed_top(deck) when is_nil(deck), do: nil

  defp get_displayed_top(deck) do
    if not Enum.empty?(deck.displayed), do: hd(deck.displayed), else: nil
  end

  defp get_ligretto_top(deck) when is_nil(deck), do: nil

  defp get_ligretto_top(deck) do
    if not Enum.empty?(deck.ligretto), do: hd(deck.ligretto), else: nil
  end

  defp format_datetime(datetime) do
    datetime
    |> DateTime.truncate(:second)
    |> DateTime.to_string()
    |> String.replace("T", " ")
    |> String.replace("Z", "")
  end

  # Animation change detection
  defp detect_slot_changes(nil, _new_game, _player_id), do: %{}

  defp detect_slot_changes(previous_game, new_game, player_id) do
    animations = %{}

    # Detect central stack changes
    animations = detect_central_stack_changes(animations, previous_game, new_game)

    # Detect current player changes
    animations = detect_current_player_changes(animations, previous_game, new_game, player_id)

    # Detect other players changes
    animations = detect_other_players_changes(animations, previous_game, new_game, player_id)

    animations
  end

  defp detect_central_stack_changes(animations, previous_game, new_game) do
    previous_stacks = GameServer.stacks(previous_game)
    new_stacks = GameServer.stacks(new_game)

    Enum.reduce(1..16, animations, fn stack_id, acc ->
      previous_stack = Map.get(previous_stacks, stack_id, [])
      new_stack = Map.get(new_stacks, stack_id, [])

      previous_top = if Enum.empty?(previous_stack), do: nil, else: hd(previous_stack)
      new_top = if Enum.empty?(new_stack), do: nil, else: hd(new_stack)

      if previous_top != new_top do
        Map.put(acc, "central_stack_#{stack_id}", true)
      else
        acc
      end
    end)
  end

  defp detect_current_player_changes(animations, previous_game, new_game, player_id) do
    previous_deck = GameServer.get_player_deck(previous_game, player_id)
    new_deck = GameServer.get_player_deck(new_game, player_id)

    if previous_deck == nil or new_deck == nil do
      animations
    else
      animations
      # Check series changes
      |> check_series_changes(previous_deck, new_deck)
      # Check ligretto changes
      |> check_ligretto_changes(previous_deck, new_deck)
      # Check displayed deck changes
      |> check_displayed_changes(previous_deck, new_deck)
    end
  end

  defp detect_other_players_changes(animations, previous_game, new_game, current_player_id) do
    new_players = GameServer.players_full(new_game)

    Enum.reduce(new_players, animations, fn player, acc ->
      if player.id != current_player_id do
        previous_deck = GameServer.get_player_deck(previous_game, player.id)
        new_deck = GameServer.get_player_deck(new_game, player.id)

        if previous_deck && new_deck do
          acc
          |> check_other_player_changes(player.id, previous_deck, new_deck)
        else
          acc
        end
      else
        acc
      end
    end)
  end

  defp check_series_changes(animations, previous_deck, new_deck) do
    series_count = min(map_size(previous_deck.series), map_size(new_deck.series))

    Enum.reduce(1..series_count, animations, fn serie_index, acc ->
      previous_card = Map.get(previous_deck.series, serie_index)
      new_card = Map.get(new_deck.series, serie_index)

      if previous_card != new_card do
        Map.put(acc, "current_player_serie_#{serie_index}", true)
      else
        acc
      end
    end)
  end

  defp check_ligretto_changes(animations, previous_deck, new_deck) do
    previous_top =
      if Enum.empty?(previous_deck.ligretto), do: nil, else: hd(previous_deck.ligretto)

    new_top = if Enum.empty?(new_deck.ligretto), do: nil, else: hd(new_deck.ligretto)
    previous_count = length(previous_deck.ligretto)
    new_count = length(new_deck.ligretto)

    if previous_top != new_top or previous_count != new_count do
      Map.put(animations, "current_player_ligretto", true)
    else
      animations
    end
  end

  defp check_displayed_changes(animations, previous_deck, new_deck) do
    previous_top =
      if Enum.empty?(previous_deck.displayed), do: nil, else: hd(previous_deck.displayed)

    new_top = if Enum.empty?(new_deck.displayed), do: nil, else: hd(new_deck.displayed)

    if previous_top != new_top do
      Map.put(animations, "current_player_displayed", true)
    else
      animations
    end
  end

  defp check_other_player_changes(animations, player_id, previous_deck, new_deck) do
    animations
    # Check other player's series
    |> check_other_player_series(player_id, previous_deck, new_deck)
    # Check other player's ligretto
    |> check_other_player_ligretto(player_id, previous_deck, new_deck)
    # Check other player's displayed
    |> check_other_player_displayed(player_id, previous_deck, new_deck)
  end

  defp check_other_player_series(animations, player_id, previous_deck, new_deck) do
    series_count = min(map_size(previous_deck.series), map_size(new_deck.series))

    Enum.reduce(1..series_count, animations, fn serie_index, acc ->
      previous_card = Map.get(previous_deck.series, serie_index)
      new_card = Map.get(new_deck.series, serie_index)

      if previous_card != new_card do
        Map.put(acc, "other_player_#{player_id}_serie_#{serie_index}", true)
      else
        acc
      end
    end)
  end

  defp check_other_player_ligretto(animations, player_id, previous_deck, new_deck) do
    previous_top =
      if Enum.empty?(previous_deck.ligretto), do: nil, else: hd(previous_deck.ligretto)

    new_top = if Enum.empty?(new_deck.ligretto), do: nil, else: hd(new_deck.ligretto)
    previous_count = length(previous_deck.ligretto)
    new_count = length(new_deck.ligretto)

    if previous_top != new_top or previous_count != new_count do
      Map.put(animations, "other_player_#{player_id}_ligretto", true)
    else
      animations
    end
  end

  defp check_other_player_displayed(animations, player_id, previous_deck, new_deck) do
    previous_top =
      if Enum.empty?(previous_deck.displayed), do: nil, else: hd(previous_deck.displayed)

    new_top = if Enum.empty?(new_deck.displayed), do: nil, else: hd(new_deck.displayed)

    if previous_top != new_top do
      Map.put(animations, "other_player_#{player_id}_displayed", true)
    else
      animations
    end
  end
end
