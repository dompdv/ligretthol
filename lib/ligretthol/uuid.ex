defmodule Ligretthol.UUID do
  @moduledoc """
  Génération d'UUID v4 sans dépendance externe, basée sur `:crypto`.
  """

  @doc """
  Génère un UUID v4 (aléatoire) au format canonique en minuscules.
  """
  def uuid4 do
    <<a::32, b::16, c::16, d::16, e::48>> = :crypto.strong_rand_bytes(16)

    <<a::32, b::16, 4::4, c::12, 2::2, d::14, e::48>>
    |> encode()
  end

  defp encode(<<a::32, b::16, c::16, d::16, e::48>>) do
    hex(<<a::32>>) <>
      "-" <>
      hex(<<b::16>>) <>
      "-" <>
      hex(<<c::16>>) <>
      "-" <>
      hex(<<d::16>>) <> "-" <> hex(<<e::48>>)
  end

  defp hex(bin), do: Base.encode16(bin, case: :lower)
end
