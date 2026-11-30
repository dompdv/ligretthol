defmodule LigrettholWeb.Hologram.BoardLogic do
  @moduledoc """
  Pure derivation of view data from a `GameState`, plus slot-change detection
  for the flash animations.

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
  defp list_top(list), do: hd(list)

  ## Animation change detection (ported from PlayerLive)

  def detect_slot_changes(nil, _new_game, _player_id), do: %{}

  def detect_slot_changes(previous_game, new_game, player_id) do
    %{}
    |> detect_central_stack_changes(previous_game, new_game)
    |> detect_current_player_changes(previous_game, new_game, player_id)
    |> detect_other_players_changes(previous_game, new_game, player_id)
  end

  defp detect_central_stack_changes(animations, previous_game, new_game) do
    previous_stacks = GameState.stacks(previous_game)
    new_stacks = GameState.stacks(new_game)

    Enum.reduce(1..16, animations, fn stack_id, acc ->
      previous_top = previous_stacks |> Map.get(stack_id, []) |> list_top()
      new_top = new_stacks |> Map.get(stack_id, []) |> list_top()

      if previous_top != new_top do
        Map.put(acc, "central_stack_#{stack_id}", true)
      else
        acc
      end
    end)
  end

  defp detect_current_player_changes(animations, previous_game, new_game, player_id) do
    previous_deck = GameState.get_player_deck(previous_game, player_id)
    new_deck = GameState.get_player_deck(new_game, player_id)

    if previous_deck == nil or new_deck == nil do
      animations
    else
      animations
      |> check_series_changes(previous_deck, new_deck, "current_player")
      |> check_ligretto_changes(previous_deck, new_deck, "current_player")
      |> check_displayed_changes(previous_deck, new_deck, "current_player")
    end
  end

  defp detect_other_players_changes(animations, previous_game, new_game, player_id) do
    Enum.reduce(GameState.players_full(new_game), animations, fn player, acc ->
      if player.id == player_id do
        acc
      else
        detect_other_player_changes(acc, previous_game, new_game, player.id)
      end
    end)
  end

  defp detect_other_player_changes(animations, previous_game, new_game, player_id) do
    previous_deck = GameState.get_player_deck(previous_game, player_id)
    new_deck = GameState.get_player_deck(new_game, player_id)

    if previous_deck && new_deck do
      animations
      |> check_series_changes(previous_deck, new_deck, "other_player_#{player_id}")
      |> check_ligretto_changes(previous_deck, new_deck, "other_player_#{player_id}")
      |> check_displayed_changes(previous_deck, new_deck, "other_player_#{player_id}")
    else
      animations
    end
  end

  defp check_series_changes(animations, previous_deck, new_deck, slot_prefix) do
    series_count = min(map_size(previous_deck.series), map_size(new_deck.series))

    Enum.reduce(1..series_count, animations, fn serie_index, acc ->
      if Map.get(previous_deck.series, serie_index) != Map.get(new_deck.series, serie_index) do
        Map.put(acc, "#{slot_prefix}_serie_#{serie_index}", true)
      else
        acc
      end
    end)
  end

  defp check_ligretto_changes(animations, previous_deck, new_deck, slot_prefix) do
    previous_top = list_top(previous_deck.ligretto)
    new_top = list_top(new_deck.ligretto)

    if previous_top != new_top or length(previous_deck.ligretto) != length(new_deck.ligretto) do
      Map.put(animations, "#{slot_prefix}_ligretto", true)
    else
      animations
    end
  end

  defp check_displayed_changes(animations, previous_deck, new_deck, slot_prefix) do
    if list_top(previous_deck.displayed) != list_top(new_deck.displayed) do
      Map.put(animations, "#{slot_prefix}_displayed", true)
    else
      animations
    end
  end

  def animation_class(slot_animations, slot_key) do
    if Map.get(slot_animations, slot_key, false), do: "animate-slot-flash", else: ""
  end
end
