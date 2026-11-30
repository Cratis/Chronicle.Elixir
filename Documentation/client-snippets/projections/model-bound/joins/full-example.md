```elixir
# Events
defmodule MyApp.Events.MbJoinsFullOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-order-placed"

  schema do
    field :customer_id, :string
    field :placed_at, :string
  end
end

defmodule MyApp.Events.MbJoinsFullCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-customer-registered"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.MbJoinsFullCustomerProfileUpdated do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-customer-profile-updated"

  schema do
    field :phone_number, :string
  end
end

defmodule MyApp.Events.MbJoinsFullLineItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-line-item-added"

  schema do
    field :product_id, :string
    field :quantity, :string
  end
end

defmodule MyApp.Events.MbJoinsFullProductCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-product-created"

  schema do
    field :name, :string
    field :price, :string
  end
end

defmodule MyApp.Events.MbJoinsFullProductPriceChanged do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-full-product-price-changed"

  schema do
    field :new_price, :string
  end
end

# Read models
defmodule MyApp.ReadModels.MbJoinsFullLineItemDetails do
  defstruct product_id: nil, quantity: 0, product_name: nil, price: 0
end

defmodule MyApp.ReadModels.MbJoinsFullOrderDetails do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    MbJoinsFullCustomerProfileUpdated,
    MbJoinsFullCustomerRegistered,
    MbJoinsFullLineItemAdded,
    MbJoinsFullOrderPlaced,
    MbJoinsFullProductCreated,
    MbJoinsFullProductPriceChanged
  }

  schema do
    field :order_id, :string
    field :placed_at, :string
    field :customer_id, :string
    field :customer_name, :string
    field :customer_email, :string
    field :customer_phone, :string
    field :items, {:list, MyApp.ReadModels.MbJoinsFullLineItemDetails}
  end

  @impl true
  def define(projection) do
    projection
    |> from(MbJoinsFullOrderPlaced,
      set: [order_id: :event_source_id, placed_at: :placed_at, customer_id: :customer_id]
    )
    |> join(MbJoinsFullCustomerRegistered,
      on: "customer_id",
      set: [customer_name: :name, customer_email: :email]
    )
    |> join(MbJoinsFullCustomerProfileUpdated,
      on: "customer_id",
      set: [customer_phone: :phone_number]
    )
    |> children(:items, [identified_by: :product_id], fn items ->
      items
      |> from(MbJoinsFullLineItemAdded,
        key: :product_id,
        set: [product_id: :product_id, quantity: :quantity]
      )
      |> join(MbJoinsFullProductCreated, set: [product_name: :name, price: :price])
      |> join(MbJoinsFullProductPriceChanged, set: [price: :new_price])
    end)
  end

  # Join customer information

  # Keyed by product id, so the joins below resolve implicitly through the child's own key.
end
```
