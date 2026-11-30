defmodule LigrettholWeb.Hologram.Components.Board do
  @moduledoc """
  The game board: other players sidebar, 16 central stacks, current player
  zone. Ported from `LigrettholWeb.GameTable.game/1`.

  All card/button clicks dispatch actions to the page (`target: "page"`).
  """

  use Hologram.Component

  alias LigrettholWeb.Hologram.BoardLogic
  alias LigrettholWeb.Hologram.Components.Card

  prop :stacks_data, :map, required: true
  prop :series_count, :integer, required: true
  prop :current_player, :any, default: nil
  prop :current_player_data, :any, default: nil
  prop :other_players_data, :list, default: []
  prop :slot_animations, :map, default: %{}

  def template do
    ~HOLO"""
    <div class="h-full w-full relative">
      <div class="fixed top-20 right-4 w-[28rem] bg-gray-800 p-4 rounded-lg h-[calc(100vh-8rem)] overflow-y-auto border border-gray-700">
        <div class="space-y-4">
          {%for player_data <- @other_players_data}
            <div class="bg-gray-700 p-4 rounded-lg border border-gray-600">
              <h4 class="text-sm font-medium mb-3 text-gray-200">{player_data.player.pseudo}</h4>
              <div class="flex flex-row gap-3 justify-center">
                {%for serie_index <- 1..@series_count}
                  <div class="flex flex-col items-center">
                    <div class={slot_class("w-12 h-16 rounded flex items-center justify-center text-xs bg-green-900 border border-green-700 transition-all duration-200", "other_player_#{player_data.player.id}_serie_#{serie_index}", @slot_animations)}>
                      {%if series_card(player_data.deck, serie_index)}
                        <Card card={series_card(player_data.deck, serie_index)} small={true} />
                      {%else}
                        <span class="text-gray-400 text-xs">{serie_index}</span>
                      {/if}
                    </div>
                  </div>
                {/for}

                <div class="flex flex-col items-center">
                  <div class={slot_class("w-12 h-16 border border-red-600 rounded flex items-center justify-center text-xs bg-red-900 transition-all duration-200", "other_player_#{player_data.player.id}_ligretto", @slot_animations)}>
                    {%if player_data.ligretto_top}
                      <Card card={player_data.ligretto_top} small={true} />
                    {%else}
                      <span class="text-gray-400">-</span>
                    {/if}
                  </div>
                  <span class="text-xs text-gray-400 mt-1">{player_data.ligretto_count}</span>
                </div>
                <div class="flex flex-col items-center">
                  <div class={slot_class("w-12 h-16 border border-gray-600 rounded flex items-center justify-center text-xs bg-gray-800 transition-all duration-200", "other_player_#{player_data.player.id}_displayed", @slot_animations)}>
                    {%if player_data.displayed_top}
                      <Card card={player_data.displayed_top} small={true} />
                    {%else}
                      <span class="text-gray-400">-</span>
                    {/if}
                  </div>
                </div>
              </div>
            </div>
          {/for}
        </div>
      </div>

      <div class="pr-[30rem] h-full flex flex-col">
        <div class="flex-1 flex justify-center items-center pb-40">
          <div class="grid grid-cols-4 gap-3">
            {%for stack_id <- 1..16}
              <div class="flex flex-col items-center">
                <div class={slot_class("w-20 h-28 border-2 border-gray-600 rounded-lg flex items-center justify-center transition-all duration-200 bg-gray-800", "central_stack_#{stack_id}", @slot_animations)}>
                  {%if stack_top(@stacks_data, stack_id)}
                    <Card card={stack_top(@stacks_data, stack_id)} />
                  {%else}
                    <span class="text-gray-500 text-xs">Vide</span>
                  {/if}
                </div>
              </div>
            {/for}
          </div>
        </div>
      </div>

      {%if @current_player != nil and @current_player_data}
        <div class="fixed bottom-4 left-4 right-4">
          <div class="bg-gray-800 p-6 rounded-lg border border-gray-600 flex justify-center">
            <div class="flex flex-row gap-6">
              {%for serie_index <- 1..@series_count}
                <div class="flex flex-col items-center">
                  <div class={slot_class("w-16 h-24 rounded-lg flex items-center justify-center bg-green-900 border border-green-700 transition-all duration-200 cursor-pointer hover:border-green-500", "current_player_serie_#{serie_index}", @slot_animations)}>
                    {%if series_card(@current_player_data.deck, serie_index)}
                      <Card
                        card={series_card(@current_player_data.deck, serie_index)}
                        action={:play_serie}
                        params={%{serie: serie_index}}
                      />
                    {%else}
                      <span class="text-gray-400 text-xs">Vide</span>
                    {/if}
                  </div>
                  <span class="text-xs mt-2 font-bold text-green-400">
                    {String.slice("AZERTY", serie_index - 1, 1)}
                  </span>
                </div>
              {/for}

              <div class="flex flex-col items-center">
                <div class={slot_class("w-16 h-24 border-2 border-red-600 rounded-lg flex items-center justify-center bg-red-900 transition-all duration-200 cursor-pointer hover:border-red-400", "current_player_ligretto", @slot_animations)}>
                  {%if @current_player_data.ligretto_top}
                    <Card card={@current_player_data.ligretto_top} action={:play_ligretto} />
                  {%else}
                    <span class="text-gray-400 text-xs">Vide</span>
                  {/if}
                </div>
                <span class="text-xs mt-1 font-bold text-red-400">I</span>
                <span class="text-xs mt-1 font-bold text-gray-300">
                  Ligretto ({@current_player_data.ligretto_count})
                </span>
              </div>

              <div class="flex flex-col items-center">
                <div class={slot_class("w-16 h-24 border-2 border-gray-600 rounded-lg flex items-center justify-center bg-gray-800 transition-all duration-200 cursor-pointer hover:border-gray-400", "current_player_displayed", @slot_animations)}>
                  {%if @current_player_data.displayed_top}
                    <Card card={@current_player_data.displayed_top} action={:play_displayed} />
                  {%else}
                    <span class="text-gray-400 text-xs">Vide</span>
                  {/if}
                </div>
                <span class="text-xs mt-1 font-bold text-blue-400">O</span>
                <span class="text-xs mt-1 font-bold text-gray-300">Deck</span>
              </div>

              <div class="flex flex-col items-center">
                <div
                  class="w-16 h-24 rounded-lg flex bg-gray-900 items-center justify-center cursor-pointer hover:bg-gray-700 border border-gray-600"
                  $click={action: :show_three, target: "page"}
                >
                  <span class="text-white text-xs">Retourne</span>
                </div>
                <span class="text-xs mt-1 font-bold text-purple-400">P</span>
                <span class="text-xs mt-1 font-bold text-gray-300"></span>
              </div>

              <div class="flex flex-col items-center">
                {%if @current_player_data.is_stuck}
                  <div
                    class="w-16 h-16 flex bg-orange-600 items-center justify-center cursor-pointer rounded-lg border border-orange-500 hover:bg-orange-500"
                    $click={action: :switch_stuck, target: "page"}
                  >
                    <span class="text-white text-xs text-center">Bloqué</span>
                  </div>
                {%else}
                  <div
                    class="w-16 h-16 flex bg-gray-700 items-center justify-center cursor-pointer rounded-lg border border-gray-600 hover:bg-gray-600"
                    $click={action: :switch_stuck, target: "page"}
                  >
                    <span class="text-gray-200 text-xs text-center">Libre</span>
                  </div>
                {/if}
                <span class="text-xs mt-1 font-bold"></span>
              </div>
            </div>
          </div>
        </div>
      {/if}
    </div>
    """
  end

  defp slot_class(base, slot_key, slot_animations) do
    base <> " " <> BoardLogic.animation_class(slot_animations, slot_key)
  end

  defp series_card(nil, _serie_index), do: nil
  defp series_card(deck, serie_index), do: Map.get(deck.series, serie_index)

  defp stack_top(stacks_data, stack_id) do
    case Map.get(stacks_data, stack_id) do
      %{top_card: top_card} -> top_card
      _ -> nil
    end
  end
end
