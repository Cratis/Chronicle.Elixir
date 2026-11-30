```elixir
defmodule MyApp.Events.TaggedOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "tagged-order-placed"

  schema do
    field :customer_id, :string
    field :total, :string
  end
end

defmodule MyApp.TaggedCheckoutService do
  alias MyApp.Events.TaggedOrderPlaced

  def place_order(order_id, customer_id, total) do
    Cratis.Chronicle.append(
      order_id,
      %TaggedOrderPlaced{customer_id: customer_id, total: total},
      tags: ["checkout", "priority"]
    )
  end
end
```
