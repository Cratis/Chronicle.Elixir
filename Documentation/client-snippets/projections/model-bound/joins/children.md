```elixir
defmodule MyApp.Events.MbJoinsChildrenMemberAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-children-member-added"

  schema do
    field :member_id, :string
  end
end

defmodule MyApp.Events.MbJoinsChildrenMemberProfileUpdated do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-children-member-profile-updated"

  schema do
    field :member_id, :string
    field :display_name, :string
  end
end

defmodule MyApp.ReadModels.MbJoinsChildrenMember do
  defstruct member_id: nil, display_name: nil
end

defmodule MyApp.ReadModels.MbJoinsChildrenTeam do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :team_id, :string
    field :members, {:list, MyApp.ReadModels.MbJoinsChildrenMember}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:members, [identified_by: :member_id], fn members ->
      members
      |> from(MyApp.Events.MbJoinsChildrenMemberAdded,
        key: :member_id,
        set: [member_id: :member_id]
      )
      |> join(MyApp.Events.MbJoinsChildrenMemberProfileUpdated,
        key: :member_id,
        set: [display_name: :display_name]
      )
    end)
  end
end
```
