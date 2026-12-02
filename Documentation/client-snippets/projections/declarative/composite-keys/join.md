```elixir title="Join with a composite key"
defmodule MyApp.Events.CompositeProductUpdated do
  use Cratis.Chronicle.Events.EventType, id: "composite-product-updated"

  schema do
    field :product_id, :string
    field :variant, :string
    field :product_name, :string
  end
end

defmodule MyApp.ReadModels.CompositeProductKey do
  defstruct [:product_id, :variant]
end

defmodule MyApp.ReadModels.CompositeOrderLine do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :product_key, :string
    field :product_name, :string
  end
end

defmodule MyApp.Projections.CompositeOrderLineProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.CompositeOrderLine

  alias MyApp.Events.CompositeProductUpdated

  @impl true
  def define(projection) do
    projection
    |> join(CompositeProductUpdated,
      on: :product_key,
      key: {:composite, [product_id: :product_id, variant: :variant]},
      set: [product_name: :product_name]
    )
  end
end
```
