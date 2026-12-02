```elixir title="Default parent key"
defmodule MyApp.Events.GroupCreatedWithDefaultParentKey do
  use Cratis.Chronicle.Events.EventType, id: "group-created-with-default-parent-key"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.UserAddedWithDefaultParentKey do
  use Cratis.Chronicle.Events.EventType, id: "user-added-with-default-parent-key"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberWithDefaultParentKey do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupWithDefaultParentKey do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberWithDefaultParentKey}
  end
end

defmodule MyApp.Projections.GroupWithDefaultParentKeyProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.GroupWithDefaultParentKey

  alias MyApp.Events.{GroupCreatedWithDefaultParentKey, UserAddedWithDefaultParentKey}

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedWithDefaultParentKey)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(UserAddedWithDefaultParentKey,
        key: :user_id,
        set: [user_id: :user_id, role: :role]
      )
    end)
  end

  # parent_key is not given, so the event source id of UserAddedWithDefaultParentKey
  # identifies the group the member belongs to.
end
```
