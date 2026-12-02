```elixir title="Events used by composite key projections"
defmodule MyApp.Events.CompositeOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "composite-order-created"

  schema do
    field :customer_id, :string
    field :order_number, :string
    field :customer_name, :string
    field :order_date, :string
  end
end

defmodule MyApp.Events.CompositeOrderShipped do
  use Cratis.Chronicle.Events.EventType, id: "composite-order-shipped"

  schema do
    field :customer_id, :string
    field :order_number, :string
    field :shipped_date, :string
  end
end

defmodule MyApp.Events.CompositeUserAction do
  use Cratis.Chronicle.Events.EventType, id: "composite-user-action"

  schema do
    field :user_id, :string
    field :action, :string
    field :details, :string
  end
end
```
