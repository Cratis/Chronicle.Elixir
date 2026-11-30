```elixir
defmodule MyApp.Events.JoinsOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "joins-order-placed-v1"

  schema do
    field :customer_id, :string
    field :amount, :string
  end
end

defmodule MyApp.Events.JoinsCustomerCreated do
  use Cratis.Chronicle.Events.EventType, id: "joins-customer-created-v1"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.JoinsOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{JoinsOrderPlaced, JoinsCustomerCreated}

  schema do
    field :order_id, :string
    field :amount, :string
    field :customer_id, :string
    field :customer_name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(JoinsOrderPlaced,
      set: [order_id: :event_source_id, amount: :amount, customer_id: :customer_id]
    )
    |> join(JoinsCustomerCreated,
      on: "customer_id",
      set: [customer_name: :name]
    )
  end
end
```
