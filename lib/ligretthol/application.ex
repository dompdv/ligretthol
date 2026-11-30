defmodule Ligretthol.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      LigrettholWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:ligretthol, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Ligretthol.PubSub},
      {Registry, keys: :unique, name: Ligretthol.GameRegistry},
      Ligretthol.GameSupervisor,
      # Start a worker by calling: Ligretthol.Worker.start_link(arg)
      # {Ligretthol.Worker, arg},
      # Start to serve requests, typically the last entry
      LigrettholWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Ligretthol.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    LigrettholWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
