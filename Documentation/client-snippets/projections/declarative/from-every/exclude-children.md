```elixir title="Exclude child projection events"
defmodule MyApp.Events.OrderCreatedDeclarativeEveryExclude do
  use Cratis.Chronicle.Events.EventType, id: "order-created-declarative-every-exclude-v1"

  schema do
    field :order_number, :string
  end
end

defmodule MyApp.ReadModels.OrderAuditDeclarativeEveryExclude do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_number, :string
    field :last_updated, :string
  end
end

defmodule MyApp.Projections.OrderAuditDeclarativeEveryExcludeProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.OrderAuditDeclarativeEveryExclude

  alias MyApp.Events.OrderCreatedDeclarativeEveryExclude

  @impl true
  def define(projection) do
    projection
    |> from(OrderCreatedDeclarativeEveryExclude)
    |> from_every(set: [last_updated: :occurred], include_children: false)
  end
end
```
