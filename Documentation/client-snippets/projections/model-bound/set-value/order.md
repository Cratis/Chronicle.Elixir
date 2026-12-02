```elixir
defmodule MyApp.Events.SetValueOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "set-value-order-placed-v1"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.Events.SetValueOrderCanceled do
  use Cratis.Chronicle.Events.EventType, id: "set-value-order-canceled-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.SetValueOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{SetValueOrderPlaced, SetValueOrderCanceled}

  schema do
    field :id, :string
    field :customer_name, :string
    field :status, :string
  end

  # A `$value(...)` expression sets a literal constant rather than reading a
  # property off the event.
  @impl true
  def define(projection) do
    projection
    |> from(SetValueOrderPlaced,
      set: [id: :event_source_id, customer_name: :customer_name, status: "$value(active)"]
    )
    |> from(SetValueOrderCanceled, set: [status: "$value(canceled)"])
  end
end
```
