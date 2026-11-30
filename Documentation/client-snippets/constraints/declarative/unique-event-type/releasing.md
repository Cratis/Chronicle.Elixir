```elixir
defmodule MyApp.Events.ConstraintsUniqueEventTypeShiftStarted do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-event-type-shift-started"

  unique_event_type(name: "OneOpenShift")

  schema do
    field :location, :string
  end
end

defmodule MyApp.Events.ConstraintsUniqueEventTypeShiftEnded do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-event-type-shift-ended"

  remove_constraint "OneOpenShift"

  schema do
  end
end
```
