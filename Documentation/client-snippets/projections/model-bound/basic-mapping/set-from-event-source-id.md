```elixir
defmodule MyApp.Events.OrderPlacedWithSourceId do
  use Cratis.Chronicle.Events.EventType, id: "order-placed-with-source-id"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.ReadModels.OrderEventSourceReference do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :source, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.OrderPlacedWithSourceId,
      set: [id: :event_source_id, source: :event_source_id]
    )
  end
end
```
