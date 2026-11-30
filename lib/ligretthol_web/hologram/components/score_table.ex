defmodule LigrettholWeb.Hologram.Components.ScoreTable do
  @moduledoc """
  Round recap and current standings. Ported from
  `LigrettholWeb.GameTable.score_table/1`.
  """

  use Hologram.Component

  prop :match_stats, :map, required: true
  prop :players_full, :list, required: true

  def template do
    ~HOLO"""
    <div class="max-w-6xl mx-auto p-6 bg-white rounded-lg shadow-lg">
      <h2 class="text-2xl font-bold text-center mb-6 text-gray-800">
        Récapitulatif des Manches
      </h2>

      {%if length(@match_stats.rounds_history) > 0}
        <div class="overflow-x-auto">
          <table class="w-full border-collapse border border-gray-300 mb-6">
            <thead>
              <tr class="bg-gray-100">
                <th class="border border-gray-300 px-4 py-3 text-left font-semibold">Manche</th>
                {%for player <- @players_full}
                  <th class="border border-gray-300 px-4 py-3 text-center font-semibold">
                    {player_pseudo(player.id, @players_full)}
                  </th>
                {/for}
                <th class="border border-gray-300 px-4 py-3 text-center font-semibold bg-yellow-100">
                  Gagnant
                </th>
              </tr>
            </thead>
            <tbody>
              {%for round <- indexed(@match_stats.rounds_history)}
                <tr class={row_class(round.index)}>
                  <td class="border border-gray-300 px-4 py-3 font-medium">
                    Manche {round.index}
                  </td>
                  {%for player <- @players_full}
                    <td class="border border-gray-300 px-4 py-3 text-center">
                      <div class="flex flex-col">
                        <span class="font-medium text-blue-600">
                          {Map.get(round.item.round_scores, player.id, 0)}
                        </span>
                        <span class="text-sm text-gray-600">
                          (Total: {Map.get(round.item.current_scores, player.id, 0)})
                        </span>
                      </div>
                    </td>
                  {/for}
                  <td class="border border-gray-300 px-4 py-3 text-center bg-yellow-50">
                    <span class="font-bold text-green-600">
                      🏆 {player_pseudo(round.item.round_winner, @players_full)}
                    </span>
                  </td>
                </tr>
              {/for}
            </tbody>
          </table>
        </div>
        <div class="bg-gradient-to-r from-blue-50 to-purple-50 rounded-lg p-6">
          <h3 class="text-xl font-bold text-center mb-4 text-gray-800">
            Classement Actuel
          </h3>
          <div class="grid gap-4 md:grid-cols-2 lg:grid-cols-4">
            {%for standing <- current_standings(@match_stats.rounds_history, @players_full)}
              <div class={standing_class(standing.position)}>
                <div class="text-lg font-bold text-gray-800">
                  {player_pseudo(standing.entry.id, @players_full)}
                </div>
                <div class={standing_score_class(standing.position)}>
                  {standing.entry.total_score} pts
                </div>
                <div class="text-sm text-gray-600 mt-1">
                  {position_label(standing.position)}
                </div>
                <div class="text-xs text-gray-500 mt-2">
                  Manches gagnées: {standing.entry.rounds_won}
                </div>
              </div>
            {/for}
          </div>
        </div>
      {%else}
        <div class="text-center py-8 text-gray-600">
          <p class="text-lg">Aucune manche n'a encore été jouée.</p>
        </div>
      {/if}
    </div>
    """
  end

  defp row_class(index) do
    if rem(index, 2) == 0, do: "bg-gray-50", else: "bg-white"
  end

  defp player_pseudo(player_id, players_full) do
    case Enum.find(players_full, fn p -> p.id == player_id end) do
      nil -> player_id
      player -> player.pseudo
    end
  end

  defp indexed(list) do
    list
    |> Enum.with_index(1)
    |> Enum.map(fn {item, index} -> %{item: item, index: index} end)
  end

  defp current_standings(rounds_history, players_full) do
    entries =
      case List.last(rounds_history) do
        nil ->
          Enum.map(players_full, fn player -> %{id: player.id, total_score: 0, rounds_won: 0} end)

        last_round ->
          rounds_won_count = Enum.frequencies_by(rounds_history, & &1.round_winner)

          Enum.map(players_full, fn player ->
            total_score = Map.get(last_round.current_scores, player.id, 0)
            rounds_won = Map.get(rounds_won_count, player.id, 0)
            %{id: player.id, total_score: total_score, rounds_won: rounds_won}
          end)
          |> Enum.sort_by(& &1.total_score, :desc)
      end

    indexed(entries)
    |> Enum.map(fn %{item: entry, index: position} -> %{entry: entry, position: position} end)
  end

  defp standing_class(position) do
    case position do
      1 -> "p-4 rounded-lg border-2 text-center bg-yellow-100 border-yellow-400"
      2 -> "p-4 rounded-lg border-2 text-center bg-gray-100 border-gray-400"
      3 -> "p-4 rounded-lg border-2 text-center bg-orange-100 border-orange-400"
      _ -> "p-4 rounded-lg border-2 text-center bg-white border-gray-200"
    end
  end

  defp standing_score_class(position) do
    case position do
      1 -> "text-2xl font-bold mt-2 text-yellow-600"
      2 -> "text-2xl font-bold mt-2 text-gray-600"
      3 -> "text-2xl font-bold mt-2 text-orange-600"
      _ -> "text-2xl font-bold mt-2 text-blue-600"
    end
  end

  defp position_label(1), do: "🥇 1er"
  defp position_label(2), do: "🥈 2ème"
  defp position_label(3), do: "🥉 3ème"
  defp position_label(pos), do: "#{pos}ème"
end
