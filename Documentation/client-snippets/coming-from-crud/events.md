```elixir
defmodule MyApp.Events.CrudComparisonCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "crud-comparison-customer-registered"

  schema do
    field :name, :string
    field :address, :string
  end
end

defmodule MyApp.Events.CrudComparisonAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "crud-comparison-address-changed"

  schema do
    field :address, :string
  end
end
```
