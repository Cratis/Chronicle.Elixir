```elixir title="Parent key from event content"
defmodule MyApp.Events.GroupCreatedWithEventParentKey do
  use Cratis.Chronicle.Events.EventType, id: "group-created-with-event-parent-key"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.UserAddedWithEventParentKey do
  use Cratis.Chronicle.Events.EventType, id: "user-added-with-event-parent-key"

  schema do
    field :group_id, :string
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberWithEventParentKey do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupWithEventParentKey do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberWithEventParentKey}
  end
end

defmodule MyApp.Projections.GroupWithEventParentKeyProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.GroupWithEventParentKey

  alias MyApp.Events.{GroupCreatedWithEventParentKey, UserAddedWithEventParentKey}

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedWithEventParentKey)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(UserAddedWithEventParentKey,
        parent_key: :group_id,
        key: :user_id,
        set: [user_id: :user_id, role: :role]
      )
    end)
  end
end
```
