defmodule Ligretthol.Player do
  @moduledoc """
  Player structure.
  """
  defstruct [:id, :pseudo]
  def new(pseudo), do: %__MODULE__{id: Ligretthol.UUID.uuid4(), pseudo: pseudo}
end
