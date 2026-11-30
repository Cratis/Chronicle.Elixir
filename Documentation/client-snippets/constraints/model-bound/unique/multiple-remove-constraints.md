```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueMultiRemoveUserRemoved do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-multi-remove-user-removed"

  schema do
    field :user_id, :string
  end

  remove_constraint("UniqueEmail")
  remove_constraint("UniqueUsername")
end
```
