```elixir
defmodule MyApp.Events.ReducersEventSequenceLogOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reducers-event-sequence-log-order-placed"

  schema do
    field :order_id, :uuid
  end
end

defmodule MyApp.ReadModels.ReducersEventSequenceLocalOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_count, :integer
    field :last_order_at, :datetime
  end
end

defmodule MyApp.Reducers.ReducersEventSequenceLocalOrderSummaryReducer do
  alias MyApp.Events.ReducersEventSequenceLogOrderPlaced
  alias MyApp.ReadModels.ReducersEventSequenceLocalOrderSummary

  # Elixir registers this reducer on the event log without an attribute.
  use Cratis.Chronicle.Reducers.Reducer, model: ReducersEventSequenceLocalOrderSummary

  @impl true
  def reduce(%ReducersEventSequenceLogOrderPlaced{}, current, context) do
    summary = current || %ReducersEventSequenceLocalOrderSummary{}
    {:ok, occurred, _offset} = DateTime.from_iso8601(context.occurred)
    %{summary | order_count: summary.order_count + 1, last_order_at: occurred}
  end
end
```
