```elixir
defmodule MyApp.Events.FromEventSequenceOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "from-event-sequence-order-created"

  schema do
    field :customer, :string
  end
end

defmodule MyApp.ReadModels.FromEventSequenceOrder do
  use Cratis.Chronicle.ReadModels.ReadModel, event_sequence: "order-management"

  schema do
    field :id, :string
    field :customer, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.FromEventSequenceOrderCreated,
      set: [id: :event_source_id, customer: :customer]
    )
  end
end
```
