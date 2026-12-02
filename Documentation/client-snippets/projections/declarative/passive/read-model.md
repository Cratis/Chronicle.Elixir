```elixir title="Read model"
defmodule MyApp.ReadModels.DecPassiveUserSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :login_count, :integer
    field :last_login_at, :string
  end
end
```
