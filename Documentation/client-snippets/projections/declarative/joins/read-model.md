```elixir title="Read model"
defmodule MyApp.ReadModels.DecJoinsUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :group_id, :string
    field :group_name, :string
    field :group_description, :string
  end
end
```
