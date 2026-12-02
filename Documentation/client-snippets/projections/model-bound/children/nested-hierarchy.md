```elixir
defmodule MyApp.Events.MbChildrenSectionAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-section-added"

  schema do
    field :section_id, :string
    field :section_name, :string
  end
end

defmodule MyApp.Events.MbChildrenTaskAddedToSection do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-task-added-to-section"

  schema do
    field :section_id, :string
    field :task_id, :string
    field :task_name, :string
  end
end

defmodule MyApp.Events.MbChildrenTaskCompleted do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-task-completed"

  schema do
    field :task_id, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenTask do
  defstruct task_id: nil, task_name: nil, completed: false
end

defmodule MyApp.ReadModels.MbChildrenSection do
  defstruct section_id: nil, section_name: nil, tasks: []
end

defmodule MyApp.ReadModels.MbChildrenBoard do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :board_id, :string
    field :sections, {:list, MyApp.ReadModels.MbChildrenSection}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:sections, [identified_by: :section_id], fn sections ->
      sections
      |> from(MyApp.Events.MbChildrenSectionAdded,
        key: :section_id,
        set: [section_id: :section_id, section_name: :section_name]
      )
      |> children(:tasks, [identified_by: :task_id], fn tasks ->
        tasks
        |> from(MyApp.Events.MbChildrenTaskAddedToSection,
          key: :task_id,
          parent_key: :section_id,
          set: [task_id: :task_id, task_name: :task_name]
        )
        |> from(MyApp.Events.MbChildrenTaskCompleted,
          key: :task_id,
          set: [completed: true]
        )
      end)
    end)
  end
end
```
