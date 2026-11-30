```elixir
defmodule MyApp.ReadModels.CrudComparisonCustomerCard do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{CrudComparisonCustomerRegistered, CrudComparisonAddressChanged}

  schema do
    field :id, :string
    field :name, :string
    field :address, :string
    field :times_relocated, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(CrudComparisonCustomerRegistered,
      set: [id: :event_source_id, name: :name, address: :address]
    )
    |> from(CrudComparisonAddressChanged,
      set: [address: :address],
      count: :times_relocated
    )
  end
end
```
