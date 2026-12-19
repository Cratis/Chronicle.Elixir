```elixir title="Read model with nested object"
defmodule MyApp.ReadModels.NestedCommandItem do
  use Cratis.Chronicle.Schema

  schema do
    field :name, :string
    field :schema, :string
  end
end

defmodule MyApp.ReadModels.SliceWithNestedCommand do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.ReadModels.NestedCommandItem

  schema do
    field :name, :string
    field :command, NestedCommandItem
  end
end
```
