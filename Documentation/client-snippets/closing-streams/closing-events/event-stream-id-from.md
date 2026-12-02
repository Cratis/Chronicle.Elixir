```elixir
defmodule MyApp.Events.ClosingEventsBooksReopened do
  use Cratis.Chronicle.Events.EventType, id: "closing-events-books-reopened"

  schema do
    field :period, :string
    field :reason, :string
  end
end

defmodule MyApp.Events.ClosingEventsBooksClosed do
  use Cratis.Chronicle.Events.EventType, id: "closing-events-books-closed"

  schema do
    field :period, :string
    field :closing_balance, :string
  end

  # The stream id comes from the event's own period field, and the reopening event lifts the closure.
  closes_stream event_stream_id_from: :period,
                reopened_by: [MyApp.Events.ClosingEventsBooksReopened]
end
```
