defmodule LigrettholWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, etc.

  The web layer is Hologram (see `LigrettholWeb.Hologram`); this module only
  keeps the router/controller plumbing Phoenix needs.
  """

  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Plug.Conn
      import Phoenix.Controller
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:json]

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: LigrettholWeb.Endpoint,
        router: LigrettholWeb.Router,
        statics: LigrettholWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
