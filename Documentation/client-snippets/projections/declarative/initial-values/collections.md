```elixir title="Initialize collections"
defmodule MyApp.Events.InitialValuesCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "initial-values-customer-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.InitialValuesCustomerRecord do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :addresses, {:list, :string}
    field :tags, {:list, :string}
  end
end

defmodule MyApp.Projections.InitialValuesCustomerRecordProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.InitialValuesCustomerRecord

  alias MyApp.Events.InitialValuesCustomerRegistered

  @impl true
  def define(projection) do
    projection
    |> from(InitialValuesCustomerRegistered)
  end
end
```
