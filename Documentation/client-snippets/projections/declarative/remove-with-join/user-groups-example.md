```elixir
defmodule MyApp.Events.DecRwjUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-user-registered"

  schema do
    field :username, :string
    field :email, :string
  end
end

defmodule MyApp.Events.DecRwjUserJoinedGroup do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-user-joined-group"

  schema do
    field :user_id, :string
    field :group_id, :string
    field :role, :string
  end
end

defmodule MyApp.Events.DecRwjUserLeftGroup do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-user-left-group"

  schema do
    field :user_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Events.DecRwjGroupCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-group-created"

  schema do
    field :group_name, :string
    field :group_type, :string
  end
end

defmodule MyApp.Events.DecRwjGroupDisbanded do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-group-disbanded"

  schema do
  end
end

defmodule MyApp.ReadModels.DecRwjUserGroupMembership do
  defstruct group_id: nil, group_name: nil, group_type: nil, joined_at: nil, role: nil
end

defmodule MyApp.ReadModels.DecRwjUserProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :user_id, :string
    field :username, :string
    field :email, :string
    field :registered_at, :string
    field :memberships, {:list, MyApp.ReadModels.DecRwjUserGroupMembership}
  end
end

defmodule MyApp.Projections.DecRwjGroupMembershipProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecRwjUserProfile

  alias MyApp.Events.{
    DecRwjGroupCreated,
    DecRwjGroupDisbanded,
    DecRwjUserJoinedGroup,
    DecRwjUserLeftGroup,
    DecRwjUserRegistered
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecRwjUserRegistered, set: [user_id: :event_source_id, registered_at: :occurred])
    |> children(:memberships, [identified_by: :group_id], fn memberships ->
      memberships
      |> from(DecRwjUserJoinedGroup,
        parent_key: :user_id,
        key: :group_id,
        set: [group_id: :group_id, role: :role, joined_at: :occurred]
      )
      |> join(DecRwjGroupCreated, set: [group_name: :group_name, group_type: :group_type])
      |> removed_with(DecRwjUserLeftGroup, parent_key: :user_id, key: :group_id)
      |> removed_with_join(DecRwjGroupDisbanded)
    end)
  end
end
```
