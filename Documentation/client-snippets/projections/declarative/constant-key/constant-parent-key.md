```elixir
defmodule MyApp.Events.DecConstantKeyUserJoined do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-user-joined"

  schema do
    field :user_id, :string
    field :user_name, :string
  end
end

defmodule MyApp.ReadModels.DecConstantKeyTeamMember do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :user_id, :string
    field :name, :string
  end
end

defmodule MyApp.ReadModels.DecConstantKeyTeam do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :members, {:list, MyApp.ReadModels.DecConstantKeyTeamMember}
  end
end

defmodule MyApp.Projections.DecConstantKeyTeamActivityProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecConstantKeyTeam

  @impl true
  def define(projection) do
    projection
    |> children(:members, [identified_by: :user_id], fn members ->
      members
      |> from(MyApp.Events.DecConstantKeyUserJoined,
        parent_key: "$value(main-team)",
        set: [user_id: :user_id, name: :user_name]
      )
    end)
  end
end
```
