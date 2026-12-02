```elixir title="The event - an immutable fact"
defmodule MyApp.Events.TestEvent do
  use Cratis.Chronicle.Events.EventType, id: "test-event-v1"

  schema do
    field :message, :string
  end
end
```
