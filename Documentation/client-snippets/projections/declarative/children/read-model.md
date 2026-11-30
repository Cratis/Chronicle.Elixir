```elixir title="Read model with children"
defmodule MyApp.ReadModels.GroupMember do
  defstruct user_id: nil, role: nil
end

defmodule MyApp.ReadModels.GroupWithMembers do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :description, :string
    field :members, {:list, MyApp.ReadModels.GroupMember}
  end
end
```
