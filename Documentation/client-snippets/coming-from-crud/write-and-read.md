```elixir
defmodule MyApp.Events.ComingFromCrudWriteAndReadAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "crud-comparison-write-and-read-address-changed"

  schema do
    field :address, :string
  end
end

defmodule MyApp.ReadModels.ComingFromCrudWriteAndReadCustomerCard do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ComingFromCrudWriteAndReadAddressChanged

  schema do
    field :id, :string
    field :address, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ComingFromCrudWriteAndReadAddressChanged,
      set: [id: :event_source_id, address: :address]
    )
  end
end

defmodule MyApp.ComingFromCrudCustomerAddressUpdater do
  alias MyApp.Events.ComingFromCrudWriteAndReadAddressChanged
  alias MyApp.ReadModels.ComingFromCrudWriteAndReadCustomerCard

  def change_address(customer_id, new_address) do
    :ok =
      Cratis.Chronicle.append(customer_id, %ComingFromCrudWriteAndReadAddressChanged{
        address: new_address
      })

    Cratis.Chronicle.read_model(ComingFromCrudWriteAndReadCustomerCard, customer_id)
  end
end
```
