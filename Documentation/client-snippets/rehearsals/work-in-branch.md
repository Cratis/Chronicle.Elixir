```elixir
defmodule MyApp.Rehearsals.PriceChanged do
  use Cratis.Chronicle.Events.EventType, id: "rehearsals-price-changed"

  schema do
    field :price, :integer
  end
end

defmodule MyApp.Rehearsals.PriceSimulation do
  alias Cratis.Chronicle.Branches
  alias Cratis.Chronicle.Branches.BranchLease
  alias Cratis.Chronicle.EventSequences.EventLog

  def simulate(simulation_id, product_id, price) do
    lease = BranchLease.new([hour: 4], [day: 1])

    with {:ok, branch} <- EventLog.branch("Simulation", simulation_id, lease, tags: ["pricing"]),
         simulation = Branches.for_branch(branch),
         :ok <- EventLog.append(product_id, %MyApp.Rehearsals.PriceChanged{price: price}, simulation) do
      {:ok, branch}
    end
  end
end
```
