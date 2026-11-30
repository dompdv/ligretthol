defmodule LigrettholWeb.Hologram.Browser do
  @moduledoc """
  JS interop facade for Hologram pages: clipboard access.
  """

  use Hologram.JS

  @doc """
  Writes the given text to the system clipboard.

  Returns `:ok` on success, `:error` when the clipboard API rejects (non-secure
  context, denied permission) so callers can degrade gracefully.
  """
  def copy_to_clipboard(text) do
    :navigator
    |> JS.get(:clipboard)
    |> JS.call(:writeText, [text])
    |> Task.await()

    :ok
  rescue
    _ -> :error
  end
end
