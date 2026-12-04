defmodule LigrettholWeb.Hologram.Components.Board do
  @moduledoc """
  The game board as a single SVG scene with a flat card layer.

  Slots are background rects at fixed positions; every visible card is a
  `<g class="card">` positioned with a CSS `transform: translate(x, y)`.

  All card/button clicks dispatch actions to the page (`target: "page"`);
  a `nil` action disables the binding (spectator mode).
  """

  use Hologram.Component

  prop :scene, :map, required: true

  def template do
    ~HOLO"""
    <svg viewBox="0 0 1280 800" preserveAspectRatio="xMidYMid meet" class="board-svg">
      {%for slot <- @scene.slots}
        <rect
          x={slot.x}
          y={slot.y}
          width={slot.w}
          height={slot.h}
          rx="8"
          class={slot_class(slot)}
        />
        {%if slot[:empty_text]}
          <text
            x={slot.x + div(slot.w, 2)}
            y={slot.y + div(slot.h, 2)}
            text-anchor="middle"
            dominant-baseline="central"
            class="slot-empty-text"
          >{slot[:empty_text]}</text>
        {/if}
        {%if slot[:key_label]}
          <text
            x={slot.x + div(slot.w, 2)}
            y={slot.y + slot.h + 18}
            text-anchor="middle"
            class="key-label"
          >{slot[:key_label]}</text>
        {/if}
        {%if slot[:pile_back] and slot[:empty_text] == nil}
          <rect
            x={slot.x}
            y={slot.y}
            width={slot.w}
            height={slot.h}
            rx="8"
            class="card-fill card-back"
          />
        {/if}
      {/for}

      {%for t <- @scene.texts}
        <text x={t.x} y={t.y} text-anchor={t.anchor} class={t.class}>{t.content}</text>
      {/for}

      {%for b <- @scene.buttons}
        <g $click={button_click(b)}>
          <rect x={b.x} y={b.y} width={b.w} height={b.h} rx="8" class={button_class(b)} />
          {%for t <- b.texts}
            <text
              x={b.x + t.dx}
              y={b.y + t.dy}
              text-anchor="middle"
              dominant-baseline="central"
              class="button-label"
            >{t.content}</text>
          {/for}
          {%if b[:key_label]}
            <text
              x={b.x + div(b.w, 2)}
              y={b.y + b.h + 18}
              text-anchor="middle"
              class="key-label"
            >{b[:key_label]}</text>
          {/if}
        </g>
      {/for}

      {%for card <- @scene.cards}
        <g
          class={card_class(card)}
          style={"transform: translate(#{card.x}px, #{card.y}px)"}
          $click={card_click(card)}
        >
          {%if card.back}
            <rect width={card.w} height={card.h} rx="8" class="card-fill card-back-hidden" />
          {%else}
            <rect
              width={card.w}
              height={card.h}
              rx="8"
              class={"card-fill card-" <> color_class(card.color)}
            />
            <text
              x={div(card.w, 2)}
              y={div(card.h, 2)}
              text-anchor="middle"
              dominant-baseline="central"
              class={card_number_class(card)}
            >{card.number}</text>
          {/if}
        </g>
      {/for}
    </svg>
    """
  end

  defp slot_class(slot) do
    base = "slot slot-" <> kind_class(slot.kind)
    if slot[:flash], do: base <> " slot-flash", else: base
  end

  defp kind_class(:stack), do: "stack"
  defp kind_class(:serie), do: "serie"
  defp kind_class(:ligretto), do: "ligretto"
  defp kind_class(:displayed), do: "displayed"
  defp kind_class(:deck), do: "deck"
  defp kind_class(:panel), do: "panel"

  defp button_class(%{kind: :stuck, stuck: true}), do: "slot button-stuck"
  defp button_class(_b), do: "slot button-normal"

  defp card_class(%{back: true}), do: "card"
  defp card_class(%{action: nil}), do: "card"
  defp card_class(_card), do: "card card-clickable"

  defp card_number_class(%{small: true}), do: "card-number card-number-small"
  defp card_number_class(_card), do: "card-number"

  defp color_class(:red), do: "red"
  defp color_class(:blue), do: "blue"
  defp color_class(:green), do: "green"
  defp color_class(:yellow), do: "yellow"
  defp color_class(_other), do: "gray"

  defp card_click(%{action: nil}), do: nil

  defp card_click(%{action: action, params: params}),
    do: [action: action, target: "page", params: params]

  defp button_click(%{action: action, params: params}),
    do: [action: action, target: "page", params: params]
end
