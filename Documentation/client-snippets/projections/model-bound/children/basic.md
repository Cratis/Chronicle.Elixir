```elixir
defmodule MyApp.Events.MbChildrenLineItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-added"

  schema do
    field :line_item_id, :string
    field :product_name, :string
    field :quantity, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenLineItem do
  defstruct line_item_id: nil, product_name: nil, quantity: 0
end

defmodule MyApp.ReadModels.MbChildrenOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :lines, {:list, MyApp.ReadModels.MbChildrenLineItem}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:lines,
      from: MyApp.Events.MbChildrenLineItemAdded,
      identified_by: :line_item_id,
      key: :line_item_id,
      set: [
        line_item_id: :line_item_id,
        product_name: :product_name,
        quantity: :quantity
      ]
    )
  end
end
```
