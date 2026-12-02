```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueEventTypeNamedUserRegistered do
  use Cratis.Chronicle.Events.EventType,
    id: "constraints-model-bound-unique-event-type-named-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end

  # Elixir supports a custom constraint name, but not a custom violation message.
  unique_event_type(name: "UniqueUser")
end
```
