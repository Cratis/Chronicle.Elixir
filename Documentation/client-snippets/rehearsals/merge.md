```elixir
defmodule MyApp.Rehearsals.Merging do
  alias Cratis.Chronicle.Branches

  def accept_simulation(simulation_id, accepted_sequence_numbers) do
    case Branches.get("Simulation", simulation_id) do
      {:ok, nil} -> {:error, :no_such_simulation}
      {:ok, branch} -> Branches.merge(branch, events: accepted_sequence_numbers)
      error -> error
    end
  end

  def promote_staging, do: Branches.merge_rehearsal("Staging")
end
```
