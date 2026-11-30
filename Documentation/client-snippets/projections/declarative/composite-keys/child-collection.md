```elixir title="Composite key in a child collection"
defmodule MyApp.Events.CompositeOrderCreatedForItems do
  use Cratis.Chronicle.Events.EventType, id: "composite-order-created-for-items"

  schema do
    field :customer_id, :string
    field :order_number, :string
  end
end

defmodule MyApp.Events.CompositeItemAddedToOrder do
  use Cratis.Chronicle.Events.EventType, id: "composite-item-added-to-order"

  schema do
    field :customer_id, :string
    field :order_number, :string
    field :product_id, :string
    field :variant, :string
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.CompositeItemKey do
  defstruct [:product_id, :variant]
end

defmodule MyApp.ReadModels.CompositeOrderItem do
  defstruct [:id, :product_id, :variant, quantity: 0]
end

defmodule MyApp.ReadModels.CompositeOrderWithItems do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :order_items, {:list, MyApp.ReadModels.CompositeOrderItem}
  end
end

defmodule MyApp.Projections.CompositeOrderItemsProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.CompositeOrderWithItems

  alias MyApp.Events.{CompositeItemAddedToOrder, CompositeOrderCreatedForItems}

  @impl true
  def define(projection) do
    projection
    |> from(CompositeOrderCreatedForItems,
      key: {:composite, [customer_id: :customer_id, order_number: :order_number]}
    )
    |> children(:order_items, [identified_by: :id], fn order_items ->
      order_items
      |> from(CompositeItemAddedToOrder,
        parent_key: {:composite, [customer_id: :customer_id, order_number: :order_number]},
        key: {:composite, [product_id: :product_id, variant: :variant]},
        set: [product_id: :product_id, variant: :variant, quantity: :quantity]
      )
    end)
  end
end
```
