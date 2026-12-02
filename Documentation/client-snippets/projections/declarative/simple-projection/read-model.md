```elixir
defmodule MyApp.ReadModels.DecSimpleUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :created_at, :string
  end
end
```
