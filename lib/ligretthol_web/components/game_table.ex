defmodule LigrettholWeb.GameTable do
  @moduledoc """
  LiveView components for rendering the Ligretthol game board and related UI elements.

  This module provides functions to render the game table, player decks, central stacks,
  score displays, and other game-related interface components used across the application.
  """

  # In Phoenix apps, the line is typically: use MyAppWeb, :html
  use LigrettholWeb, :html

  def game_table(assigns) do
    ~H"""
    <div class="max-w-4xl mx-auto px-4">
      <div class="mb-6">
        <div class="grid grid-cols-2 md:grid-cols-4 gap-4 p-4">
          <%= for i <- 1..4 do %>
            <div class="border-2 border-dashed border-gray-600 rounded-lg p-4 text-center bg-gray-800">
              <%= if player = Enum.at(@game_display.players_full, i-1) do %>
                <div class="bg-blue-900 rounded-lg p-4 border border-blue-700">
                  <div class="font-medium text-blue-200">{player.pseudo}</div>
                </div>
              <% else %>
                <div class="text-gray-400">
                  <div class="text-3xl mb-2">👤</div>
                  <div class="text-sm">Libre</div>
                </div>
              <% end %>
            </div>
          <% end %>
        </div>
      </div>
      <div class="text-center text-xs text-gray-400">
        <p>Dernière mise à jour: {@game_display.last_event_formatted}</p>
      </div>
    </div>
    """
  end

  def invite_link(assigns) do
    ~H"""
    <div class="text-center">
      <.button
        id="copy-invitation-link"
        phx-hook="CopyToClipboard"
        data-text={url(LigrettholWeb.Endpoint, ~p"/game/#{@game_id}")}
        class="bg-blue-600 hover:bg-blue-700 text-white"
      >
        <div class="flex flex-row gap-2 items-center">
          Lien d'invitation <span class="hero-clipboard w-4 h-4 mr-2" />
        </div>
      </.button>
      <div id="copy-success-message" class="hidden text-green-400 text-sm mt-2 font-medium">
        Copié dans le presse-papier !
      </div>
    </div>
    """
  end

  def join_form(assigns) do
    ~H"""
    <div class="max-w-md mx-auto px-4">
      <form phx-submit="join_game" class="space-y-4 bg-gray-800 p-6 rounded-lg border border-gray-600">
        <.input
          name="pseudo"
          placeholder="Entrez votre pseudo"
          value=""
          required
          class="bg-gray-700 border-gray-600 text-white placeholder-gray-400"
        />
        <.button type="submit" class="w-full bg-green-600 hover:bg-green-700 text-white">
          Rejoindre la partie
        </.button>
      </form>
    </div>
    """
  end

  def countdown(assigns) do
    ~H"""
    <div class="flex flex-col items-center justify-center py-12">
      <div class="text-3xl font-medium text-gray-200 mb-6">
        Une nouvelle manche va bientôt démarrer
      </div>
      <div class="text-8xl font-bold text-red-400 animate-pulse">
        {@countdown}
      </div>
      <div class="text-xl text-gray-300 mt-4">
        Tenez-vous prêts !
      </div>
      <div class="mt-6">
        <div class="w-40 h-3 bg-gray-700 rounded-full overflow-hidden">
          <div
            class="h-full bg-red-500 transition-all duration-1000 ease-linear"
            style={"width: #{(6 - @countdown) * 20}%"}
          >
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :game, :any, required: true
  attr :current_player, :any, default: nil
  attr :current_player_data, :any, default: nil
  attr :other_players_data, :list, default: []
  attr :game_display, :any, required: true
  attr :slot_animations, :map, default: %{}

  def game(assigns) do
    ~H"""
    <div class="h-full w-full relative">
      <!-- Right sidebar with other players - fixed width -->
      <div class="fixed top-20 right-4 w-[28rem] bg-gray-800 p-4 rounded-lg h-[calc(100vh-8rem)] overflow-y-auto border border-gray-700">
        <div class="space-y-4">
          <%= for player_data <- @other_players_data do %>
            <div class="bg-gray-700 p-4 rounded-lg border border-gray-600">
              <h4 class="text-sm font-medium mb-3 text-gray-200">{player_data.player.pseudo}</h4>
              <div class="flex flex-row gap-3 justify-center">
                <%= for serie_index <- 1..@game_display.series_count do %>
                  <div class="flex flex-col items-center">
                    <div class={[
                      "w-12 h-16 rounded flex items-center justify-center text-xs bg-green-900 border border-green-700 transition-all duration-200",
                      get_animation_class(
                        @slot_animations,
                        "other_player_#{player_data.player.id}_serie_#{serie_index}"
                      )
                    ]}>
                      <%= if card = Map.get(player_data.deck.series, serie_index) do %>
                        <.card card={card} small={true} />
                      <% else %>
                        <span class="text-gray-400 text-xs">{serie_index}</span>
                      <% end %>
                    </div>
                  </div>
                <% end %>

                <div class="flex flex-col items-center">
                  <div class={[
                    "w-12 h-16 border border-red-600 rounded flex items-center justify-center text-xs bg-red-900 transition-all duration-200",
                    get_animation_class(
                      @slot_animations,
                      "other_player_#{player_data.player.id}_ligretto"
                    )
                  ]}>
                    <%= if player_data.ligretto_top do %>
                      <.card card={player_data.ligretto_top} small={true} />
                    <% else %>
                      <span class="text-gray-400">-</span>
                    <% end %>
                  </div>
                  <span class="text-xs text-gray-400 mt-1">{player_data.ligretto_count}</span>
                </div>
                <div class="flex flex-col items-center">
                  <div class={[
                    "w-12 h-16 border border-gray-600 rounded flex items-center justify-center text-xs bg-gray-800 transition-all duration-200",
                    get_animation_class(
                      @slot_animations,
                      "other_player_#{player_data.player.id}_displayed"
                    )
                  ]}>
                    <%= if player_data.displayed_top do %>
                      <.card card={player_data.displayed_top} small={true} />
                    <% else %>
                      <span class="text-gray-400">-</span>
                    <% end %>
                  </div>
                </div>
              </div>
            </div>
          <% end %>
        </div>
      </div>

      <!-- Main game area - full width minus sidebar -->
      <div class="pr-[30rem] h-full flex flex-col">
        <!-- Central stacks -->
        <div class="flex-1 flex justify-center items-center pb-40">
          <div class="grid grid-cols-4 gap-3">
            <%= for stack_id <- 1..16 do %>
              <div class="flex flex-col items-center">
                <div class={[
                  "w-20 h-28 border-2 border-gray-600 rounded-lg flex items-center justify-center transition-all duration-200 bg-gray-800",
                  get_animation_class(@slot_animations, "central_stack_#{stack_id}")
                ]}>
                  <%= if stack_data = Map.get(@game_display.stacks_data, stack_id) do %>
                    <%= if stack_data.top_card do %>
                      <.card card={stack_data.top_card} />
                    <% else %>
                      <span class="text-gray-500 text-xs">Vide</span>
                    <% end %>
                  <% else %>
                    <span class="text-gray-500 text-xs">Vide</span>
                  <% end %>
                </div>
              </div>
            <% end %>
          </div>
        </div>
      </div>

      <!-- Current player zone - full width -->
      <%= if @current_player != nil && @current_player_data do %>
        <div class="fixed bottom-4 left-4 right-4">
          <div class="bg-gray-800 p-6 rounded-lg border border-gray-600 flex justify-center">
            <div class="flex flex-row gap-6">
              <%= for serie_index <- 1..@game_display.series_count do %>
                <div class="flex flex-col items-center">
                  <div class={[
                    "w-16 h-24 rounded-lg flex items-center justify-center bg-green-900 border border-green-700 transition-all duration-200 cursor-pointer hover:border-green-500",
                    get_animation_class(@slot_animations, "current_player_serie_#{serie_index}")
                  ]}>
                    <%= if card = Map.get(@current_player_data.deck.series, serie_index) do %>
                      <.card card={card} event={"serie_#{serie_index}"} />
                    <% else %>
                      <span class="text-gray-400 text-xs">Vide</span>
                    <% end %>
                  </div>
                  <span class="text-xs mt-2 font-bold text-green-400">
                    {String.slice("AZERTY", serie_index - 1, 1)}
                  </span>
                </div>
              <% end %>

              <div class="flex flex-col items-center">
                <div class={[
                  "w-16 h-24 border-2 border-red-600 rounded-lg flex items-center justify-center bg-red-900 transition-all duration-200 cursor-pointer hover:border-red-400",
                  get_animation_class(@slot_animations, "current_player_ligretto")
                ]}>
                  <%= if @current_player_data.ligretto_top do %>
                    <.card card={@current_player_data.ligretto_top} event="ligretto" />
                  <% else %>
                    <span class="text-gray-400 text-xs">Vide</span>
                  <% end %>
                </div>
                <span class="text-xs mt-1 font-bold text-red-400">I</span>
                <span class="text-xs mt-1 font-bold text-gray-300">
                  Ligretto ({@current_player_data.ligretto_count})
                </span>
              </div>

              <div class="flex flex-col items-center">
                <div class={[
                  "w-16 h-24 border-2 border-gray-600 rounded-lg flex items-center justify-center bg-gray-800 transition-all duration-200 cursor-pointer hover:border-gray-400",
                  get_animation_class(@slot_animations, "current_player_displayed")
                ]}>
                  <%= if @current_player_data.displayed_top do %>
                    <.card card={@current_player_data.displayed_top} event="displayed" />
                  <% else %>
                    <span class="text-gray-400 text-xs">Vide</span>
                  <% end %>
                </div>
                <span class="text-xs mt-1 font-bold text-blue-400">O</span>
                <span class="text-xs mt-1 font-bold text-gray-300">Deck</span>
              </div>

              <div class="flex flex-col items-center">
                <div
                  class="w-16 h-24 rounded-lg flex bg-gray-900 items-center justify-center cursor-pointer hover:bg-gray-700 border border-gray-600"
                  phx-click="show_three"
                >
                  <span class="text-white text-xs">Retourne</span>
                </div>
                <span class="text-xs mt-1 font-bold text-purple-400">P</span>
                <span class="text-xs mt-1 font-bold text-gray-300"></span>
              </div>

              <div class="flex flex-col items-center">
                <%= if @current_player_data.is_stuck do %>
                  <div
                    class="w-16 h-16 flex bg-orange-600 items-center justify-center cursor-pointer rounded-lg border border-orange-500 hover:bg-orange-500"
                    phx-click="switch_stuck"
                  >
                    <span class="text-white text-xs text-center">Bloqué</span>
                  </div>
                <% else %>
                  <div
                    class="w-16 h-16 flex bg-gray-700 items-center justify-center cursor-pointer rounded-lg border border-gray-600 hover:bg-gray-600"
                    phx-click="switch_stuck"
                  >
                    <span class="text-gray-200 text-xs text-center">Libre</span>
                  </div>
                <% end %>
                <span class="text-xs mt-1 font-bold"></span>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  attr :card, :any
  attr :event, :string, default: nil
  attr :tiny, :boolean, default: false
  attr :small, :boolean, default: false
  # Helper component to render a card
  defp card(assigns) do
    {_player_id, color, number} = assigns.card

    # Pre-compute all CSS classes
    card_classes = [
      "text-white rounded font-bold flex items-center justify-center w-full h-full",
      get_text_size_class(assigns),
      get_bg_color_class(color)
    ]

    assigns =
      assigns
      |> assign(:card_classes, card_classes)
      |> assign(:number, number)

    ~H"""
    <div phx-click={@event} class={@card_classes}>
      {@number}
    </div>
    """
  end

  # Pre-computed CSS class helpers
  defp get_text_size_class(assigns) do
    cond do
      Map.get(assigns, :tiny, false) -> "text-xs"
      Map.get(assigns, :small, false) -> "text-sm"
      true -> "text-lg"
    end
  end

  defp get_bg_color_class(color) do
    case color do
      :red -> "bg-red-500"
      :blue -> "bg-blue-500"
      :green -> "bg-green-500"
      :yellow -> "bg-yellow-500"
      _ -> "bg-gray-500"
    end
  end

  defp get_animation_class(slot_animations, slot_key) do
    if Map.get(slot_animations, slot_key, false) do
      "animate-slot-flash"
    else
      ""
    end
  end

  defp get_player_pseudo_name(player_id, players_full) do
    case Enum.find(players_full, fn p -> p.id == player_id end) do
      nil -> player_id
      player -> player.pseudo
    end
  end

  def score_table(assigns) do
    # Use preprocessed data
    rounds_history = assigns.game_display.match_stats.rounds_history
    players_full = assigns.game_display.players_full
    get_player_pseudo = &get_player_pseudo_name(&1, players_full)

    assigns = assign(assigns, :rounds_history, rounds_history)
    assigns = assign(assigns, :players_full, players_full)
    assigns = assign(assigns, :get_player_pseudo, get_player_pseudo)

    ~H"""
    <div class="max-w-6xl mx-auto p-6 bg-white rounded-lg shadow-lg">
      <h2 class="text-2xl font-bold text-center mb-6 text-gray-800">
        Récapitulatif des Manches
      </h2>

      <%= if length(@rounds_history) > 0 do %>
        <div class="overflow-x-auto">
          <table class="w-full border-collapse border border-gray-300 mb-6">
            <thead>
              <tr class="bg-gray-100">
                <th class="border border-gray-300 px-4 py-3 text-left font-semibold">Manche</th>
                <%= for player <- @players_full do %>
                  <th class="border border-gray-300 px-4 py-3 text-center font-semibold">
                    {@get_player_pseudo.(player.id)}
                  </th>
                <% end %>
                <th class="border border-gray-300 px-4 py-3 text-center font-semibold bg-yellow-100">
                  Gagnant
                </th>
              </tr>
            </thead>
            <tbody>
              <%= for {round_data, round_index} <- Enum.with_index(@rounds_history, 1) do %>
                <tr class={if rem(round_index, 2) == 0, do: "bg-gray-50", else: "bg-white"}>
                  <td class="border border-gray-300 px-4 py-3 font-medium">
                    Manche {round_index}
                  </td>
                  <%= for player <- @players_full do %>
                    <td class="border border-gray-300 px-4 py-3 text-center">
                      <div class="flex flex-col">
                        <span class="font-medium text-blue-600">
                          {Map.get(round_data.round_scores, player.id, 0)}
                        </span>
                        <span class="text-sm text-gray-600">
                          (Total: {Map.get(round_data.current_scores, player.id, 0)})
                        </span>
                      </div>
                    </td>
                  <% end %>
                  <td class="border border-gray-300 px-4 py-3 text-center bg-yellow-50">
                    <span class="font-bold text-green-600">
                      🏆 {@get_player_pseudo.(round_data.round_winner)}
                    </span>
                  </td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
        <div class="bg-gradient-to-r from-blue-50 to-purple-50 rounded-lg p-6">
          <h3 class="text-xl font-bold text-center mb-4 text-gray-800">
            Classement Actuel
          </h3>
          <div class="grid gap-4 md:grid-cols-2 lg:grid-cols-4">
            <%= for {player, position} <- get_current_standings(@rounds_history, @players_full) do %>
              <div class={[
                "p-4 rounded-lg border-2 text-center",
                case position do
                  1 -> "bg-yellow-100 border-yellow-400"
                  2 -> "bg-gray-100 border-gray-400"
                  3 -> "bg-orange-100 border-orange-400"
                  _ -> "bg-white border-gray-200"
                end
              ]}>
                <div class="text-lg font-bold text-gray-800">
                  {@get_player_pseudo.(player.id)}
                </div>
                <div class={[
                  "text-2xl font-bold mt-2",
                  case position do
                    1 -> "text-yellow-600"
                    2 -> "text-gray-600"
                    3 -> "text-orange-600"
                    _ -> "text-blue-600"
                  end
                ]}>
                  {player.total_score} pts
                </div>
                <div class="text-sm text-gray-600 mt-1">
                  <%= case position do %>
                    <% 1 -> %>
                      🥇 1er
                    <% 2 -> %>
                      🥈 2ème
                    <% 3 -> %>
                      🥉 3ème
                    <% pos -> %>
                      {pos}ème
                  <% end %>
                </div>
                <div class="text-xs text-gray-500 mt-2">
                  Manches gagnées: {player.rounds_won}
                </div>
              </div>
            <% end %>
          </div>
        </div>
      <% else %>
        <div class="text-center py-8 text-gray-600">
          <p class="text-lg">Aucune manche n'a encore été jouée.</p>
        </div>
      <% end %>
    </div>
    """
  end

  # Helper function to get current standings
  defp get_current_standings(rounds_history, players_full) do
    case List.last(rounds_history) do
      nil ->
        # No rounds played yet
        players_full
        |> Enum.map(fn player ->
          %{id: player.id, total_score: 0, rounds_won: 0}
        end)
        |> Enum.with_index(1)

      last_round ->
        # Count rounds won for each player
        rounds_won_count =
          rounds_history
          |> Enum.frequencies_by(& &1.round_winner)

        # Create standings with current scores
        players_full
        |> Enum.map(fn player ->
          total_score = Map.get(last_round.current_scores, player.id, 0)
          rounds_won = Map.get(rounds_won_count, player.id, 0)
          %{id: player.id, total_score: total_score, rounds_won: rounds_won}
        end)
        |> Enum.sort_by(& &1.total_score, :desc)
        |> Enum.with_index(1)
    end
  end
end
