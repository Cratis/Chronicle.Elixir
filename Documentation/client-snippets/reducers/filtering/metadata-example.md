```elixir
defmodule ReducersFilteringOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reducers-filtering-order-placed"

  schema do
    field :total_amount, :string
  end
end

defmodule ReducersFilteringMetadataExampleService do
  alias ReducersFilteringOrderPlaced

  def place_order(order_id, total_amount) do
    Cratis.Chronicle.append(
      order_id,
      %ReducersFilteringOrderPlaced{total_amount: total_amount},
      tags: ["priority"],
      event_source_type: "order",
      event_stream_type: "fulfillment"
    )
  end
end
```
