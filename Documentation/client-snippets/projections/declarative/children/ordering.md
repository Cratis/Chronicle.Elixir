```elixir title="Ordering new children"
defmodule MyApp.Events.DecOrderingCommentPosted do
  use Cratis.Chronicle.Events.EventType, id: "dec-ordering-comment-posted"

  schema do
    field :comment_id, :string
    field :text, :string
  end
end

defmodule MyApp.Events.DecOrderingTaskAdded do
  use Cratis.Chronicle.Events.EventType, id: "dec-ordering-task-added"

  schema do
    field :task_id, :string
    field :title, :string
    field :priority, :integer
  end
end

defmodule MyApp.ReadModels.DecOrderingComment do
  defstruct comment_id: "", text: ""
end

defmodule MyApp.ReadModels.DecOrderingTask do
  defstruct task_id: "", title: "", priority: 0
end

defmodule MyApp.ReadModels.DecOrderingBoard do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :comments, {:list, MyApp.ReadModels.DecOrderingComment}
    field :tasks, {:list, MyApp.ReadModels.DecOrderingTask}
  end
end

defmodule MyApp.Projections.DecOrderingBoardProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecOrderingBoard

  alias MyApp.Events.{DecOrderingCommentPosted, DecOrderingTaskAdded}

  # Newest comment first.
  @impl true
  def define(projection) do
    projection
    |> children(:comments, [identified_by: :comment_id, prepend: true], fn comments ->
      comments
      |> from(DecOrderingCommentPosted, key: :comment_id)
    end)
    |> children(:tasks, [identified_by: :task_id, order_by: [desc: :priority]], fn tasks ->
      tasks
      |> from(DecOrderingTaskAdded, key: :task_id)
    end)
  end

  # Highest priority first.
end
```
