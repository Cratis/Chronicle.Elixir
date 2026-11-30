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

  children :members, identified_by: :member_id do
    from MyApp.Events.MbChildrenGroupMemberAdded,
      key: :member_id,
      set: [member_id: :member_id, member_name: :member_name]

    # removed_with_join matches by a property on an event from a different stream, rather than
    # by the child's own key — the event never has to come from the group's own event source.
    removed_with_join MyApp.Events.MbChildrenMemberDeletedElsewhere, key: :member_id
  end
end
```
