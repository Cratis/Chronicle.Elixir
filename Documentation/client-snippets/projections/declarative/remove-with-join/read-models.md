```elixir title="Read models"
defmodule MyApp.ReadModels.DecRwjGroupMembership do
  defstruct group_id: nil
end

defmodule MyApp.ReadModels.DecRwjUserWithGroups do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :user_id, :string
    field :groups, {:list, MyApp.ReadModels.DecRwjGroupMembership}
  end
end

defmodule MyApp.ReadModels.DecRwjUserWithGroupsExplicitKey do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :user_id, :string
    field :groups, {:list, MyApp.ReadModels.DecRwjGroupMembership}
  end
end
```
