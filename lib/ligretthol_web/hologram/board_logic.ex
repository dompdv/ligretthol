defmodule LigrettholWeb.Hologram.BoardLogic do
  @moduledoc """
  Pure derivation of view data from a `GameState`.

  Everything here is pure and runs both server-side (page `init/3`) and
  client-side (page actions): only `GameState` accessors and Enum/Map
  primitives are used, never the `GameServer` GenServer.
  """

  alias Ligretthol.GameState

  def invite_url(game_id) do
    LigrettholWeb.Endpoint.url() <> "/game/" <> game_id
  end

  @doc """
  Derives every display field from the game struct for the given player
  (`nil` for a spectator).
  """
  def view_data(game, player_id) do
    players_full = GameState.players_full(game)

    %{
      game_state: GameState.state(game),
      players_full: players_full,
      player_count: GameState.player_count(game),
      can_start: GameState.player_count(game) > 1,
      series_count: GameState.series(game),
      stacks_data: stacks_data(game),
      match_stats: GameState.match_stats(game),
      slots: slots(players_full),
      current_player: current_player(players_full, player_id),
      current_player_data: current_player_data(game, player_id),
      other_players_data: other_players_data(game, players_full, player_id)
    }
  end

  def stacks_data(game) do
    stacks = GameState.stacks(game)

    for stack_id <- 1..16, into: %{} do
      stack = Map.get(stacks, stack_id, [])
      top_card = if stack == [], do: nil, else: hd(stack)
      {stack_id, %{top_card: top_card, is_empty: stack == []}}
    end
  end

  def slots(players_full) do
    Enum.take(players_full ++ [nil, nil, nil, nil], 4)
  end

  def current_player(_players_full, nil), do: nil

  def current_player(players_full, player_id) do
    Enum.find(players_full, fn player -> player.id == player_id end)
  end

  def current_player_data(_game, nil), do: nil

  def current_player_data(game, player_id) do
    player_data(game, player_id)
  end

  def other_players_data(game, players_full, player_id) do
    players_full
    |> Enum.reject(&(&1.id == player_id))
    |> Enum.map(&player_data(game, &1.id))
  end

  def player_data(game, player_id) do
    deck = GameState.get_player_deck(game, player_id)

    %{
      player: current_player(GameState.players_full(game), player_id),
      deck: deck,
      is_stuck: player_stuck?(game, player_id),
      ligretto_count: ligretto_count(deck),
      displayed_top: list_top(deck && deck.displayed),
      ligretto_top: list_top(deck && deck.ligretto)
    }
  end

  # The stuck_players MapSet is read through its inner map so this stays
  # client-safe (the MapSet module is not part of Hologram's client runtime).
  def player_stuck?(game, player_id) do
    game.stuck_players |> Map.get(:map, %{}) |> Map.has_key?(player_id)
  end

  defp ligretto_count(nil), do: 0
  defp ligretto_count(deck), do: length(deck.ligretto)

  defp list_top(nil), do: nil
  defp list_top([]), do: nil
  defp list_top([top | _rest]), do: top

  ## SVG scene: flat-layer board
  ##
  ## The board is a single <svg viewBox="0 0 1280 800">. Slots are background
  ## rects at fixed positions; every card is a <g class="card>" positioned
  ## with a CSS `transform: translate(x, y)`. The card list is stable for the
  ## whole round — one entry per card, hidden ones rendered face-down — and
  ## sorted by id (the {player, color, number} tuple, unique per game), so a
  ## card that moves only changes its own x/y and the DOM node follows it.

  # The <svg viewBox="0 0 1280 800"> in Components.Board matches these
  # dimensions; positions below are in viewBox user units.
  @card_w 84
  @card_h 118
  @small_w 40
  @small_h 56
  @margin 24
  @center_right 888
  @sidebar_x 904
  @sidebar_w 352
  @sidebar_panel_h 168
  @sidebar_panel_gap 12
  @small_step 46
  @stack_gap 16
  @stack_step_x @card_w + @stack_gap
  @stack_step_y @card_h + @stack_gap
  @bottom_step @card_w
  @bottom_y 600
  @bottom_card_y 616

  @doc """
  Builds the whole SVG scene for the board: background slots, free texts,
  buttons and the flat, id-sorted, stable list of cards with their absolute
  positions (hidden cards included, rendered face-down). `player_id` is
  `nil` for a spectator (no action zone, every player in the sidebar).
  """
  def svg_scene(game, player_id) do
    players = GameState.players_full(game)
    series_count = GameState.series(game)
    others = Enum.reject(players, &(&1.id == player_id))
    current = Enum.find(players, &(&1.id == player_id))

    slots =
      central_stack_slots() ++
        sidebar_slots(others, series_count) ++
        current_slots(current, series_count)

    cards =
      (central_cards(game) ++
         sidebar_cards(game, others, series_count) ++
         current_cards(game, current, series_count, player_id))
      |> Enum.sort_by(& &1.id)

    # Plain map, not a MapSet: svg_scene also runs client-side (in the
    # :game_updated action), and the MapSet module is not part of Hologram's
    # client runtime.
    occupied = Map.new(cards, &{&1.slot_key, true})

    slots =
      Enum.map(slots, fn slot ->
        empty = if Map.has_key?(occupied, slot.key), do: nil, else: empty_text_for(slot)

        # Pile slots (ligretto, displayed, deck) can hold face-down cards.
        # The Board paints a single decorative card back on them (under every
        # card) because the pile's own back cards render invisibly: the card
        # list is sorted by id for DOM stability, and that sort says nothing
        # about pile depth, so a back could otherwise paint over the face-up
        # top card of its own pile.
        slot |> Map.put(:empty_text, empty) |> Map.put(:pile_back, pile_back?(slot.kind))
      end)

    %{
      slots: slots,
      cards: cards,
      texts: sidebar_texts(game, others),
      buttons: current_buttons(game, current, series_count, player_id)
    }
  end

  @doc """
  Compares two scenes and returns the set of slot keys that received a new
  (or different) card: `slot_key => true`. Pure and client-safe, used to
  flash the destination slots on every game update.
  """
  def flash_slots(nil, _new_scene), do: %{}

  def flash_slots(old_scene, new_scene) do
    old = Map.new(old_scene.cards, &{&1.slot_key, &1.id})

    for card <- new_scene.cards, Map.get(old, card.slot_key) != card.id, into: %{} do
      {card.slot_key, true}
    end
  end

  @doc """
  Marks the slots of `scene` whose key is in `flashes` with `flash: true`,
  so `Components.Board` renders them with the `slot-flash` CSS animation.
  """
  def with_flashes(scene, flashes) do
    slots =
      Enum.map(scene.slots, fn slot ->
        if Map.has_key?(flashes, slot.key), do: Map.put(slot, :flash, true), else: slot
      end)

    %{scene | slots: slots}
  end

  defp central_grid_origin do
    grid_w = 4 * @card_w + 3 * @stack_gap
    grid_h = 4 * @card_h + 3 * @stack_gap
    zone_h = @bottom_y - @stack_gap - @margin

    {@margin + div(@center_right - @margin - grid_w, 2), @margin + div(zone_h - grid_h, 2)}
  end

  defp central_stack_pos(id) do
    {x0, y0} = central_grid_origin()
    {x0 + rem(id - 1, 4) * @stack_step_x, y0 + div(id - 1, 4) * @stack_step_y}
  end

  defp central_stack_slots do
    for id <- 1..16 do
      {x, y} = central_stack_pos(id)
      %{key: "central_stack_#{id}", kind: :stack, x: x, y: y, w: @card_w, h: @card_h}
    end
  end

  defp central_cards(game) do
    stacks = GameState.stacks(game)
    Enum.flat_map(1..16, fn id -> central_stack_cards(stacks, id) end)
  end

  # No `card = expr` binding qualifier in a comprehension here on purpose:
  # such qualifiers compile to client-side filter steps that never promote the
  # bound variable, so a following `card != nil` filter reads an undefined
  # variable and crashes the browser-side scene recompute as soon as a stack
  # holds a card. A case in the body binds safely.
  defp central_stack_cards(stacks, id) do
    case list_top(Map.get(stacks, id, [])) do
      nil ->
        []

      card ->
        {x, y} = central_stack_pos(id)
        [card_map(card, "central_stack_#{id}", x, y, @card_w, @card_h, false, false, nil, %{})]
    end
  end

  defp sidebar_panel_y(idx), do: @margin + idx * (@sidebar_panel_h + @sidebar_panel_gap)

  defp sidebar_slots(others, series_count) do
    others
    |> Enum.with_index()
    |> Enum.flat_map(fn {player, idx} ->
      py = sidebar_panel_y(idx)

      panel = %{
        key: "other_player_#{player.id}_panel",
        kind: :panel,
        x: @sidebar_x,
        y: py,
        w: @sidebar_w,
        h: @sidebar_panel_h
      }

      serie_slots =
        for i <- 1..series_count do
          %{
            key: "other_player_#{player.id}_serie_#{i}",
            kind: :serie,
            index: i,
            x: @sidebar_x + 16 + (i - 1) * @small_step,
            y: py + 44,
            w: @small_w,
            h: @small_h
          }
        end

      ligretto = %{
        key: "other_player_#{player.id}_ligretto",
        kind: :ligretto,
        x: @sidebar_x + 16 + series_count * @small_step,
        y: py + 44,
        w: @small_w,
        h: @small_h
      }

      displayed = %{
        key: "other_player_#{player.id}_displayed",
        kind: :displayed,
        x: @sidebar_x + 16 + (series_count + 1) * @small_step,
        y: py + 44,
        w: @small_w,
        h: @small_h
      }

      deck = %{
        key: "other_player_#{player.id}_deck",
        kind: :deck,
        x: @sidebar_x + @sidebar_w - 16 - @small_w,
        y: py + 108,
        w: @small_w,
        h: @small_h
      }

      [panel | serie_slots ++ [ligretto, displayed, deck]]
    end)
  end

  defp sidebar_cards(game, others, series_count) do
    others
    |> Enum.with_index()
    |> Enum.flat_map(fn {player, idx} ->
      deck = GameState.get_player_deck(game, player.id)
      py = sidebar_panel_y(idx)
      prefix = "other_player_#{player.id}"

      deck_cards(deck, fn
        :deck, i, card ->
          card_map(
            card,
            slot_key(prefix, :deck, i),
            @sidebar_x + @sidebar_w - 16 - @small_w,
            py + 108,
            @small_w,
            @small_h,
            true,
            true,
            nil,
            %{}
          )

        :serie, i, card ->
          card_map(
            card,
            slot_key(prefix, :serie, i),
            @sidebar_x + 16 + (i - 1) * @small_step,
            py + 44,
            @small_w,
            @small_h,
            true,
            false,
            nil,
            %{}
          )

        # ligretto: only the top is face-up, the rest is a face-down stack
        :ligretto, i, card ->
          card_map(
            card,
            slot_key(prefix, :ligretto, i),
            @sidebar_x + 16 + series_count * @small_step,
            py + 44,
            @small_w,
            @small_h,
            true,
            i > 0,
            nil,
            %{}
          )

        # displayed: only the top is face-up, the rest is a face-down stack
        :displayed, i, card ->
          card_map(
            card,
            slot_key(prefix, :displayed, i),
            @sidebar_x + 16 + (series_count + 1) * @small_step,
            py + 44,
            @small_w,
            @small_h,
            true,
            i > 0,
            nil,
            %{}
          )
      end)
    end)
  end

  # The top entry of a pile (index 0) carries the zone's own slot key so the
  # background slot is marked occupied; deeper entries get a suffixed key.
  defp slot_key(prefix, zone, 0), do: "#{prefix}_#{zone}"
  defp slot_key(prefix, zone, i), do: "#{prefix}_#{zone}_#{i}"

  defp sidebar_texts(game, others) do
    others
    |> Enum.with_index()
    |> Enum.flat_map(fn {player, idx} ->
      deck = GameState.get_player_deck(game, player.id)
      py = sidebar_panel_y(idx)
      count = if deck, do: length(deck.ligretto), else: 0

      [
        %{
          x: @sidebar_x + 16,
          y: py + 26,
          content: player.pseudo,
          class: "panel-title",
          anchor: "start"
        },
        %{
          x: @sidebar_x + @sidebar_w - 16,
          y: py + 26,
          content: "Ligretto: #{count}",
          class: "panel-count",
          anchor: "end"
        }
      ]
    end)
  end

  defp current_row_x0(series_count) do
    n = series_count + 5
    total_w = n * @bottom_step - (@bottom_step - @card_w)
    @margin + div(@center_right - @margin - total_w, 2)
  end

  defp current_slots(nil, _series_count), do: []

  defp current_slots(_current, series_count) do
    x0 = current_row_x0(series_count)

    serie_slots =
      for i <- 1..series_count do
        %{
          key: "current_player_serie_#{i}",
          kind: :serie,
          index: i,
          x: x0 + (i - 1) * @bottom_step,
          y: @bottom_card_y,
          w: @card_w,
          h: @card_h,
          key_label: String.slice("AZERTY", i - 1, 1)
        }
      end

    ligretto = %{
      key: "current_player_ligretto",
      kind: :ligretto,
      x: x0 + series_count * @bottom_step,
      y: @bottom_card_y,
      w: @card_w,
      h: @card_h,
      key_label: "I"
    }

    displayed = %{
      key: "current_player_displayed",
      kind: :displayed,
      x: x0 + (series_count + 1) * @bottom_step,
      y: @bottom_card_y,
      w: @card_w,
      h: @card_h,
      key_label: "O"
    }

    deck = %{
      key: "current_player_deck",
      kind: :deck,
      x: x0 + (series_count + 4) * @bottom_step,
      y: @bottom_card_y,
      w: @card_w,
      h: @card_h
    }

    serie_slots ++ [ligretto, displayed, deck]
  end

  defp current_cards(_game, nil, _series_count, _player_id), do: []

  defp current_cards(game, _current, series_count, player_id) do
    deck = GameState.get_player_deck(game, player_id)
    x0 = current_row_x0(series_count)

    deck_cards(deck, fn
      :serie, i, card ->
        card_map(
          card,
          slot_key("current_player", :serie, i),
          x0 + (i - 1) * @bottom_step,
          @bottom_card_y,
          @card_w,
          @card_h,
          false,
          false,
          :play_serie,
          %{serie: i}
        )

      # ligretto: only the top is face-up, the rest is a face-down stack
      :ligretto, i, card ->
        card_map(
          card,
          slot_key("current_player", :ligretto, i),
          x0 + series_count * @bottom_step,
          @bottom_card_y,
          @card_w,
          @card_h,
          false,
          i > 0,
          if(i == 0, do: :play_ligretto, else: nil),
          %{}
        )

      # displayed: only the top is face-up, the rest is a face-down stack
      :displayed, i, card ->
        card_map(
          card,
          slot_key("current_player", :displayed, i),
          x0 + (series_count + 1) * @bottom_step,
          @bottom_card_y,
          @card_w,
          @card_h,
          false,
          i > 0,
          if(i == 0, do: :play_displayed, else: nil),
          %{}
        )

      :deck, i, card ->
        card_map(
          card,
          slot_key("current_player", :deck, i),
          x0 + (series_count + 4) * @bottom_step,
          @bottom_card_y,
          @card_w,
          @card_h,
          false,
          true,
          nil,
          %{}
        )
    end)
  end

  defp current_buttons(_game, nil, _series_count, _player_id), do: []

  defp current_buttons(game, _current, series_count, player_id) do
    x0 = current_row_x0(series_count)
    stuck? = player_stuck?(game, player_id)
    half_w = div(@card_w, 2)

    [
      %{
        kind: :show_three,
        x: x0 + (series_count + 2) * @bottom_step,
        y: @bottom_card_y,
        w: @card_w,
        h: @card_h,
        action: :show_three,
        params: %{},
        texts: [
          %{dx: half_w, dy: 53, content: "Retourne"},
          %{dx: half_w, dy: 71, content: "3 cartes"}
        ],
        key_label: "P"
      },
      %{
        kind: :stuck,
        x: x0 + (series_count + 3) * @bottom_step,
        y: @bottom_card_y + 17,
        w: @card_w,
        h: @card_w,
        action: :switch_stuck,
        params: %{},
        texts: [%{dx: half_w, dy: 46, content: if(stuck?, do: "Bloqué", else: "Libre")}],
        stuck: stuck?
      }
    ]
  end

  # Every card of the deck gets an entry, so the card list keeps a stable
  # size and order for the whole round: playing a card only changes its
  # slot_key/position, never the list composition. Hidden cards (the hand,
  # and everything below the top of ligretto/displayed) render face-down.
  defp deck_cards(nil, _make), do: []

  defp deck_cards(deck, make) do
    deck_cards =
      deck.deck
      |> Enum.with_index()
      |> Enum.map(fn {card, i} -> make.(:deck, i, card) end)

    serie_cards = for {i, card} <- deck.series, card != nil, do: make.(:serie, i, card)

    ligretto_cards =
      deck.ligretto
      |> Enum.with_index()
      |> Enum.map(fn {card, i} -> make.(:ligretto, i, card) end)

    displayed_cards =
      deck.displayed
      |> Enum.with_index()
      |> Enum.map(fn {card, i} -> make.(:displayed, i, card) end)

    deck_cards ++ serie_cards ++ ligretto_cards ++ displayed_cards
  end

  defp card_map(card, slot_key, x, y, w, h, small, back, action, params) do
    hidden? = card == :hidden

    %{
      id: card_id(card, slot_key),
      slot_key: slot_key,
      x: x,
      y: y,
      w: w,
      h: h,
      small: small,
      back: back or hidden?,
      color: if(back or hidden?, do: nil, else: elem(card, 1)),
      number: if(back or hidden?, do: nil, else: elem(card, 2)),
      action: action,
      params: params
    }
  end

  # A real card is its own id (the {player, color, number} tuple). A :hidden
  # placeholder gets a synthetic id derived from its slot, unique per entry.
  defp card_id(:hidden, slot_key), do: {:hidden, slot_key}
  defp card_id(card, _slot_key), do: card

  defp pile_back?(kind) when kind in [:ligretto, :displayed, :deck], do: true
  defp pile_back?(_kind), do: false

  defp empty_text_for(%{kind: :stack}), do: "Vide"
  defp empty_text_for(%{kind: :deck}), do: "-"
  defp empty_text_for(%{kind: :panel}), do: nil

  defp empty_text_for(%{kind: :serie, key: key, index: i}) do
    if String.starts_with?(key, "other_player_"), do: "#{i}", else: "Vide"
  end

  defp empty_text_for(%{kind: _other}), do: "-"
end
