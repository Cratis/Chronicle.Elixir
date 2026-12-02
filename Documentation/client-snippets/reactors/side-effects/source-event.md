```elixir
defmodule ReactorSideEffectsSourceEventBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-source-event-book-reserved"

  # Event source ids are plain strings in Elixir — no typed-id wrapper needed.
  schema do
    field :member_id, :string
    field :isbn, :string
  end
end
```
