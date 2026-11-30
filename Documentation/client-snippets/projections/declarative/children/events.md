```elixir title="Child lifecycle events"
defmodule MyApp.Events.GroupCreatedForChildEvents do
  use Cratis.Chronicle.Events.EventType, id: "group-created-for-child-events"

  schema do
    field :name, :string
    field :description, :string
  end
end

defmodule MyApp.Events.UserAddedToGroupForChildEvents do
  use Cratis.Chronicle.Events.EventType, id: "user-added-to-group-for-child-events"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.UserRoleChangedForChildEvents do
  use Cratis.Chronicle.Events.EventType, id: "user-role-changed-for-child-events"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.UserRemovedFromGroupForChildEvents do
  use Cratis.Chronicle.Events.EventType, id: "user-removed-from-group-for-child-events"

  schema do
    field :user_id, :string
  end
end
```
