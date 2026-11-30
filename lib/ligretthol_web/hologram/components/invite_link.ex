defmodule LigrettholWeb.Hologram.Components.InviteLink do
  @moduledoc """
  Stateful "copy invitation link" button, shared by the lobby and player pages.
  """

  use Hologram.Component

  alias LigrettholWeb.Hologram.Browser

  prop :invite_url, :string, required: true

  def init(_props, component, _server) do
    put_state(component, :copied, false)
  end

  def template do
    ~HOLO"""
    <div class="text-center">
      <button
        $click="copy_invite"
        id="copy-invitation-link"
        class="bg-blue-600 hover:bg-blue-700 text-white font-bold py-2 px-4 rounded-lg"
      >
        Lien d'invitation
      </button>
      {%if @copied}
        <div id="copy-success-message" class="text-green-400 text-sm mt-2 font-medium">
          Copié dans le presse-papier !
        </div>
      {/if}
    </div>
    """
  end

  def action(:copy_invite, _params, component) do
    case Browser.copy_to_clipboard(component.props.invite_url) do
      :ok ->
        component
        |> put_state(:copied, true)
        |> put_action(name: :hide_copied, delay: 2000)

      :error ->
        put_state(component, :copied, false)
    end
  end

  def action(:hide_copied, _params, component) do
    put_state(component, :copied, false)
  end
end
