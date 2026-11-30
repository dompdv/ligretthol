defmodule LigrettholWeb.Hologram.Components.PlayerSlots do
  @moduledoc """
  The 4-seat grid of the waiting room (filled seats show the pseudo).
  """

  use Hologram.Component

  prop :slots, :list, required: true

  def template do
    ~HOLO"""
    <div class="max-w-4xl mx-auto px-4">
      <div class="mb-6">
        <div class="grid grid-cols-2 md:grid-cols-4 gap-4 p-4">
          {%for player <- @slots}
            <div class="border-2 border-dashed border-gray-600 rounded-lg p-4 text-center bg-gray-800">
              {%if player}
                <div class="bg-blue-900 rounded-lg p-4 border border-blue-700">
                  <div class="font-medium text-blue-200">{player.pseudo}</div>
                </div>
              {%else}
                <div class="text-gray-400">
                  <div class="text-3xl mb-2">👤</div>
                  <div class="text-sm">Libre</div>
                </div>
              {/if}
            </div>
          {/for}
        </div>
      </div>
    </div>
    """
  end
end
