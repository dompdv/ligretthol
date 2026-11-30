defmodule LigrettholWeb.HomeLive do
  @moduledoc """
  Home page LiveView - displays a button to create a new game.
  """

  use LigrettholWeb, :live_view
  alias Ligretthol.GameSupervisor

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_event("create_game", _params, socket) do
    id = Ligretthol.UUID.uuid4()

    case GameSupervisor.create_game(id) do
      {:ok, id} ->
        {:noreply, push_navigate(socket, to: ~p"/game/#{id}")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Erreur lors de la création du jeu")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-gray-900 text-white">
      <!-- Header -->
      <div class="bg-gray-800 border-b border-gray-700">
        <div class="max-w-4xl mx-auto px-6 py-4">
          <h1 class="text-3xl font-bold text-blue-400">Ligretthol</h1>
        </div>
      </div>

      <!-- Main content -->
      <div class="max-w-4xl mx-auto px-6 py-12">
        <!-- Hero section -->
        <div class="text-center mb-16">
          <h2 class="text-5xl font-bold text-white mb-6">
            Le jeu de cartes le plus <span class="text-red-400">rapide</span>
            et <span class="text-green-400">addictif</span>
            !
          </h2>
          <p class="text-xl text-gray-300 mb-8 max-w-2xl mx-auto">
            Videz votre pile Ligretto avant vos adversaires dans cette course effrénée !
            Réflexes et vitesse sont vos meilleurs atouts.
          </p>

          <!-- CTA Button -->
          <button
            phx-click="create_game"
            class="group relative bg-gradient-to-r from-green-600 to-blue-600 hover:from-green-700 hover:to-blue-700 text-white font-bold py-4 px-12 text-xl rounded-lg transition-all duration-300 transform hover:scale-105 shadow-lg hover:shadow-xl"
          >
            <span class="relative z-10">🚀 Démarrer une partie</span>
            <div class="absolute inset-0 bg-gradient-to-r from-green-500 to-blue-500 rounded-lg opacity-0 group-hover:opacity-100 transition-opacity duration-300">
            </div>
          </button>
        </div>

        <!-- Game explanation -->
        <div class="grid md:grid-cols-2 gap-12 mb-16">
          <!-- How to play -->
          <div class="bg-gray-800 p-8 rounded-lg border border-gray-700">
            <h3 class="text-2xl font-bold text-blue-400 mb-6 flex items-center">
              <span class="mr-3">🎯</span>Comment jouer
            </h3>
            <ul class="space-y-4 text-gray-300 text-left">
              <li class="flex items-start">
                <span class="text-green-400 font-bold mr-3">1.</span>
                <span>
                  Chaque joueur a une pile <span class="text-red-400 font-semibold">Ligretto</span>
                  à vider
                </span>
              </li>
              <li class="flex items-start">
                <span class="text-green-400 font-bold mr-3">2.</span>
                <span>
                  Posez vos cartes sur les
                  <span class="text-blue-400 font-semibold">piles centrales</span>
                  par ordre croissant
                </span>
              </li>
              <li class="flex items-start">
                <span class="text-green-400 font-bold mr-3">3.</span>
                <span>
                  Utilisez vos <span class="text-yellow-400 font-semibold">séries</span>
                  pour débloquer de nouvelles cartes
                </span>
              </li>
              <li class="flex items-start">
                <span class="text-green-400 font-bold mr-3">4.</span>
                <span>
                  Le premier à vider sa pile Ligretto
                  <span class="text-orange-400 font-semibold">gagne la manche</span>
                  !
                </span>
              </li>
            </ul>
          </div>

          <!-- Game features -->
          <div class="bg-gray-800 p-8 rounded-lg border border-gray-700">
            <h3 class="text-2xl font-bold text-purple-400 mb-6 flex items-center">
              <span class="mr-3">⚡</span>Pourquoi c'est génial
            </h3>
            <ul class="space-y-4 text-gray-300 text-left">
              <li class="flex items-start">
                <span class="text-red-400 mr-3">🔥</span>
                <span>
                  <strong>Frénétique :</strong> Pas de tours, tout le monde joue en même temps !
                </span>
              </li>
              <li class="flex items-start">
                <span class="text-blue-400 mr-3">🌐</span>
                <span><strong>Multijoueur :</strong> 2 à 4 joueurs en temps réel</span>
              </li>
              <li class="flex items-start">
                <span class="text-green-400 mr-3">⚡</span>
                <span><strong>Rapide :</strong> Une partie en quelques minutes</span>
              </li>
              <li class="flex items-start">
                <span class="text-yellow-400 mr-3">🧠</span>
                <span><strong>Addictif :</strong> Impossible de s'arrêter après une partie !</span>
              </li>
            </ul>
          </div>
        </div>

        <!-- Controls info -->
        <div class="bg-gray-800 p-8 rounded-lg border border-gray-700 mb-12">
          <h3 class="text-2xl font-bold text-orange-400 mb-6 flex items-center">
            <span class="mr-3">⌨️</span>Contrôles clavier
          </h3>
          <div class="grid md:grid-cols-2 gap-8">
            <div>
              <h4 class="text-lg font-semibold text-gray-200 mb-3">Cartes Séries</h4>
              <div class="flex flex-wrap gap-2">
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">
                  A
                </span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">
                  Z
                </span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">
                  E
                </span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">
                  R
                </span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">
                  T
                </span>
              </div>
            </div>
            <div>
              <h4 class="text-lg font-semibold text-gray-200 mb-3">Actions</h4>
              <div class="space-y-2">
                <div>
                  <span class="bg-red-700 text-red-100 px-3 py-1 rounded font-mono font-bold mr-2">
                    I
                  </span>
                  Jouer Ligretto
                </div>
                <div>
                  <span class="bg-blue-700 text-blue-100 px-3 py-1 rounded font-mono font-bold mr-2">
                    O
                  </span>
                  Jouer deck
                </div>
                <div>
                  <span class="bg-purple-700 text-purple-100 px-3 py-1 rounded font-mono font-bold mr-2">
                    P
                  </span>
                  Retourner 3 cartes
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
