```elixir
defmodule MyApp.Events.ArchitectureModelBoundItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "architecture-model-bound-item-added"

  schema do
    field :category, :string
  end
end

defmodule MyApp.ReadModels.ArchitectureModelBoundSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :category, :string
    field :count, :integer
  end

  from MyApp.Events.ArchitectureModelBoundItemAdded,
    key: :category,
    count: :count
end
```
