```elixir title="Model-bound children ordering"
defmodule MyApp.Events.MbOrderingCommentPosted do
  use Cratis.Chronicle.Events.EventType, id: "mb-ordering-comment-posted"

  schema do
    field :comment_id, :string
    field :text, :string
  end
end

defmodule MyApp.Events.MbOrderingTaskAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-ordering-task-added"

  schema do
    field :task_id, :string
    field :title, :string
    field :priority, :integer
  end
end

defmodule MyApp.ReadModels.MbOrderingComment do
  defstruct comment_id: "", text: ""
end

defmodule MyApp.ReadModels.MbOrderingTask do
  defstruct task_id: "", title: "", priority: 0
end

defmodule MyApp.ReadModels.MbOrderingBoard do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{MbOrderingCommentPosted, MbOrderingTaskAdded}

  schema do
    field :comments, {:list, MyApp.ReadModels.MbOrderingComment}
    field :tasks, {:list, MyApp.ReadModels.MbOrderingTask}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:comments,
      from: MbOrderingCommentPosted,
      identified_by: :comment_id,
      key: :comment_id,
      prepend: true
    )
    |> children(:tasks,
      from: MbOrderingTaskAdded,
      identified_by: :task_id,
      key: :task_id,
      order_by: [desc: :priority]
    )
  end
end
```
