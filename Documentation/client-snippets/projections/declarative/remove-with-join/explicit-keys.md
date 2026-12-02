```elixir
defmodule MyApp.Projections.DecRwjUserWithGroupsExplicitKeyProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecRwjUserWithGroupsExplicitKey

  alias MyApp.Events.{DecRwjUserAddedToGroup, DecRwjGroupDeletedWithKey}

  @impl true
  def define(projection) do
    projection
    |> children(:groups, [identified_by: :group_id], fn groups ->
      groups
      |> from(DecRwjUserAddedToGroup, set: [group_id: :group_id])
      |> removed_with_join(DecRwjGroupDeletedWithKey, key: :deleted_group_id)
    end)
  end
end
```
