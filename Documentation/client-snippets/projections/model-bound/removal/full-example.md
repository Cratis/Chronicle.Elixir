```elixir
# Events
defmodule MyApp.Events.MbRemovalFullShoppingCartCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-full-shopping-cart-created"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.Events.MbRemovalFullItemAddedToCart do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-full-item-added-to-cart"

  schema do
    field :item_id, :string
    field :product_name, :string
    field :price, :string
  end
end

defmodule MyApp.Events.MbRemovalFullItemRemovedFromCart do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-full-item-removed-from-cart"

  schema do
    field :cart_id, :string
    field :item_id, :string
  end
end

defmodule MyApp.Events.MbRemovalFullCartCheckedOut do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-full-cart-checked-out"

  schema do
  end
end

defmodule MyApp.Events.MbRemovalFullCartAbandoned do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-full-cart-abandoned"

  schema do
  end
end

# Read models
defmodule MyApp.ReadModels.MbRemovalFullCartItem do
  defstruct id: nil, product: nil, price: 0
end

defmodule MyApp.ReadModels.MbRemovalFullShoppingCart do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    MbRemovalFullCartAbandoned,
    MbRemovalFullCartCheckedOut,
    MbRemovalFullItemAddedToCart,
    MbRemovalFullItemRemovedFromCart,
    MbRemovalFullShoppingCartCreated
  }

  schema do
    field :id, :string
    field :customer, :string
    field :items, {:list, MyApp.ReadModels.MbRemovalFullCartItem}
  end

  @impl true
  def define(projection) do
    projection
    |> from(MbRemovalFullShoppingCartCreated,
      set: [id: :event_source_id, customer: :customer_name]
    )
    |> removed_with(MbRemovalFullCartCheckedOut, [])
    |> removed_with(MbRemovalFullCartAbandoned, [])
    |> children(:items, [identified_by: :id], fn items ->
      items
      |> from(MbRemovalFullItemAddedToCart,
        key: :item_id,
        set: [id: :item_id, product: :product_name, price: :price]
      )
      |> removed_with(MbRemovalFullItemRemovedFromCart, key: :item_id, parent_key: :cart_id)
    end)
  end

  # Either event removes the whole cart.
end
```
