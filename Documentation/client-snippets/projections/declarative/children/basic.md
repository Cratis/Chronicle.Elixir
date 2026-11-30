```elixir title="Projection with children"
defmodule MyApp.Events.GroupCreatedForChildren do
  use Cratis.Chronicle.Events.EventType, id: "group-created-for-children"

  schema do
    field :name, :string
    field :description, :string
  end
end

defmodule MyApp.Events.UserAddedToGroupForChildren do
  use Cratis.Chronicle.Events.EventType, id: "user-added-to-group-for-children"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.UserRoleChangedForChildren do
  use Cratis.Chronicle.Events.EventType, id: "user-role-changed-for-children"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.UserRemovedFromGroupForChildren do
  use Cratis.Chronicle.Events.EventType, id: "user-removed-from-group-for-children"

  schema do
    field :user_id, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberForChildren do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupForChildren do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :description, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberForChildren}
  end
end

defmodule MyApp.Projections.GroupProjectionForChildren do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.GroupForChildren

  alias MyApp.Events.{
    GroupCreatedForChildren,
    UserAddedToGroupForChildren,
    UserRemovedFromGroupForChildren,
    UserRoleChangedForChildren
  }

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedForChildren)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(UserAddedToGroupForChildren,
        key: :user_id,
        set: [user_id: :user_id, role: :role]
      )
      |> from(UserRoleChangedForChildren,
        key: :user_id,
        set: [role: :role]
      )
      |> removed_with(UserRemovedFromGroupForChildren, key: :user_id)
    end)
  end
end
```
