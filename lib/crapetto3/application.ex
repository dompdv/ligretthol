defmodule Crapetto3.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      Crapetto3Web.Telemetry,
      {DNSCluster, query: Application.get_env(:crapetto3, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Crapetto3.PubSub},
      {Registry, keys: :unique, name: Crapetto3.GameRegistry},
      Crapetto3.GameSupervisor,
      # Start a worker by calling: Crapetto3.Worker.start_link(arg)
      # {Crapetto3.Worker, arg},
      # Start to serve requests, typically the last entry
      Crapetto3Web.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Crapetto3.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    Crapetto3Web.Endpoint.config_change(changed, removed)
    :ok
  end
end
