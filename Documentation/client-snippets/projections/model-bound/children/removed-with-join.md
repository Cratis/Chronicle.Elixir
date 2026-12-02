```elixir
defmodule MyApp.Events.MbChildrenGroupMemberAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-group-member-added"

  schema do
    field :member_id, :string
    field :member_name, :string
  end
end

defmodule MyApp.Events.MbChildrenMemberDeletedElsewhere do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-member-deleted-elsewhere"

  schema do
    field :member_id, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenGroupMember do
  defstruct member_id: nil, member_name: nil
end

defmodule MyApp.ReadModels.MbChildrenGroupWithJoinRemoval do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :group_id, :string
    field :members, {:list, MyApp.ReadModels.MbChildrenGroupMember}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:members, [identified_by: :member_id], fn members ->
      members
      |> from(MyApp.Events.MbChildrenGroupMemberAdded,
        key: :member_id,
        set: [member_id: :member_id, member_name: :member_name]
      )
      |> removed_with_join(MyApp.Events.MbChildrenMemberDeletedElsewhere, key: :member_id)
    end)
  end
end
```
