```elixir
defmodule EventProcessingOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-created"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-item-added"

  schema do
    field :price, :string
  end
end

defmodule EventProcessingOrderSummary do
  defstruct [:order_id, :total, :last_updated]
end

defmodule EventProcessingOrderSummaryReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: EventProcessingOrderSummary

  alias EventProcessingOrderCreated
  alias EventProcessingItemAdded

  # Dispatch matches on the event struct's type, not a method name —
  # Chronicle picks the reduce/3 clause whose first-argument pattern matches
  # the incoming event.
  @impl true
  def reduce(%EventProcessingOrderCreated{} = event, _current, context) do
    %EventProcessingOrderSummary{
      order_id: event.order_id,
      total: 0,
      last_updated: Map.get(context, :occurred)
    }
  end

  # Skip if no order exists yet
  def reduce(%EventProcessingItemAdded{}, nil, _context), do: nil

  def reduce(%EventProcessingItemAdded{} = event, current, context) do
    %{
      current
      | total: current.total + event.price,
        last_updated: Map.get(context, :occurred)
    }
  end
end
```
