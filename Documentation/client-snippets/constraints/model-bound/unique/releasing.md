```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueUserRemoved do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-user-removed"

  schema do
    field :user_id, :string
  end

  remove_constraint("UniqueEmail")
end
```
