```elixir
defmodule MyApp.Rehearsals.QuoteRequested do
  use Cratis.Chronicle.Events.EventType, id: "rehearsals-quote-requested"

  schema do
    field :amount, :integer
  end
end

defmodule MyApp.Rehearsals.QuoteCalculator do
  use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: "Simulation"

  @impl true
  def handle(%MyApp.Rehearsals.QuoteRequested{}, _context), do: :ok
end
```
