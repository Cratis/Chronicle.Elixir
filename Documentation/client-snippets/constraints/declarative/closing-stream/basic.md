```elixir
defmodule MyApp.Events.ConstraintsDeclarativeClosingReportDelivered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-closing-report-delivered"

  schema do
    field :recipient, :string
  end

  closes_stream dimensions: [:event_source_id, :event_stream_type]
end
```
