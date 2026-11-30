```elixir
defmodule MyApp.ModelingEventsOrderId do
  defstruct [:value]
end

defmodule MyApp.ModelingEventsMoney do
  defstruct [:amount, :currency]
end

# Nullable smell — "sometimes there's a discount, sometimes not"
defmodule MyApp.Events.ModelingEventsOrderPlacedWithNullableDiscount do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-order-placed-with-nullable-discount"

  schema do
    field :id, :string
    field :total, :string
    field :discount, :string
  end
end

# Two facts
defmodule MyApp.Events.ModelingEventsOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-order-placed"

  schema do
    field :id, :string
    field :total, :string
  end
end

defmodule MyApp.Events.ModelingEventsDiscountApplied do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-discount-applied"

  schema do
    field :id, :string
    field :amount, :string
  end
end
```
