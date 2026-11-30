defmodule LigrettholWeb.Hologram.Components.Countdown do
  @moduledoc """
  Countdown display between rounds.
  """

  use Hologram.Component

  prop :countdown, :integer, required: true
  prop :progress, :integer, required: true

  def template do
    ~HOLO"""
    <div class="flex flex-col items-center justify-center py-12">
      <div class="text-3xl font-medium text-gray-200 mb-6">
        Une nouvelle manche va bientôt démarrer
      </div>
      <div class="text-8xl font-bold text-red-400 animate-pulse">{@countdown}</div>
      <div class="text-xl text-gray-300 mt-4">Tenez-vous prêts !</div>
      <div class="mt-6">
        <div class="w-40 h-3 bg-gray-700 rounded-full overflow-hidden">
          <div
            class="h-full bg-red-500 transition-all duration-1000 ease-linear"
            style={"width: " <> to_string(@progress) <> "%"}
          >
          </div>
        </div>
      </div>
    </div>
    """
  end
end
