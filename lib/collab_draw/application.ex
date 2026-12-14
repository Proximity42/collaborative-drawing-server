defmodule CollabDraw.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      CollabDrawWeb.Telemetry,
      CollabDraw.Repo,
      {DNSCluster, query: Application.get_env(:collab_draw, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: CollabDraw.PubSub},
      {Registry, keys: :unique, name: CollabDraw.BoardRegistry},
      {DynamicSupervisor, name: CollabDraw.BoardSupervisor, strategy: :one_for_one},
      # Start a worker by calling: CollabDraw.Worker.start_link(arg)
      # {CollabDraw.Worker, arg},
      # Start to serve requests, typically the last entry
      CollabDrawWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: CollabDraw.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CollabDrawWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
