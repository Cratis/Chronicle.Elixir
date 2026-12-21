```elixir
defmodule MyApp.Events.ConstraintsDeclarativeClosingMonthReopened do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-closing-month-reopened"

  schema do
    field :month, :string
    field :reason, :string
  end
end

defmodule MyApp.Events.ConstraintsDeclarativeClosingMonthClosed do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-closing-month-closed"

  schema do
    field :month, :string
  end

  closes_stream name: "close-month",
                dimensions: [:event_source_id],
                event_stream_id_from: :month,
                reopened_by: [MyApp.Events.ConstraintsDeclarativeClosingMonthReopened]
end
```
