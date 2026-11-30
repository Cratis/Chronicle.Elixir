```elixir title="Explicit parent key from context"
defmodule MyApp.Events.GroupCreatedWithContextParentKey do
  use Cratis.Chronicle.Events.EventType, id: "group-created-with-context-parent-key"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.UserAddedWithContextParentKey do
  use Cratis.Chronicle.Events.EventType, id: "user-added-with-context-parent-key"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberWithContextParentKey do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupWithContextParentKey do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberWithContextParentKey}
  end
end

defmodule MyApp.Projections.GroupWithContextParentKeyProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.GroupWithContextParentKey

  alias MyApp.Events.{GroupCreatedWithContextParentKey, UserAddedWithContextParentKey}

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedWithContextParentKey)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(UserAddedWithContextParentKey,
        parent_key: :event_source_id,
        key: :user_id,
        set: [user_id: :user_id, role: :role]
      )
    end)
  end
end
```
