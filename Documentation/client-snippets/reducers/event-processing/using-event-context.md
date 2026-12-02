```elixir
defmodule EventProcessingContextOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-context-order-placed"

  schema do
    field :order_id, :string
    field :amount, :string
  end
end

defmodule EventProcessingOrderSummaryWithContext do
  defstruct [:order_id, :total, :placed_at, :sequence_number]
end

defmodule EventProcessingOrderSummaryWithContextReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: EventProcessingOrderSummaryWithContext

  alias EventProcessingContextOrderPlaced

  @impl true
  def reduce(%EventProcessingContextOrderPlaced{} = event, _current, context) do
    %EventProcessingOrderSummaryWithContext{
      order_id: event.order_id,
      total: event.amount,
      placed_at: Map.get(context, :occurred),
      sequence_number: Map.get(context, :sequence_number)
    }
  end
end
```
