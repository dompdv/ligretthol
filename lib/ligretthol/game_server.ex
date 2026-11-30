defmodule Ligretthol.GameServer do
  @moduledoc """
  GenServer that manages a single game_state instance.
  """

  # use restart: :transient to keep the DynamicSupervisor from restarting the process in the case of a normal exit
  use GenServer, restart: :transient
  alias Ligretthol.GameState
  require Logger

  defstruct [:game_state, :round_countdown, revision: 0]

  @timeout :timer.hours(1)
  @inactivity_check_interval :timer.minutes(1)
  @inactivity_timeout :timer.minutes(20)
  @round_countdown 3

  # Client API

  def start_link(game_id) do
    GenServer.start_link(__MODULE__, game_id, name: via_tuple(game_id))
  end

  def game_exists?(game_id) do
    case Registry.lookup(Ligretthol.GameRegistry, game_id) do
      [{_pid, _}] -> true
      [] -> false
    end
  end

  def get_game(game_id), do: GenServer.call(via_tuple(game_id), :get_game)

  # Monotonic counter bumped on every game-state mutation; lets clients ask
  # "anything new since revision N?" instead of resyncing the full state.
  def get_revision(game_id), do: GenServer.call(via_tuple(game_id), :get_revision)

  # Delegated changing state functions

  @delegated_functions [
    :add_player,
    :play_ligretto,
    :play_serie,
    :show_three,
    :play_displayed,
    :switch_stuck_player
  ]

  def add_player(game_id, pseudo), do: call_delegated_function(game_id, :add_player, [pseudo])

  def play_ligretto(game_id, player_id),
    do: call_delegated_function(game_id, :play_ligretto, [player_id])

  def play_serie(game_id, player_id, location),
    do: call_delegated_function(game_id, :play_serie, [player_id, location])

  def show_three(game_id, player_id),
    do: call_delegated_function(game_id, :show_three, [player_id])

  def play_displayed(game_id, player_id),
    do: call_delegated_function(game_id, :play_displayed, [player_id])

  def switch_stuck_player(game_id, player_id),
    do: call_delegated_function(game_id, :switch_stuck_player, [player_id])

  def start_game(game_id), do: GenServer.call(via_tuple(game_id), :start_game)
  def start_another_round(game_id), do: GenServer.call(via_tuple(game_id), :start_another_round)

  # list of players
  defdelegate players(game_state), to: GameState
  # number of players
  defdelegate player_count(game_state), to: GameState
  # Can add another player ?
  defdelegate has_room?(game_state), to: GameState
  # Overall state of the game (:joining,...)
  defdelegate state(game_state), to: GameState
  # Match stats
  defdelegate match_stats(game_state), to: GameState
  # Can start ?
  def can_start?(game_state), do: player_count(game_state) > 1

  # Last event date
  defdelegate last_event(game_state), to: GameState
  # Stacks
  defdelegate stacks(game_state), to: GameState
  # Player decks
  defdelegate players_decks(game_state), to: GameState
  # Number of series
  defdelegate series(game_state), to: GameState
  # Stuck players
  defdelegate stuck_players(game_state), to: GameState
  # Players full (with details)
  defdelegate players_full(game_state), to: GameState
  # Get player deck
  defdelegate get_player_deck(game_state, player_id), to: GameState
  # Check if player is stuck
  defdelegate player_stuck?(game_state, player_id), to: GameState
  # Rounds history
  defdelegate rounds_history(game_state), to: GameState
  # Can start ?

  # Server callbacks

  @impl true
  def init(game_id) do
    schedule_inactivity_check()
    state = %__MODULE__{game_state: GameState.new(game_id)}
    broadcast(state)
    {:ok, state, @timeout}
  end

  #### Handle Call
  @impl true
  # Handle delegated functions
  def handle_call(
        {:delegated_function, function, parameters},
        _from,
        %__MODULE__{game_state: game_state} = state
      ) do
    case apply(GameState, function, [game_state | parameters]) do
      # Case of error management
      {:error, _} = error ->
        {:reply, error, state, @timeout}

      # Case of error management
      {:ok, updated_game_state, _} = result ->
        updated_state = bump_revision(%{state | game_state: updated_game_state})
        broadcast(updated_state, {function, parameters})
        {:reply, result, updated_state, @timeout}

      {:ok, updated_game_state} = result ->
        updated_state = bump_revision(%{state | game_state: updated_game_state})
        broadcast(updated_state, {function, parameters})
        {:reply, result, updated_state, @timeout}

      # No error management, the function in GameState always return a %GameState{}
      updated_game_state ->
        updated_state = bump_revision(%{state | game_state: updated_game_state})
        broadcast(updated_state, {function, parameters})
        {:reply, updated_game_state, updated_state, @timeout}
    end
  end

  def handle_call(:start_game, _from, %__MODULE__{game_state: game_state} = state) do
    # Start the game
    updated_game_state = GameState.start_game(game_state)

    updated_state = %{
      bump_revision(state)
      | game_state: updated_game_state,
        round_countdown: @round_countdown
    }

    schedule_round_countdown()
    # Broadcast the new countdown value and then the new game state
    broadcast_countdown(state, @round_countdown)
    broadcast(updated_state)

    {:reply, :ok, updated_state, @timeout}
  end

  def handle_call(:start_another_round, _from, %__MODULE__{game_state: game_state} = state) do
    # Start the game
    updated_game_state = GameState.start_another_round(game_state)

    updated_state = %{
      bump_revision(state)
      | game_state: updated_game_state,
        round_countdown: @round_countdown
    }

    schedule_round_countdown()
    # Broadcast the new countdown value and then the new game state
    broadcast_countdown(state, @round_countdown)
    broadcast(updated_state)

    {:reply, :ok, updated_state, @timeout}
  end

  def handle_call(:get_game, _from, %__MODULE__{game_state: game_state} = state) do
    {:reply, game_state, state, @timeout}
  end

  def handle_call(:get_game_id, _from, %__MODULE__{game_state: game_state} = state) do
    {:reply, game_state.id, state, @timeout}
  end

  def handle_call(:get_revision, _from, %__MODULE__{revision: revision} = state) do
    {:reply, revision, state, @timeout}
  end

  @impl true
  def handle_info(:timeout, state) do
    {:stop, :normal, state}
  end

  def handle_info(:inactivity_check, %__MODULE__{game_state: game_state} = state) do
    current_time = DateTime.utc_now()
    time_since_last_event = DateTime.diff(current_time, game_state.last_event, :millisecond)

    if time_since_last_event > @inactivity_timeout do
      Logger.info("Ending game #{game_state.id} for inactivity")
      {:stop, :normal, state}
    else
      schedule_inactivity_check()
      {:noreply, state, @timeout}
    end
  end

  def handle_info(
        :round_countdown,
        %__MODULE__{game_state: game_state, round_countdown: countdown} = state
      ) do
    new_countdown = countdown - 1

    if new_countdown > 0 do
      broadcast_countdown(state, new_countdown)
      schedule_round_countdown()
      {:noreply, %{state | round_countdown: new_countdown}, @timeout}
    else
      updated_state = %{bump_revision(state) | game_state: GameState.start_new_round(game_state)}
      broadcast(updated_state)
      {:noreply, updated_state, @timeout}
    end
  end

  def handle_info(_msg, state) do
    Logger.info("handle_info catchall")
    {:noreply, state}
  end

  # Private functions
  defp via_tuple(game_id) do
    {:via, Registry, {Ligretthol.GameRegistry, game_id}}
  end

  defp bump_revision(%__MODULE__{revision: revision} = state) do
    %{state | revision: revision + 1}
  end

  defp schedule_inactivity_check do
    Process.send_after(self(), :inactivity_check, @inactivity_check_interval)
  end

  defp schedule_round_countdown do
    Process.send_after(self(), :round_countdown, 1000)
  end

  defp call_delegated_function(game_id, function, parameters)
       when function in @delegated_functions do
    GenServer.call(via_tuple(game_id), {:delegated_function, function, parameters})
  end

  ## Broadcast utility functions
  # Game updates go to the Hologram realtime channel so connected pages update
  # without a round trip. Hologram.Realtime is the "outside handlers" API,
  # meant for GenServers like this one.
  defp broadcast_countdown(%__MODULE__{game_state: game_state}, countdown) do
    hologram_broadcast({:game, game_state.id}, :countdown,
      value: countdown,
      start: @round_countdown
    )
  end

  def broadcast(state), do: broadcast(state, nil)

  # The sanitized game goes to the shared channel; each player's real deck
  # goes to their own private channel, so hidden cards (hand, ligretto and
  # displayed below the top) never reach another client.
  def broadcast(%__MODULE__{game_state: game_state, revision: revision}, _message) do
    hologram_broadcast({:game, game_state.id}, :game_updated, %{
      game: GameState.public_game(game_state),
      revision: revision
    })

    for player_id <- game_state.players do
      hologram_broadcast({:player, game_state.id, player_id}, :my_deck_updated, %{
        deck: GameState.get_player_deck(game_state, player_id),
        revision: revision
      })
    end
  end

  # Hologram is disabled in some environments (plain `mix phx.server` in dev,
  # `mix test` without Hologram.Test.setup/0) and its PubSub only exists when
  # the Hologram runtime is started. Emit only when it is actually there.
  defp hologram_broadcast(channel, action, params) do
    if Process.whereis(Hologram.PubSub) do
      Hologram.Realtime.broadcast_action(channel, action, params)
    end
  end
end
