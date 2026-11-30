```elixir
defmodule MyApp.Events.ClosingEventsVersionReinstated do
  use Cratis.Chronicle.Events.EventType, id: "closing-events-version-reinstated"

  schema do
    field :version, :string
  end
end

# The Elixir client declares a closing event on the event type itself. Declarations
# that share a name merge into one constraint.
defmodule MyApp.Events.ClosingEventsVersionSuperseded do
  use Cratis.Chronicle.Events.EventType, id: "closing-events-version-superseded"

  schema do
    field :version, :string
  end

  closes_stream name: "close-superseded-version",
                dimensions: [:event_source_id],
                event_stream_id_from: :version,
                reopened_by: [MyApp.Events.ClosingEventsVersionReinstated]
end
```
