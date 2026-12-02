```elixir
defmodule MyApp.Events.DecFromEventSequencePackageCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-package-created"

  schema do
    field :package_id, :string
  end
end

defmodule MyApp.Events.DecFromEventSequencePackageShipped do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-package-shipped"

  schema do
    field :package_id, :string
    field :shipped_at, :string
  end
end

defmodule MyApp.Events.DecFromEventSequencePackageDelivered do
  use Cratis.Chronicle.Events.EventType, id: "dec-from-event-sequence-package-delivered"

  schema do
    field :package_id, :string
    field :delivered_at, :string
  end
end

defmodule MyApp.ReadModels.DecFromEventSequenceShipping do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :package_id, :string
    field :shipped_at, :string
    field :delivered_at, :string
  end
end

defmodule MyApp.Projections.DecFromEventSequenceMultiOrderProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecFromEventSequenceOrder,
    event_sequence: "order-management"

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.DecFromEventSequenceOrderCreated, set: [status: "$value(Created)"])
  end
end

defmodule MyApp.Projections.DecFromEventSequenceShippingProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecFromEventSequenceShipping,
    event_sequence: "shipping-management"

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.DecFromEventSequencePackageCreated)
    |> from(MyApp.Events.DecFromEventSequencePackageShipped)
    |> from(MyApp.Events.DecFromEventSequencePackageDelivered)
  end
end
```
