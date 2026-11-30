defmodule Ligretthol.GameSupervisor do
  @moduledoc """
  Dynamic supervisor that manages game server processes.
  """

  use DynamicSupervisor
  alias Ligretthol.GameServer

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  def create_game(id) do
    case DynamicSupervisor.start_child(__MODULE__, {GameServer, id}) do
      {:ok, _pid} -> {:ok, id}
      error -> error
    end
  end

  def list_game_ids do
    DynamicSupervisor.which_children(__MODULE__)
    |> Enum.filter(fn {_id, pid, _type, _modules} -> pid != :undefined end)
    |> Enum.map(fn {_id, pid, _type, _modules} ->
      GenServer.call(pid, :get_game_id)
    end)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
end
