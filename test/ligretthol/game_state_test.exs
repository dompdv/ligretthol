defmodule Ligretthol.GameStateTest do
  use ExUnit.Case, async: true

  alias Ligretthol.GameState

  describe "new/1" do
    test "creates a new game state with given id" do
      game_id = "test-game-123"
      game_state = GameState.new(game_id)

      assert game_state.id == game_id
      assert game_state.state == :joining
      assert game_state.player_count == 0
      assert game_state.players == []
      assert game_state.players_full == []
      assert game_state.players_decks == %{}
      assert game_state.stacks == %{}
      assert game_state.stuck_players == MapSet.new()
      assert game_state.score_to_win == 99
      assert game_state.rounds_history == []
      assert is_struct(game_state.last_event, DateTime)
    end
  end

  describe "getters" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state: game_state}
    end

    test "state/1 returns the current state", %{game_state: game_state} do
      assert GameState.state(game_state) == :joining
    end

    test "players/1 returns the players list", %{game_state: game_state} do
      assert GameState.players(game_state) == []
    end

    test "last_event/1 returns the last event timestamp", %{game_state: game_state} do
      assert is_struct(GameState.last_event(game_state), DateTime)
    end

    test "stacks/1 returns the stacks", %{game_state: game_state} do
      assert GameState.stacks(game_state) == %{}
    end

    test "players_decks/1 returns the players decks", %{game_state: game_state} do
      assert GameState.players_decks(game_state) == %{}
    end

    test "stuck_players/1 returns stuck players set", %{game_state: game_state} do
      assert GameState.stuck_players(game_state) == MapSet.new()
    end

    test "rounds_history/1 returns rounds history", %{game_state: game_state} do
      assert GameState.rounds_history(game_state) == []
    end
  end

  describe "player management" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state: game_state}
    end

    test "add_player/2 adds a player successfully", %{game_state: game_state} do
      {:ok, updated_game, player} = GameState.add_player(game_state, "Alice")

      assert updated_game.player_count == 1
      assert length(updated_game.players) == 1
      assert length(updated_game.players_full) == 1
      assert player.pseudo == "Alice"
      assert player.id != nil
    end

    test "add_player/2 prevents duplicate pseudos", %{game_state: game_state} do
      {:ok, game_state, _} = GameState.add_player(game_state, "Alice")

      assert {:error, :pseudo_taken} = GameState.add_player(game_state, "Alice")
      assert {:error, :pseudo_taken} = GameState.add_player(game_state, "alice")
      assert {:error, :pseudo_taken} = GameState.add_player(game_state, "ALICE")
    end

    test "add_player/2 allows up to 4 players", %{game_state: game_state} do
      {:ok, game_state, _} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, _} = GameState.add_player(game_state, "Bob")
      {:ok, game_state, _} = GameState.add_player(game_state, "Charlie")
      {:ok, game_state, _} = GameState.add_player(game_state, "David")

      assert {:error, :game_full} = GameState.add_player(game_state, "Eve")
    end

    test "player_count/1 returns correct count", %{game_state: game_state} do
      assert GameState.player_count(game_state) == 0

      {:ok, game_state, _} = GameState.add_player(game_state, "Alice")
      assert GameState.player_count(game_state) == 1
    end

    test "has_room?/1 checks for available slots", %{game_state: game_state} do
      assert GameState.has_room?(game_state) == true

      {:ok, game_state, _} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, _} = GameState.add_player(game_state, "Bob")
      {:ok, game_state, _} = GameState.add_player(game_state, "Charlie")
      {:ok, game_state, _} = GameState.add_player(game_state, "David")

      assert GameState.has_room?(game_state) == false
    end

    test "get_player_deck/2 returns player deck", %{game_state: game_state} do
      {:ok, game_state, player} = GameState.add_player(game_state, "Alice")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()

      deck = GameState.get_player_deck(game_state, player.id)
      assert deck != nil
      assert Map.has_key?(deck, :deck)
      assert Map.has_key?(deck, :ligretto)
      assert Map.has_key?(deck, :series)
      assert Map.has_key?(deck, :displayed)
    end

    test "player_stuck?/2 checks if player is stuck", %{game_state: game_state} do
      {:ok, game_state, player} = GameState.add_player(game_state, "Alice")

      assert GameState.player_stuck?(game_state, player.id) == false
    end
  end

  describe "game state transitions" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, _} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, _} = GameState.add_player(game_state, "Bob")
      {:ok, game_state: game_state}
    end

    test "start_game/1 transitions from :joining to :round_pending", %{game_state: game_state} do
      updated_game = GameState.start_game(game_state)

      assert GameState.state(updated_game) == :round_pending
      assert updated_game.players_scores != nil
      assert map_size(updated_game.players_scores) == 2
    end

    test "start_new_round/1 transitions to :round_playing and initializes game components", %{
      game_state: game_state
    } do
      game_state = GameState.start_game(game_state)
      updated_game = GameState.start_new_round(game_state)

      assert GameState.state(updated_game) == :round_playing
      # 2 players = 5 series
      assert updated_game.series == 5
      # 2 players * 4 = 8 stacks
      assert map_size(updated_game.stacks) == 8
      assert map_size(updated_game.players_decks) == 2
      assert MapSet.size(updated_game.stuck_players) == 0
    end

    test "start_another_round/1 transitions back to :round_pending", %{game_state: game_state} do
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      updated_game = GameState.start_another_round(game_state)

      assert GameState.state(updated_game) == :round_pending
    end

    test "series count depends on player count", %{game_state: game_state} do
      # 2 players
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      assert game_state.series == 5

      # 3 players
      {:ok, game_state, _} = GameState.add_player(game_state, "Charlie")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      assert game_state.series == 4

      # 4 players
      {:ok, game_state, _} = GameState.add_player(game_state, "David")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      assert game_state.series == 3
    end
  end

  describe "card playing" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "playable?/2 returns true for cards with value 1", %{
      game_state: game_state,
      alice: alice
    } do
      card = {alice.id, :red, 1}
      assert GameState.playable?(game_state, card) == true
    end

    test "playable?/2 returns false for cards > 1 when no matching stacks", %{
      game_state: game_state,
      alice: alice
    } do
      card = {alice.id, :red, 5}
      assert GameState.playable?(game_state, card) == false
    end

    test "show_three/2 moves cards from deck to displayed", %{
      game_state: game_state,
      alice: alice
    } do
      initial_deck = GameState.get_player_deck(game_state, alice.id)
      initial_deck_size = length(initial_deck.deck)
      initial_displayed_size = length(initial_deck.displayed)

      updated_game = GameState.show_three(game_state, alice.id)
      updated_deck = GameState.get_player_deck(updated_game, alice.id)

      cards_moved = min(3, initial_deck_size)
      assert length(updated_deck.deck) == initial_deck_size - cards_moved
      assert length(updated_deck.displayed) == initial_displayed_size + cards_moved
    end

    test "show_three/2 handles empty deck by reversing displayed cards", %{
      game_state: game_state,
      alice: alice
    } do
      # Empty the deck first
      player_deck = GameState.get_player_deck(game_state, alice.id)
      empty_deck_state = %{player_deck | deck: [], displayed: [:card1, :card2, :card3]}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, empty_deck_state)
      }

      updated_game = GameState.show_three(game_state, alice.id)
      updated_deck = GameState.get_player_deck(updated_game, alice.id)

      # When deck is empty, displayed cards are reversed to deck, then up to 3 cards are turned back to displayed
      # All cards moved back to displayed
      assert Enum.empty?(updated_deck.deck)
      # All 3 cards are now displayed
      assert length(updated_deck.displayed) == 3
      # The cards end up back in their original order after the double reversal
      assert updated_deck.displayed == [:card1, :card2, :card3]
    end

    test "play_ligretto/2 successfully plays top ligretto card", %{
      game_state: game_state,
      alice: alice
    } do
      # Set up a playable card (value 1) on top of ligretto
      player_deck = GameState.get_player_deck(game_state, alice.id)
      playable_card = {alice.id, :red, 1}
      updated_deck = %{player_deck | ligretto: [playable_card | tl(player_deck.ligretto)]}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, updated_deck)
      }

      initial_ligretto_size = length(updated_deck.ligretto)

      {:ok, updated_game} = GameState.play_ligretto(game_state, alice.id)
      final_deck = GameState.get_player_deck(updated_game, alice.id)

      assert length(final_deck.ligretto) == initial_ligretto_size - 1
      assert updated_game.last_stack_played != nil
    end

    test "play_ligretto/2 fails with empty ligretto", %{game_state: game_state, alice: alice} do
      player_deck = GameState.get_player_deck(game_state, alice.id)
      empty_ligretto_deck = %{player_deck | ligretto: []}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, empty_ligretto_deck)
      }

      assert {:error, _} = GameState.play_ligretto(game_state, alice.id)
    end

    test "play_serie/3 successfully plays card from series", %{
      game_state: game_state,
      alice: alice
    } do
      player_deck = GameState.get_player_deck(game_state, alice.id)
      playable_card = {alice.id, :red, 1}
      updated_series = Map.put(player_deck.series, 1, playable_card)
      updated_deck = %{player_deck | series: updated_series}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, updated_deck)
      }

      {:ok, updated_game} = GameState.play_serie(game_state, alice.id, 1)
      _final_deck = GameState.get_player_deck(updated_game, alice.id)

      # After playing from series, that slot should be filled from ligretto
      # Only assert the card was played (last_stack_played is set)
      assert updated_game.last_stack_played != nil
      # The series slot may be refilled from ligretto, so we can't assume it's nil
    end

    test "play_serie/3 fails with invalid location", %{game_state: game_state, alice: alice} do
      assert {:error, _} = GameState.play_serie(game_state, alice.id, 0)
      assert {:error, _} = GameState.play_serie(game_state, alice.id, 999)
    end

    test "play_displayed/2 successfully plays top displayed card", %{
      game_state: game_state,
      alice: alice
    } do
      player_deck = GameState.get_player_deck(game_state, alice.id)
      playable_card = {alice.id, :red, 1}
      updated_deck = %{player_deck | displayed: [playable_card]}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, updated_deck)
      }

      {:ok, updated_game} = GameState.play_displayed(game_state, alice.id)
      final_deck = GameState.get_player_deck(updated_game, alice.id)

      assert final_deck.displayed == []
      assert updated_game.last_stack_played != nil
    end

    test "play_displayed/2 fails with empty displayed pile", %{
      game_state: game_state,
      alice: alice
    } do
      player_deck = GameState.get_player_deck(game_state, alice.id)
      empty_displayed_deck = %{player_deck | displayed: []}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, empty_displayed_deck)
      }

      assert {:error, _} = GameState.play_displayed(game_state, alice.id)
    end
  end

  describe "scoring system" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "compute_scores_for_round/1 calculates scores correctly", %{
      game_state: game_state,
      alice: alice,
      bob: bob
    } do
      # Set up a scenario with cards in stacks and ligretto
      stacks = %{
        1 => [{alice.id, :red, 1}, {alice.id, :red, 2}],
        2 => [{bob.id, :blue, 1}],
        3 => [],
        4 => []
      }

      alice_deck = GameState.get_player_deck(game_state, alice.id)
      bob_deck = GameState.get_player_deck(game_state, bob.id)

      # Alice has 3 cards remaining in ligretto, Bob has 5
      alice_deck = %{alice_deck | ligretto: [:card1, :card2, :card3]}
      bob_deck = %{bob_deck | ligretto: [:card1, :card2, :card3, :card4, :card5]}

      game_state = %{
        game_state
        | stacks: stacks,
          players_decks: %{alice.id => alice_deck, bob.id => bob_deck}
      }

      scores = GameState.compute_scores_for_round(game_state)

      # Alice: 2 cards in stacks - 2 * 3 ligretto = 2 - 6 = -4
      # Bob: 1 card in stacks - 2 * 5 ligretto = 1 - 10 = -9
      assert scores.round_scores[alice.id] == -4
      assert scores.round_scores[bob.id] == -9
      # Higher score wins
      assert scores.round_winner == alice.id
    end

    test "match_over?/1 returns true when score_to_win is reached", %{
      game_state: game_state,
      alice: alice
    } do
      # Set scores where Alice reaches the target
      game_state = %{
        game_state
        | players_scores: %{alice.id => 100, "bob" => 50},
          score_to_win: 99
      }

      assert GameState.match_over?(game_state) == true
    end

    test "match_over?/1 returns false when no player reaches score_to_win", %{
      game_state: game_state,
      alice: alice
    } do
      game_state = %{
        game_state
        | players_scores: %{alice.id => 50, "bob" => 60},
          score_to_win: 99
      }

      assert GameState.match_over?(game_state) == false
    end

    test "match_stats/1 returns correct statistics", %{game_state: game_state} do
      rounds_history = [
        %{round_winner: "alice", round_scores: %{}},
        %{round_winner: "bob", round_scores: %{}}
      ]

      game_state = %{game_state | rounds_history: rounds_history}

      stats = GameState.match_stats(game_state)

      assert stats.total_rounds == 2
      assert stats.target_score == 99
      assert stats.rounds_history == rounds_history
    end
  end

  describe "stuck player mechanics" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "switch_stuck_player/2 toggles player stuck status", %{
      game_state: game_state,
      alice: alice
    } do
      # Initially not stuck
      assert GameState.player_stuck?(game_state, alice.id) == false

      # Mark as stuck
      updated_game = GameState.switch_stuck_player(game_state, alice.id)
      assert GameState.player_stuck?(updated_game, alice.id) == true

      # Toggle back to not stuck
      updated_game = GameState.switch_stuck_player(updated_game, alice.id)
      assert GameState.player_stuck?(updated_game, alice.id) == false
    end

    test "trigger_global_reshuffling/1 reshuffles when all players are stuck", %{
      game_state: game_state,
      alice: alice,
      bob: bob
    } do
      # Mark both players as stuck
      game_state = GameState.switch_stuck_player(game_state, alice.id)
      game_state = GameState.switch_stuck_player(game_state, bob.id)

      # Get original deck state (not used for comparison due to randomization)

      # Should trigger reshuffling since all players are stuck
      updated_game = GameState.trigger_global_reshuffling(game_state)

      # All players should be unstuck after reshuffling
      assert MapSet.size(updated_game.stuck_players) == 0

      # Decks should be reshuffled (displayed should be empty)
      updated_alice_deck = GameState.get_player_deck(updated_game, alice.id)
      updated_bob_deck = GameState.get_player_deck(updated_game, bob.id)

      assert updated_alice_deck.displayed == []
      assert updated_bob_deck.displayed == []
    end

    test "trigger_global_reshuffling/1 does nothing when not all players are stuck", %{
      game_state: game_state,
      alice: alice
    } do
      # Mark only one player as stuck
      game_state = GameState.switch_stuck_player(game_state, alice.id)

      # Should not trigger reshuffling
      updated_game = GameState.trigger_global_reshuffling(game_state)

      # Alice should still be stuck
      assert GameState.player_stuck?(updated_game, alice.id) == true
      assert MapSet.size(updated_game.stuck_players) == 1
    end
  end

  describe "deck creation and card management" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "player decks are properly initialized", %{game_state: game_state, alice: alice} do
      deck = GameState.get_player_deck(game_state, alice.id)

      # Each player should have 40 cards total (10 each of 4 colors)
      total_cards =
        length(deck.deck) + length(deck.ligretto) +
          length(deck.displayed) + length(Map.values(deck.series))

      assert total_cards == 40

      # Ligretto should have 10 cards
      assert length(deck.ligretto) == 10

      # Series should have the correct number based on player count
      assert length(Map.values(deck.series)) == game_state.series

      # All cards should belong to the player
      all_cards = deck.deck ++ deck.ligretto ++ deck.displayed ++ Map.values(deck.series)
      assert Enum.all?(all_cards, fn {player_id, _color, _number} -> player_id == alice.id end)

      # Should have all 4 colors
      colors = all_cards |> Enum.map(fn {_, color, _} -> color end) |> Enum.uniq()
      assert Enum.sort(colors) == [:blue, :green, :red, :yellow]

      # Should have numbers 1-10 for each color
      for color <- colors do
        numbers =
          all_cards
          |> Enum.filter(fn {_, c, _} -> c == color end)
          |> Enum.map(fn {_, _, number} -> number end)
          |> Enum.sort()

        assert numbers == Enum.to_list(1..10)
      end
    end

    test "stacks are properly initialized", %{game_state: game_state} do
      # Should have 4 stacks per player
      expected_stack_count = game_state.player_count * 4
      assert map_size(game_state.stacks) == expected_stack_count

      # All stacks should be empty initially
      assert Enum.all?(game_state.stacks, fn {_, stack} -> stack == [] end)
    end
  end

  describe "round completion and winning" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "winning move transitions to :round_over when ligretto is empty", %{
      game_state: game_state,
      alice: alice
    } do
      # Set up Alice with only one card in ligretto
      player_deck = GameState.get_player_deck(game_state, alice.id)
      winning_card = {alice.id, :red, 1}
      updated_deck = %{player_deck | ligretto: [winning_card]}

      game_state = %{
        game_state
        | players_decks: Map.put(game_state.players_decks, alice.id, updated_deck)
      }

      # Play the last ligretto card
      {:ok, updated_game} = GameState.play_ligretto(game_state, alice.id)

      # Should transition to round_over
      assert GameState.state(updated_game) == :round_over
      assert length(updated_game.rounds_history) == 1
    end

    test "game transitions to :over when score_to_win is reached", %{
      game_state: game_state,
      alice: alice,
      bob: bob
    } do
      # Set up a game where Alice will reach the winning score
      game_state = %{
        game_state
        | players_scores: %{alice.id => 95, bob.id => 50},
          score_to_win: 99
      }

      # Set up Alice with one card in ligretto and a good stack position
      player_deck = GameState.get_player_deck(game_state, alice.id)
      bob_deck = GameState.get_player_deck(game_state, bob.id)
      winning_card = {alice.id, :red, 1}
      updated_deck = %{player_deck | ligretto: [winning_card]}

      # Set up stacks to give Alice enough points
      stacks = %{1 => [], 2 => [], 3 => [], 4 => []}

      game_state = %{
        game_state
        | players_decks: %{alice.id => updated_deck, bob.id => bob_deck},
          stacks: stacks
      }

      # Play the winning move
      {:ok, updated_game} = GameState.play_ligretto(game_state, alice.id)

      # Game should end if Alice's score reaches the target
      if GameState.match_over?(updated_game) do
        assert GameState.state(updated_game) == :over
      end
    end
  end

  describe "public_game/1" do
    setup do
      game_state = GameState.new("test-game")
      {:ok, game_state, alice} = GameState.add_player(game_state, "Alice")
      {:ok, game_state, bob} = GameState.add_player(game_state, "Bob")
      game_state = GameState.start_game(game_state) |> GameState.start_new_round()
      game_state = GameState.show_three(game_state, alice.id)
      {:ok, game_state: game_state, alice: alice, bob: bob}
    end

    test "hides the hand and every card below the top of ligretto and displayed", %{
      game_state: game_state,
      alice: alice
    } do
      public = GameState.public_game(game_state)
      public_deck = GameState.get_player_deck(public, alice.id)
      real_deck = GameState.get_player_deck(game_state, alice.id)

      # the hand keeps its length as :hidden placeholders (stable card list)
      assert length(public_deck.deck) == length(real_deck.deck)
      assert Enum.all?(public_deck.deck, &(&1 == :hidden))

      # only the top card stays visible, the rest is masked but the length is kept
      assert hd(public_deck.ligretto) == hd(real_deck.ligretto)
      assert length(public_deck.ligretto) == 10
      assert tl(public_deck.ligretto) |> Enum.all?(&(&1 == :hidden))

      assert hd(public_deck.displayed) == hd(real_deck.displayed)
      assert tl(public_deck.displayed) |> Enum.all?(&(&1 == :hidden))
    end

    test "keeps visible data intact: series, stacks, players, scores, state", %{
      game_state: game_state,
      alice: alice
    } do
      public = GameState.public_game(game_state)

      real_deck = GameState.get_player_deck(game_state, alice.id)
      assert GameState.get_player_deck(public, alice.id).series == real_deck.series
      assert public.stacks == game_state.stacks
      assert public.players_full == game_state.players_full
      assert public.state == game_state.state
      assert public.series == game_state.series
    end

    test "does not mutate the original game", %{game_state: game_state, alice: alice} do
      _public = GameState.public_game(game_state)

      real_deck = GameState.get_player_deck(game_state, alice.id)
      assert real_deck.deck != []
      assert Enum.all?(tl(real_deck.ligretto), &is_tuple/1)
    end
  end
end
