```elixir
defmodule MyApp.Events.MbChildrenOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-order-created"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.Events.MbChildrenLineItemAddedFullExample do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-added-full-example"

  schema do
    field :order_line_id, :string
    field :product_name, :string
    field :quantity, :string
  end
end

defmodule MyApp.Events.MbChildrenQuantityAdjusted do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-quantity-adjusted"

  schema do
    field :order_line_id, :string
    field :quantity, :string
  end
end

defmodule MyApp.Events.MbChildrenLineItemRemovedFullExample do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-removed-full-example"

  schema do
    field :order_line_id, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenOrderLine do
  defstruct order_line_id: nil, product_name: nil, quantity: 0
end

defmodule MyApp.ReadModels.MbChildrenFullOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :customer_name, :string
    field :lines, {:list, MyApp.ReadModels.MbChildrenOrderLine}
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbChildrenOrderCreated,
      set: [order_id: :event_source_id, customer_name: :customer_name]
    )
    |> children(:lines, [identified_by: :order_line_id], fn lines ->
      lines
      |> from(MyApp.Events.MbChildrenLineItemAddedFullExample,
        key: :order_line_id,
        set: [order_line_id: :order_line_id, product_name: :product_name, quantity: :quantity]
      )
      |> from(MyApp.Events.MbChildrenQuantityAdjusted,
        key: :order_line_id,
        set: [quantity: :quantity]
      )
      |> removed_with(MyApp.Events.MbChildrenLineItemRemovedFullExample, key: :order_line_id)
    end)
  end
end
```
