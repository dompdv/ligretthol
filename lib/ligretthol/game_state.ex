defmodule Ligretthol.GameState do
  @moduledoc """
  Core game state management and logic for Ligretthol multiplayer card game.

  This module manages the complete game state including players, cards, stacks,
  and game flow transitions through states: :joining → :round_pending → :round_playing → :round_over → :over.
  Handles card movements, player actions, scoring, and all game rules enforcement.
  """

  @enforce_keys [:id]

  alias Ligretthol.Player

  defstruct [
    :id,
    :last_event,
    # state :joining = waiting for the players to join. Once the players have joined and the overall game starts, we go to the state :round_pending
    #       :round_pending: waiting for the round to start (next step : :round_playing)
    #       :round_playing  = game is currently playing (when the right conditions are met, go to :round_over)
    #       :round_over = the round is over (there will be a display of the scores. when transitionning from this step, it could go back to :round_pending or to :over)
    #       :over = the overall game is over
    state: :joining,
    # Id of the current winner of the game
    winner: nil,
    # Id of the winner of the overall game (after several Plays)
    overall_winner: nil,
    # Number of players
    player_count: 0,
    # List of the player struct (id and pseudo)
    players_full: [],
    # List of the ids of the players
    players: [],
    # Deck of the player %{id_player => player_deck}
    # A card is a tuple {id_player, color, number}, like {"Alice", :red, 5}
    # Colors = :red :blue :green :yellow
    #
    # A player deck is a structure
    # %{
    #   deck : [list of cards that are in the hands of the player, face down]
    #   displayed : [list of cards that have been flipped from the deck of the player 3 by 3. Only the first one is available to play]
    #   ligretto: [list of cards in the ligretto]. The first element of the list is the card which is displayed
    #   series : %{index of the serie => card}. The series are the slots where one card can be put
    # }
    players_decks: %{},
    # Empty slots shared by all players where they create stacks of cards. there are 12 stacks
    # %{id_stack => [list of cards. The first element is the top of the stack]}
    stacks: %{},
    # Keeps track of the number of the last stack played.
    last_stack_played: nil,
    # Number of series for each player (depends of the number of players as stated by the rules)
    series: 0,
    # MapSet of stuck players
    stuck_players: MapSet.new(),
    # %{id_player => score}
    players_scores: nil,
    # %{id_player => last_play_score} (score of the last play)
    last_play_score: %{},
    # Score to win the overall game
    score_to_win: 99,
    # List of round winners in order [winner1, winner2, ...]
    rounds_history: []
  ]

  ### Create a new game
  def new(id) do
    update_last_event(%__MODULE__{id: id})
  end

  ### Getters
  def id(%__MODULE__{state: id}), do: id
  def state(%__MODULE__{state: state}), do: state
  def players(%__MODULE__{players_full: players}), do: players
  def last_event(%__MODULE__{last_event: last_event}), do: last_event
  def stacks(%__MODULE__{stacks: stacks}), do: stacks
  def players_decks(%__MODULE__{players_decks: players_decks}), do: players_decks
  def series(%__MODULE__{series: series}), do: series
  def stuck_players(%__MODULE__{stuck_players: stuck_players}), do: stuck_players
  def players_full(%__MODULE__{players_full: players_full}), do: players_full

  def get_player_deck(%__MODULE__{} = game_state, player_id),
    do: game_state.players_decks[player_id]

  def player_stuck?(%__MODULE__{} = game_state, player_id),
    do: MapSet.member?(game_state.stuck_players, player_id)

  def rounds_history(%__MODULE__{rounds_history: rounds_history}), do: rounds_history

  @doc """
  Returns a copy of the game with every player deck sanitized for public
  broadcast: the hand and every card below the top of the ligretto and
  displayed piles are replaced by `:hidden` placeholders, keeping every
  pile's length so the client can render a stable card list (one entry per
  card, never resized mid-round). Series cards stay (they are face-up on
  the table). A player's real deck only ever travels on their private
  `{:player, game_id, player_id}` channel.
  """
  def public_game(%__MODULE__{} = game_state) do
    decks =
      Map.new(game_state.players_decks, fn {player_id, deck} ->
        {player_id, public_deck(deck)}
      end)

    %__MODULE__{game_state | players_decks: decks}
  end

  defp public_deck(%{deck: deck, ligretto: ligretto, displayed: displayed, series: series}) do
    %{
      deck: List.duplicate(:hidden, length(deck)),
      ligretto: mask_below_top(ligretto),
      displayed: mask_below_top(displayed),
      series: series
    }
  end

  defp mask_below_top([]), do: []

  defp mask_below_top([top | rest]), do: [top | List.duplicate(:hidden, length(rest))]

  #### Setter
  defp set_state(%__MODULE__{} = game_state, new_state) do
    %__MODULE__{game_state | state: new_state}
  end

  defp set_overall_winner(%__MODULE__{} = game_state, new_overall_winner) do
    %__MODULE__{game_state | overall_winner: new_overall_winner}
  end

  defp set_players(%__MODULE__{} = game_state, players) do
    %__MODULE__{
      game_state
      | players: for(p <- players, do: p.id),
        players_full: players,
        player_count: length(players)
    }
  end

  defp set_a_player_deck(%__MODULE__{} = game_state, player, new_deck) do
    %__MODULE__{
      game_state
      | players_decks: Map.put(game_state.players_decks, player, new_deck)
    }
  end

  defp set_stacks(%__MODULE__{} = game_state, new_stacks) do
    %__MODULE__{game_state | stacks: new_stacks}
  end

  defp set_series(%__MODULE__{} = game_state, new_series) do
    %__MODULE__{game_state | series: new_series}
  end

  defp set_stuck_players(%__MODULE__{} = game_state, stuck_players) do
    %__MODULE__{game_state | stuck_players: stuck_players}
  end

  defp reset_stuck_players(%__MODULE__{} = game_state) do
    %__MODULE__{game_state | stuck_players: MapSet.new()}
  end

  defp set_players_scores(%__MODULE__{} = game_state, new_players_score) do
    %__MODULE__{game_state | players_scores: new_players_score}
  end

  defp set_rounds_history(%__MODULE__{} = game_state, new_rounds_history) do
    %__MODULE__{game_state | rounds_history: new_rounds_history}
  end

  defp update_last_event(%__MODULE__{} = game_state) do
    %{game_state | last_event: DateTime.utc_now()}
  end

  ### Player management
  def add_player(%__MODULE__{players: players, players_full: players_full} = game, pseudo)
      when length(players) < 4 do
    available_pseudo =
      Enum.all?(players_full, fn player ->
        String.downcase(player.pseudo) != String.downcase(pseudo)
      end)

    if available_pseudo do
      player = Player.new(pseudo)
      updated_game = game |> set_players([player | players_full]) |> update_last_event()

      {:ok, updated_game, player}
    else
      {:error, :pseudo_taken}
    end
  end

  def add_player(%__MODULE__{}, _pseudo) do
    {:error, :game_full}
  end

  def player_count(%__MODULE__{player_count: player_count}) do
    player_count
  end

  def has_room?(%__MODULE__{player_count: player_count}) do
    player_count < 4
  end

  ############ Game and Round Management Functions

  def start_game(%__MODULE__{} = game_state) do
    game_state
    |> initialize_scores()
    |> set_state(:round_pending)
    |> update_last_event()
  end

  def start_new_round(%__MODULE__{} = game_state) do
    game_state
    |> set_state(:round_playing)
    |> initialize_series()
    |> initialize_players_decks()
    |> initialize_stacks()
    |> reset_stuck_players()
    |> update_last_event()
  end

  def start_another_round(%__MODULE__{} = game_state) do
    game_state
    |> set_state(:round_pending)
    |> update_last_event()
  end

  def match_stats(%__MODULE__{} = game_state) do
    %{
      total_rounds: length(game_state.rounds_history),
      target_score: game_state.score_to_win,
      rounds_history: game_state.rounds_history
    }
  end

  ## Plays

  # Joue une carte du ligretto
  def play_ligretto(%__MODULE__{} = game_state, player) do
    %{ligretto: ligretto} = player_deck = get_player_deck(game_state, player)

    cond do
      ligretto == [] ->
        {:error, game_state}

      playable?(game_state, hd(ligretto)) ->
        [card | r_ligretto] = ligretto
        new_game_state = play_on_stack(game_state, card)
        new_player_deck = %{player_deck | ligretto: r_ligretto}

        new_game_state
        |> set_a_player_deck(player, new_player_deck)
        |> update_winning_move(r_ligretto == [], player)
        |> update_last_event()
        |> add_ok()

      true ->
        {:error, game_state}
    end
  end

  def play_serie(%__MODULE__{} = game_state, player, location) do
    if location < 1 or location > game_state.series do
      {:error, game_state}
    else
      %{series: %{^location => serie} = series} =
        player_deck = get_player_deck(game_state, player)

      cond do
        serie == nil ->
          {:error, game_state}

        playable?(game_state, serie) ->
          new_game_state = play_on_stack(game_state, serie)
          new_player_deck = %{player_deck | series: Map.put(series, location, nil)}

          new_game_state
          |> set_a_player_deck(player, new_player_deck)
          |> ligretto_to_series(player, location)
          |> update_last_event()
          |> add_ok()

        true ->
          {:error, game_state}
      end
    end
  end

  def play_displayed(%__MODULE__{} = game_state, player) do
    %{displayed: displayed} = player_deck = get_player_deck(game_state, player)

    case displayed do
      [] ->
        {:error, game_state}

      [card | r_displayed] ->
        if playable?(game_state, card) do
          new_game_state = play_on_stack(game_state, card)
          new_player_deck = %{player_deck | displayed: r_displayed}

          new_game_state
          |> set_a_player_deck(player, new_player_deck)
          |> update_last_event()
          |> add_ok()
        else
          {:error, game_state}
        end
    end
  end

  # retourne 3 cartes (au maximum) du deck vers la pile displayed
  def show_three(%__MODULE__{} = game_state, player) do
    %{deck: deck, displayed: displayed} = player_deck = get_player_deck(game_state, player)

    # nothing to turn. The diplayed deck becomes the deck (after being reversed)
    {displayed, deck} =
      if Enum.empty?(deck), do: {[], Enum.reverse(displayed)}, else: {displayed, deck}

    # turn 3 cards (or less if there is less than 3 cards in the deck)
    {new_displayed, new_deck} =
      Enum.reduce(
        1..min(3, length(deck)),
        {displayed, deck},
        fn _, {current_disp, current_deck} ->
          [card | r_current_deck] = current_deck
          {[card | current_disp], r_current_deck}
        end
      )

    set_a_player_deck(game_state, player, %{
      player_deck
      | deck: new_deck,
        displayed: new_displayed
    })
    |> update_last_event()
  end

  # helper functions for Play actions
  def play_on_stack(%__MODULE__{} = game_state, card) do
    {stack, stack_content} = playable_stack(game_state, card)

    %{
      game_state
      | stacks: Map.put(game_state.stacks, stack, [card | stack_content]),
        last_stack_played: stack
    }
  end

  defp update_winning_move(%__MODULE__{} = game_state, false, _), do: game_state

  defp update_winning_move(
         %__MODULE__{rounds_history: rounds_history} = game_state,
         true,
         _player
       ) do
    score_update = compute_scores_for_round(game_state)

    updated_game_state =
      game_state
      |> set_state(:round_over)
      |> set_rounds_history(rounds_history ++ [score_update])
      |> set_overall_winner(score_update.current_global_winner)
      |> set_players_scores(score_update.current_scores)
      |> update_last_event()

    if match_over?(updated_game_state),
      do: updated_game_state |> set_state(:over),
      else: updated_game_state
  end

  def match_over?(%__MODULE__{} = game_state) do
    Enum.any?(game_state.players_scores, fn {_, score} -> score >= game_state.score_to_win end)
  end

  # remplir une serie vide d'un joueur avec le ligretto
  defp ligretto_to_series(%__MODULE__{} = game_state, player, location) do
    %{ligretto: ligretto, series: series} = player_deck = get_player_deck(game_state, player)

    if series[location] != nil do
      game_state
    else
      [card | new_ligretto] = ligretto

      new_player_deck = %{
        player_deck
        | ligretto: new_ligretto,
          series: Map.put(series, location, card)
      }

      game_state
      |> set_a_player_deck(player, new_player_deck)
      |> update_winning_move(new_ligretto == [], player)
    end
  end

  # Vérifie si on peut jouer une carte quelque part
  def playable?(_game_state, {_, _color, 1}), do: true

  # Note: number > 1
  def playable?(%__MODULE__{} = game_state, {_, color, number}) do
    Enum.any?(game_state.stacks, fn
      # Can't play an empty stack, because number != 1
      {_, []} -> false
      # Can play is the top card has the same color and the preceding number
      {_, [{_, c, n} | _]} -> c == color and number == n + 1
    end)
  end

  def playable_stack(%__MODULE__{} = game_state, {_, _color, 1}) do
    game_state.stacks
    |> Enum.filter(fn {_, stack} -> Enum.empty?(stack) end)
    |> Enum.random()
  end

  def playable_stack(%__MODULE__{} = game_state, card) do
    {_, color, number} = card

    game_state.stacks
    |> Enum.filter(fn {_, stack} -> not Enum.empty?(stack) end)
    |> Enum.filter(fn {_, [{_, c, n} | _]} -> c == color and number == n + 1 end)
    |> then(fn
      [] -> false
      possible_stacks -> Enum.random(possible_stacks)
    end)
  end

  ##### Score computation
  def compute_scores_for_round(%__MODULE__{} = game_state) do
    %__MODULE__{
      players: players,
      players_scores: players_scores,
      stacks: stacks,
      players_decks: players_decks
    } = game_state

    init_scores = for p <- players, into: %{}, do: {p, 0}
    # Count cards in the stacks per player
    count_stacks =
      stacks
      |> Enum.map(fn {_, stack} -> Enum.map(stack, fn {p, _, _} -> p end) end)
      |> List.flatten()
      |> Enum.frequencies()

    # Default to 0 if no cards
    count_stacks = Map.merge(init_scores, count_stacks)

    # Count number of remaining cards in the ligretto
    ligrettos =
      players_decks
      |> Enum.map(fn {player, %{ligretto: ligretto}} -> {player, length(ligretto)} end)
      |> Map.new()

    # update player scores
    last_play_score = for p <- players, into: %{}, do: {p, count_stacks[p] - 2 * ligrettos[p]}

    # current_global_winner
    sorted_players = Enum.sort(Enum.to_list(last_play_score), fn {_, x}, {_, y} -> x >= y end)
    {round_winner, _} = hd(sorted_players)

    new_player_scores =
      for p <- players, into: %{}, do: {p, last_play_score[p] + players_scores[p]}

    # current_global_winner
    sorted_players = Enum.sort(Enum.to_list(new_player_scores), fn {_, x}, {_, y} -> x >= y end)
    {current_global_winner, _} = hd(sorted_players)

    %{
      round_scores: last_play_score,
      round_winner: round_winner,
      current_scores: new_player_scores,
      current_global_winner: current_global_winner
    }
  end

  ############ New game and round Initialization
  defp initialize_scores(%__MODULE__{} = game_state) do
    init_scores = for x <- game_state.players, into: %{}, do: {x, 0}
    set_players_scores(game_state, init_scores)
  end

  defp initialize_series(%__MODULE__{} = game_state) do
    set_series(game_state, Map.get(%{2 => 5, 3 => 4}, game_state.player_count, 3))
  end

  defp initialize_players_decks(%__MODULE__{} = game_state) do
    Enum.reduce(game_state.players, game_state, fn player, current_state ->
      set_a_player_deck(current_state, player, create_a_deck(game_state, player))
    end)
  end

  defp initialize_stacks(%__MODULE__{} = game_state) do
    stacks = for x <- 1..(game_state.player_count * 4), into: %{}, do: {x, []}
    set_stacks(game_state, stacks)
  end

  defp all_cards(player) do
    for c <- [:red, :green, :blue, :yellow], n <- 1..10, do: {player, c, n}
  end

  defp create_a_deck(%__MODULE__{} = game_state, player) do
    {ligretto, r_deck} = Enum.split(Enum.shuffle(all_cards(player)), 10)
    {for_series, deck} = Enum.split(r_deck, game_state.series)
    series = 1..game_state.series |> Enum.zip(for_series) |> Map.new()

    %{
      deck: deck,
      ligretto: ligretto,
      series: series,
      displayed: []
    }
  end

  ##### Manage stuck players

  # Switch a player's state from stuck to unstuck and vice versa
  # If all the players are stuck, then all their cards are reshuffled
  def switch_stuck_player(%__MODULE__{} = game_state, a_player) do
    game_state
    |> switch_stuck_players_field(a_player)
    |> update_last_event()
    |> trigger_global_reshuffling()
  end

  # Reshuffle a player's deck
  defp reshuffle_a_player_deck(player_deck) do
    %{ligretto: ligretto, deck: deck, displayed: displayed, series: series} = player_deck
    new_deck = Enum.shuffle(ligretto ++ deck ++ displayed ++ Map.values(series))
    {new_ligretto, new_deck} = Enum.split(new_deck, Enum.count(ligretto))
    {temp_series, new_deck} = Enum.split(new_deck, Enum.count(series))

    %{
      player_deck
      | ligretto: new_ligretto,
        deck: new_deck,
        displayed: [],
        series: Map.keys(series) |> Enum.zip(temp_series) |> Map.new()
    }
  end

  defp switch_stuck_players_field(%__MODULE__{} = game_state, a_player) do
    if MapSet.member?(game_state.stuck_players, a_player),
      do: game_state |> set_stuck_players(MapSet.delete(game_state.stuck_players, a_player)),
      else: game_state |> set_stuck_players(MapSet.put(game_state.stuck_players, a_player))
  end

  def trigger_global_reshuffling(%__MODULE__{} = game_state) do
    if MapSet.size(game_state.stuck_players) == game_state.player_count do
      Enum.reduce(
        game_state.players_decks,
        game_state,
        fn {player, player_deck}, current_game_state ->
          current_game_state |> set_a_player_deck(player, reshuffle_a_player_deck(player_deck))
        end
      )
      |> reset_stuck_players()
    else
      game_state
    end
  end

  #### Utility functions
  defp add_ok(r), do: {:ok, r}
end
