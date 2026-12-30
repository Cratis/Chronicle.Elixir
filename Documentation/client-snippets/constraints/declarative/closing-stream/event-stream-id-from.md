```elixir
defmodule MyApp.Events.ConstraintsDeclarativeClosingBooksClosed do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-closing-books-closed"

  schema do
    field :period, :string
    field :closing_balance, :string
  end

  closes_stream dimensions: [:event_source_id], event_stream_id_from: :period
end
```
