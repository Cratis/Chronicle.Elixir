```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueEventTypeUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-event-type-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end

  unique_event_type()
end
```
