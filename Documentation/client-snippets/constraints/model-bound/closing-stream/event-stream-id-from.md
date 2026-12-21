```elixir
defmodule MyApp.Events.ConstraintsModelBoundClosingBooksClosed do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-closing-books-closed"

  schema do
    field :period, :string
    field :closing_balance, :string
  end

  closes_stream event_stream_id_from: :period
end
```
