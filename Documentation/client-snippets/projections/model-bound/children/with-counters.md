```elixir
defmodule MyApp.Events.MbChildrenItemAddedToCart do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-item-added-to-cart"

  schema do
    field :cart_item_id, :string
    field :product_name, :string
    field :quantity, :string
  end
end

defmodule MyApp.Events.MbChildrenQuantityIncreased do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-quantity-increased"

  schema do
    field :cart_item_id, :string
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenCartItem do
  defstruct cart_item_id: nil, product_name: nil, quantity: 0
end

defmodule MyApp.ReadModels.MbChildrenCart do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :cart_id, :string
    field :items, {:list, MyApp.ReadModels.MbChildrenCartItem}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:items, [identified_by: :cart_item_id], fn items ->
      items
      |> from(MyApp.Events.MbChildrenItemAddedToCart,
        key: :cart_item_id,
        set: [
          cart_item_id: :cart_item_id,
          product_name: :product_name,
          quantity: :quantity
        ]
      )
      |> from(MyApp.Events.MbChildrenQuantityIncreased,
        key: :cart_item_id,
        add: [quantity: :amount]
      )
    end)
  end
end
```
