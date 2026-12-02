```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueEventTypeUserRemoved do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-event-type-user-removed"

  schema do
    field :user_id, :string
  end

  remove_constraint("UniqueUser")
end
```
