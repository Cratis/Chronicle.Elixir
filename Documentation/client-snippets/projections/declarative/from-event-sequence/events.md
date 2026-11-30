```elixir
defmodule MyApp.Events.DecFromEventSequenceOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-order-created"

  schema do
    field :order_number, :string
    field :customer_id, :string
    field :total_amount, :string
  end
end

defmodule MyApp.Events.DecFromEventSequenceOrderUpdated do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-order-updated"

  schema do
    field :order_number, :string
    field :new_total_amount, :string
  end
end

defmodule MyApp.Events.DecFromEventSequenceOrderShipped do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-order-shipped"

  schema do
    field :order_number, :string
    field :shipped_at, :string
  end
end
```
