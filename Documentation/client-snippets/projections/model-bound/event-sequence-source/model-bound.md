```elixir
defmodule MyApp.Events.MbEventSeqOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "mb-event-seq-order-placed"

  schema do
    field :amount, :float
  end
end

defmodule MyApp.ReadModels.MbEventSeqOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel, event_sequence: "custom-sequence"

  schema do
    field :id, :string
    field :total_amount, :float
  end

  # Takes the amount from each event, like the other clients' SetFrom mapping.
  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbEventSeqOrderPlaced,
      set: [id: :event_source_id, total_amount: :amount]
    )
  end
end
```
