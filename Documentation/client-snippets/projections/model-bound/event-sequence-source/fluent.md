```elixir
defmodule MyApp.Events.MbEventSeqFluentOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "mb-event-seq-fluent-order-placed"

  schema do
    field :amount, :float
  end
end

defmodule MyApp.ReadModels.MbEventSeqFluentOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :total_amount, :float
  end
end

defmodule MyApp.Projections.MbEventSeqFluentOrderProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.MbEventSeqFluentOrderSummary,
    event_sequence: "custom-sequence"

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbEventSeqFluentOrderPlaced, set: [total_amount: :amount])
  end
end
```
