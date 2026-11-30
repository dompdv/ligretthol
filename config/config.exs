# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Hologram only starts in :dev/:test when HOLOGRAM_START=1 is set (what `mix holo`
# does). Set it here so Hologram is always enabled, for the compiler and the
# runtime alike, without having to remember the variable.
System.put_env("HOLOGRAM_START", "1")

config :ligretthol,
  generators: [timestamp_type: :utc_datetime]

# Configures the endpoint
config :ligretthol, LigrettholWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: LigrettholWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Ligretthol.PubSub

# Configure tailwind (the version is required)
config :tailwind,
  version: "3.4.3",
  ligretthol: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
