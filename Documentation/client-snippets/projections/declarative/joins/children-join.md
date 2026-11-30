```elixir
defmodule MyApp.Events.DecJoinsChildMemberAssignedToProject do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-child-member-assigned-to-project"

  schema do
    field :project_id, :string
    field :member_id, :string
  end
end

defmodule MyApp.Events.DecJoinsChildMemberRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-child-member-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.DecJoinsChildProjectMember do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :member_id, :string
    field :name, :string
  end
end

defmodule MyApp.ReadModels.DecJoinsChildProjectBoard do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :members, {:list, MyApp.ReadModels.DecJoinsChildProjectMember}
  end
end

defmodule MyApp.Projections.DecJoinsChildProjectBoardProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecJoinsChildProjectBoard

  @impl true
  def define(projection) do
    projection
    |> children(:members, [identified_by: :member_id], fn members ->
      members
      |> from(MyApp.Events.DecJoinsChildMemberAssignedToProject,
        parent_key: :project_id,
        key: :member_id,
        set: [member_id: :member_id]
      )
      |> join(MyApp.Events.DecJoinsChildMemberRegistered,
        on: :member_id,
        set: [name: :name]
      )
    end)
  end
end
```
