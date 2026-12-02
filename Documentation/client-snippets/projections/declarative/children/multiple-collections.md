```elixir title="Multiple child collections"
defmodule MyApp.Events.GroupCreatedWithMultipleCollections do
  use Cratis.Chronicle.Events.EventType, id: "group-created-with-multiple-collections"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.MemberAddedToGroup do
  use Cratis.Chronicle.Events.EventType, id: "member-added-to-group"

  schema do
    field :user_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.TaskAssignedToGroup do
  use Cratis.Chronicle.Events.EventType, id: "task-assigned-to-group"

  schema do
    field :task_id, :string
    field :title, :string
  end
end

defmodule MyApp.ReadModels.GroupMemberInMultipleCollections do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupTaskInMultipleCollections do
  defstruct task_id: nil, title: nil
end

defmodule MyApp.ReadModels.GroupWithMultipleCollections do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :members, {:list, MyApp.ReadModels.GroupMemberInMultipleCollections}
    field :tasks, {:list, MyApp.ReadModels.GroupTaskInMultipleCollections}
  end
end

defmodule MyApp.Projections.GroupWithMultipleCollectionsProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.GroupWithMultipleCollections

  alias MyApp.Events.{
    GroupCreatedWithMultipleCollections,
    MemberAddedToGroup,
    TaskAssignedToGroup
  }

  @impl true
  def define(projection) do
    projection
    |> from(GroupCreatedWithMultipleCollections)
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(MemberAddedToGroup, key: :user_id, set: [user_id: :user_id, role: :role])
    end)
    |> children(:tasks, [identified_by: :task_id], fn tasks ->
      tasks
      |> from(TaskAssignedToGroup, key: :task_id, set: [task_id: :task_id, title: :title])
    end)
  end
end
```
