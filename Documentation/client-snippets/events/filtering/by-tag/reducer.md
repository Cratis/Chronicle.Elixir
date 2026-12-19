```elixir
defmodule MyApp.Events.FilterByTagOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-tag-order-placed"

  schema do
    field :total_cents, :integer
  end
end

defmodule MyApp.ReadModels.FilterByTagPriorityOrderTotals do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :total_cents, :integer
  end
end

defmodule MyApp.Reducers.FilterByTagPriorityOrderTotals do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.FilterByTagPriorityOrderTotals

  alias MyApp.Events.FilterByTagOrderPlaced
  alias MyApp.ReadModels.FilterByTagPriorityOrderTotals

  # Preserve the current state for nonmatching events; the kernel still delivers them.
  @impl true
  def reduce(%FilterByTagOrderPlaced{total_cents: amount}, current, %{tags: tags}) do
    if "priority" in tags do
      total = current || %FilterByTagPriorityOrderTotals{}
      %{total | total_cents: total.total_cents + amount}
    else
      current
    end
  end
end

defmodule MyApp.FilterByTagCheckout do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterByTagOrderPlaced

  def place_priority_order(order_id, total_cents) do
    EventLog.append(order_id, %FilterByTagOrderPlaced{total_cents: total_cents}, tags: ["priority"])
  end
end
```
