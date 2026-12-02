```elixir
defmodule MyApp.Events.DecRwjDeveloperOnboarded do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-developer-onboarded"

  schema do
    field :name, :string
    field :skills, {:list, :string}
  end
end

defmodule MyApp.Events.DecRwjDeveloperAssignedToProject do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-developer-assigned-to-project"

  schema do
    field :developer_id, :string
    field :project_id, :string
    field :role, :string
    field :allocation, :integer
  end
end

defmodule MyApp.Events.DecRwjDeveloperUnassignedFromProject do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-developer-unassigned-from-project"

  schema do
    field :developer_id, :string
    field :project_id, :string
  end
end

defmodule MyApp.Events.DecRwjProjectInitiated do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-project-initiated"

  schema do
    field :project_name, :string
    field :priority, :string
    field :deadline, :string
  end
end

defmodule MyApp.Events.DecRwjProjectCancelled do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-project-cancelled"

  schema do
  end
end

defmodule MyApp.Events.DecRwjProjectCompleted do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-project-completed"

  schema do
  end
end

defmodule MyApp.ReadModels.DecRwjProjectAssignment do
  defstruct project_id: nil,
            project_name: nil,
            priority: nil,
            deadline: nil,
            assigned_at: nil,
            role: nil,
            allocation: 0
end

defmodule MyApp.ReadModels.DecRwjDeveloperProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :developer_id, :string
    field :name, :string
    field :onboarded_at, :string
    field :current_projects, {:list, MyApp.ReadModels.DecRwjProjectAssignment}
  end
end

defmodule MyApp.Projections.DecRwjDeveloperProjectsProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecRwjDeveloperProfile

  alias MyApp.Events.{
    DecRwjDeveloperAssignedToProject,
    DecRwjDeveloperOnboarded,
    DecRwjDeveloperUnassignedFromProject,
    DecRwjProjectCancelled,
    DecRwjProjectCompleted,
    DecRwjProjectInitiated
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecRwjDeveloperOnboarded,
      set: [developer_id: :event_source_id, onboarded_at: :occurred]
    )
    |> children(:current_projects, [identified_by: :project_id], fn current_projects ->
      current_projects
      |> from(DecRwjDeveloperAssignedToProject,
        parent_key: :developer_id,
        key: :project_id,
        set: [
          project_id: :project_id,
          role: :role,
          allocation: :allocation,
          assigned_at: :occurred
        ]
      )
      |> join(DecRwjProjectInitiated,
        set: [project_name: :project_name, priority: :priority, deadline: :deadline]
      )
      |> removed_with(DecRwjDeveloperUnassignedFromProject,
        parent_key: :developer_id,
        key: :project_id
      )
      |> removed_with_join(DecRwjProjectCancelled)
      |> removed_with_join(DecRwjProjectCompleted)
    end)
  end
end
```
