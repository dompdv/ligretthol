defmodule LigrettholWeb.Hologram.HomePage do
  @moduledoc """
  Home page - displays a button to create a new game.
  """

  use Hologram.Page

  alias Ligretthol.GameSupervisor

  route "/"

  layout LigrettholWeb.Hologram.MainLayout

  def init(_params, component, _server) do
    put_state(component, :error, nil)
  end

  def template do
    ~HOLO"""
    <div class="min-h-screen bg-gray-900 text-white">
      <div class="bg-gray-800 border-b border-gray-700">
        <div class="max-w-4xl mx-auto px-6 py-4">
          <h1 class="text-3xl font-bold text-blue-400">Ligretthol</h1>
        </div>
      </div>

      <div class="max-w-4xl mx-auto px-6 py-12">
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

          {%if @error}
            <div id="create-error" class="max-w-md mx-auto mb-8 bg-red-800 text-red-200 px-6 py-4 rounded-lg border border-red-700">
              {@error}
            </div>
          {/if}

          <button
            $click="create_game"
            class="group relative bg-gradient-to-r from-green-600 to-blue-600 hover:from-green-700 hover:to-blue-700 text-white font-bold py-4 px-12 text-xl rounded-lg transition-all duration-300 transform hover:scale-105 shadow-lg hover:shadow-xl"
          >
            <span class="relative z-10">🚀 Démarrer une partie</span>
          </button>
        </div>

        <div class="grid md:grid-cols-2 gap-12 mb-16">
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

        <div class="bg-gray-800 p-8 rounded-lg border border-gray-700 mb-12">
          <h3 class="text-2xl font-bold text-orange-400 mb-6 flex items-center">
            <span class="mr-3">⌨️</span>Contrôles clavier
          </h3>
          <div class="grid md:grid-cols-2 gap-8">
            <div>
              <h4 class="text-lg font-semibold text-gray-200 mb-3">Cartes Séries</h4>
              <div class="flex flex-wrap gap-2">
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">A</span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">Z</span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">E</span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">R</span>
                <span class="bg-green-700 text-green-100 px-3 py-1 rounded font-mono font-bold">T</span>
              </div>
            </div>
            <div>
              <h4 class="text-lg font-semibold text-gray-200 mb-3">Actions</h4>
              <div class="space-y-2">
                <div>
                  <span class="bg-red-700 text-red-100 px-3 py-1 rounded font-mono font-bold mr-2">I</span>
                  Jouer Ligretto
                </div>
                <div>
                  <span class="bg-blue-700 text-blue-100 px-3 py-1 rounded font-mono font-bold mr-2">O</span>
                  Jouer deck
                </div>
                <div>
                  <span class="bg-purple-700 text-purple-100 px-3 py-1 rounded font-mono font-bold mr-2">P</span>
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

  def action(:create_game, _params, component) do
    put_command(component, :create_game)
  end

  def action(:game_created, params, component) do
    put_page(component, LigrettholWeb.Hologram.GamePage, game_id: params.game_id)
  end

  def action(:create_failed, _params, component) do
    put_state(component, :error, "Erreur lors de la création du jeu")
  end

  def command(:create_game, _params, server) do
    id = Ligretthol.UUID.uuid4()

    case GameSupervisor.create_game(id) do
      {:ok, id} -> put_action(server, :game_created, game_id: id)
      {:error, _reason} -> put_action(server, :create_failed)
    end
  end
end
