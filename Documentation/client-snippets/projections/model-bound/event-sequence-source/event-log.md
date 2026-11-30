```elixir
defmodule MyApp.Events.MbEventSeqLocalEvent do
  use Cratis.Chronicle.Events.EventType, id: "mb-event-seq-local-event"

  schema do
    field :data, :string
  end
end

defmodule MyApp.ReadModels.MbEventSeqLocalSnapshot do
  use Cratis.Chronicle.ReadModels.ReadModel, event_sequence: "event-log"

  schema do
    field :id, :string
    field :data, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbEventSeqLocalEvent, set: [id: :event_source_id, data: :data])
  end
end
```
