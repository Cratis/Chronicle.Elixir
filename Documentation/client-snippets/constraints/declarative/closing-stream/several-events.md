```elixir
defmodule MyApp.Events.ConstraintsDeclarativeClosingReportDeliveredToClient do
  use Cratis.Chronicle.Events.EventType,
    id: "constraints-declarative-closing-report-delivered-to-client"

  schema do
    field :version, :string
  end

  # Declarations that share a name merge into one constraint. They must use the same dimensions.
  closes_stream name: "close-report-version",
                dimensions: [:event_source_id],
                event_stream_id_from: :version
end

defmodule MyApp.Events.ConstraintsDeclarativeClosingReportSuperseded do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-closing-report-superseded"

  schema do
    field :version, :string
  end

  closes_stream name: "close-report-version",
                dimensions: [:event_source_id],
                event_stream_id_from: :version
end
```
