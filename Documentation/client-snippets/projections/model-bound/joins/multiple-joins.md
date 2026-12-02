```elixir
defmodule MyApp.Events.JoinsMultipleOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "joins-multiple-order-placed-v1"

  schema do
    field :customer_id, :string
  end
end

defmodule MyApp.Events.JoinsMultipleCustomerCreated do
  use Cratis.Chronicle.Events.EventType, id: "joins-multiple-customer-created-v1"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.JoinsCustomerUpdated do
  use Cratis.Chronicle.Events.EventType, id: "joins-customer-updated-v1"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Events.JoinsShippingAddressSet do
  use Cratis.Chronicle.Events.EventType, id: "joins-shipping-address-set-v1"

  schema do
    field :address, :string
  end
end

defmodule MyApp.ReadModels.JoinsEnrichedOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    JoinsMultipleOrderPlaced,
    JoinsMultipleCustomerCreated,
    JoinsCustomerUpdated,
    JoinsShippingAddressSet
  }

  schema do
    field :order_id, :string
    field :customer_id, :string
    field :customer_name, :string
    field :customer_email, :string
    field :shipping_address, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(JoinsMultipleOrderPlaced,
      set: [order_id: :event_source_id, customer_id: :customer_id]
    )
    |> join(JoinsMultipleCustomerCreated,
      on: "customer_id",
      set: [customer_name: :name]
    )
    |> join(JoinsCustomerUpdated,
      on: "customer_id",
      set: [customer_email: :email]
    )
    |> join(JoinsShippingAddressSet,
      on: "order_id",
      set: [shipping_address: :address]
    )
  end

  # Raised on the order's own event source, so it joins on the read model's
  # own key rather than a separate correlating property.
end
```
