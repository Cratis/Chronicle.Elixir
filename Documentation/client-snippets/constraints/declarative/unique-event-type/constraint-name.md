```elixir
defmodule MyApp.Events.ConstraintsUniqueEventTypeNamedProjectInitialized do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-event-type-named-project-initialized"
  schema do
  end
end

defmodule MyApp.Constraints.ConstraintsUniqueEventTypeNamedProjectInitialization do
  use Cratis.Chronicle.Events.Constraint

  unique_event_type MyApp.Events.ConstraintsUniqueEventTypeNamedProjectInitialized,
    name: "UniqueProjectInitialization",
    message: "A project can only be initialized once."
end
```
