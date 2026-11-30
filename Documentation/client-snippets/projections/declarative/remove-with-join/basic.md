```elixir
defmodule MyApp.Projections.DecRwjUserWithGroupsProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecRwjUserWithGroups

  alias MyApp.Events.{DecRwjUserAddedToGroup, DecRwjGroupDeleted}

  @impl true
  def define(projection) do
    projection
    |> children(:groups, [identified_by: :group_id], fn groups ->
      groups
      |> from(DecRwjUserAddedToGroup, set: [group_id: :group_id])
      |> removed_with_join(DecRwjGroupDeleted)
    end)
  end
end
```
