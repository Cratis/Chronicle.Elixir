```elixir title="Include child events in from_every"
defmodule MyApp.Events.OrderCreatedDeclarativeEveryWithChildren do
  use Cratis.Chronicle.Events.EventType, id: "order-created-declarative-every-with-children-v1"

  schema do
    field :order_number, :string
  end
end

defmodule MyApp.Events.OrderLineAddedDeclarativeEveryWithChildren do
  use Cratis.Chronicle.Events.EventType, id: "order-line-added-declarative-every-with-children-v1"

  schema do
    field :line_id, :string
    field :product_name, :string
  end
end

defmodule MyApp.ReadModels.OrderLineDeclarativeEveryWithChildren do
  defstruct line_id: nil, product_name: nil
end

defmodule MyApp.ReadModels.OrderDeclarativeEveryWithChildren do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_number, :string
    field :last_updated, :string
    field :lines, {:list, MyApp.ReadModels.OrderLineDeclarativeEveryWithChildren}
  end
end

defmodule MyApp.Projections.OrderDeclarativeEveryWithChildrenProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.OrderDeclarativeEveryWithChildren

  alias MyApp.Events.{
    OrderCreatedDeclarativeEveryWithChildren,
    OrderLineAddedDeclarativeEveryWithChildren
  }

  @impl true
  def define(projection) do
    projection
    |> from(OrderCreatedDeclarativeEveryWithChildren)
    |> children(:lines, [identified_by: :line_id], fn lines ->
      lines
      |> from(OrderLineAddedDeclarativeEveryWithChildren,
        key: :line_id,
        set: [line_id: :line_id, product_name: :product_name]
      )
    end)
    |> from_every(set: [last_updated: :occurred], include_children: true)
  end

  # include_children: true touches the containing parent's own from_every mappings whenever a
  # child-only event occurs too, not just the order's own events.
end
```
