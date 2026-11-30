defmodule LigrettholWeb.Hologram.Components.Card do
  @moduledoc """
  A playing card. The click dispatches the given action to the page
  (`target: "page"`); a `nil` action disables the binding.
  """

  use Hologram.Component

  prop :card, :any, required: true
  prop :action, :atom, default: nil
  prop :params, :map, default: %{}
  prop :small, :boolean, default: false
  prop :tiny, :boolean, default: false

  def template do
    ~HOLO"""
    <div $click={action: @action, target: "page", params: @params} class={card_classes(@card, @small, @tiny)}>
      {elem(@card, 2)}
    </div>
    """
  end

  defp card_classes({_player_id, color, _number}, small, tiny) do
    size =
      cond do
        tiny -> "text-xs"
        small -> "text-sm"
        true -> "text-2xl"
      end

    bg =
      case color do
        :red -> "bg-red-500"
        :blue -> "bg-blue-500"
        :green -> "bg-green-500"
        :yellow -> "bg-yellow-500"
        _ -> "bg-gray-500"
      end

    "text-white rounded font-bold flex items-center justify-center w-full h-full " <>
      size <> " " <> bg
  end
end
