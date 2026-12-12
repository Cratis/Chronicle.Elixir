```elixir
defmodule MyApp.Rehearsals.Simulation do
  alias Cratis.Chronicle.Branches
  alias Cratis.Chronicle.Branches.{Branch, BranchLease}

  def start(simulation_id) do
    lease = BranchLease.new([day: 2], [day: 7])
    Branches.start("Simulation", simulation_id, lease, tags: ["what-if"])
  end

  def keep_alive(simulation_id) do
    case Branches.get("Simulation", simulation_id) do
      {:ok, %Branch{status: status} = branch} when status in [:active, :expiring, :expired] ->
        Branches.renew(branch)

      other ->
        other
    end
  end
end
```
