```elixir
defmodule MyApp.Events.FilteringOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "filtering-order-placed"

  schema do
    field :customer_id, :string
    field :total_amount, :string
  end
end

defmodule MyApp.Events.FilteringOrderShipped do
  use Cratis.Chronicle.Events.EventType, id: "filtering-order-shipped"

  schema do
    field :shipped_at, :string
  end
end

defmodule MyApp.ReadModels.FilteringOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :customer_id, :string
    field :total_amount, :string
    field :shipped_at, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.FilteringOrderPlaced,
      set: [customer_id: :customer_id, total_amount: :total_amount]
    )
    |> from(MyApp.Events.FilteringOrderShipped, set: [shipped_at: :shipped_at])
  end
end
```
