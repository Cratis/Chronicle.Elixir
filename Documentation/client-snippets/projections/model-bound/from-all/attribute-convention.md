```elixir title="Every-event mapping alongside per-event convention mapping"
defmodule MyApp.Events.ProductRenamedFromAllConvention do
  use Cratis.Chronicle.Events.EventType, id: "product-renamed-from-all-convention-v1"

  schema do
    field :name, :string
    field :version, :string
  end
end

defmodule MyApp.Events.ProductPriceChangedFromAllConvention do
  use Cratis.Chronicle.Events.EventType, id: "product-price-changed-from-all-convention-v1"

  schema do
    field :price, :string
    field :version, :string
  end
end

defmodule MyApp.ReadModels.ProductVersionFromAllConvention do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{ProductPriceChangedFromAllConvention, ProductRenamedFromAllConvention}

  schema do
    field :id, :string
    field :name, :string
    field :price, :string
    field :version, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ProductRenamedFromAllConvention, set: [id: :event_source_id, name: :name])
    |> from(ProductPriceChangedFromAllConvention, set: [id: :event_source_id, price: :price])
    |> from_every(set: [version: :version])
  end

  # `version` is carried by every event in this projection, so it is mapped
  # once for all of them instead of being repeated in each `from`.
end
```
