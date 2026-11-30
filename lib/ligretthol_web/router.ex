defmodule LigrettholWeb.Router do
  use LigrettholWeb, :router

  # Hologram pages are served by the `Hologram.Router` plug in the endpoint,
  # before this router. Only API routes remain here.

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", LigrettholWeb do
    pipe_through :api
  end
end
