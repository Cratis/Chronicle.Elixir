```elixir title="Matching nested structures and collections"
defmodule MyApp.Events.ConventionCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "convention-customer-registered-v1"

  schema do
    field :first_name, :string
    field :last_name, :string
    field :billing_address, :string
    field :shipping_address, :string
  end
end

defmodule MyApp.Events.ConventionOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "convention-order-created-v1"

  schema do
    field :customer_email, :string
    field :items, :string
    field :tags, :string
  end
end

defmodule MyApp.ReadModels.ConventionCustomer do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ConventionCustomerRegistered

  # Nested maps and lists are plain Elixir terms — matching field names on the
  # event are copied across as-is, structure and all.
  schema do
    field :first_name, :string
    field :last_name, :string
    field :billing_address, :string
    field :shipping_address, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConventionCustomerRegistered)
  end
end

defmodule MyApp.ReadModels.ConventionOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ConventionOrderCreated

  schema do
    field :customer_email, :string
    field :items, :string
    field :tags, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConventionOrderCreated)
  end
end
```
