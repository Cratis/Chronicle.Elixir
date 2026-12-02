```elixir
defmodule MyApp.Events.ConstantKeyOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-order-placed-v1"

  schema do
    field :customer_name, :string
    field :placed_at, :string
  end
end

defmodule MyApp.ReadModels.GlobalOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ConstantKeyOrderPlaced

  schema do
    field :last_customer, :string
    field :last_order_date, :string
  end

  # A literal `$value(...)` key expression routes every event to the same
  # instance, regardless of which event source produced it.
  @impl true
  def define(projection) do
    projection
    |> from(ConstantKeyOrderPlaced,
      key: "$value(global)",
      set: [last_customer: :customer_name, last_order_date: :placed_at]
    )
  end
end
```
