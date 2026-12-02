```elixir
defmodule MyApp.Events.ArchitectureDeclarativeItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "architecture-declarative-item-added"

  schema do
    field :category, :string
  end
end

defmodule MyApp.ReadModels.ArchitectureDeclarativeSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :category, :string
    field :count, :integer
  end
end

defmodule MyApp.Projections.ArchitectureDeclarativeSummaryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.ArchitectureDeclarativeSummary

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.ArchitectureDeclarativeItemAdded,
      key: :category,
      count: :count
    )
  end
end
```
