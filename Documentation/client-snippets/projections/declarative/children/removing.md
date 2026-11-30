```elixir title="Remove children"
defmodule MyApp.Events.GroupCreatedWithRemoval do
  use Cratis.Chronicle.Events.EventType, id: "group-created-with-removal"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.UserAddedWithRemoval do
  use Cratis.Chronicle.Events.EventType, id: "user-added-with-removal"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.UserRemovedWithRemoval do
  use Cratis.Chronicle.Events.EventType, id: "user-removed-with-removal"

  schema do
    field :user_id, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberWithRemoval do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupWithRemoval do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberWithRemoval}
  end
end

defmodule MyApp.Projections.GroupWithRemovalProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.GroupWithRemoval

  alias MyApp.Events.{GroupCreatedWithRemoval, UserAddedWithRemoval, UserRemovedWithRemoval}

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedWithRemoval)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(UserAddedWithRemoval, key: :user_id, set: [user_id: :user_id, role: :role])
      |> removed_with(UserRemovedWithRemoval, key: :user_id)
    end)
  end
end
```
