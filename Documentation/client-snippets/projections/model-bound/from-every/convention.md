```elixir
defmodule MyApp.Events.ProductRenamedForEveryConvention do
  use Cratis.Chronicle.Events.EventType, id: "product-renamed-for-every-convention"

  schema do
    field :name, :string
    field :version, :integer
  end
end

defmodule MyApp.Events.ProductPriceChangedForEveryConvention do
  use Cratis.Chronicle.Events.EventType, id: "product-price-changed-for-every-convention"

  schema do
    field :price, :float
    field :version, :integer
  end
end

defmodule MyApp.ReadModels.ProductVersionFromEveryConvention do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
    field :price, :float
    field :version, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.ProductRenamedForEveryConvention, set: [id: :event_source_id])
    |> from(MyApp.Events.ProductPriceChangedForEveryConvention)
    |> from_every(set: [version: :version])
  end
end
```
