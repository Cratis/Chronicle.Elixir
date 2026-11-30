```elixir
defmodule MyApp.Events.MbJoinsSourcesLineItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-sources-line-item-added"

  schema do
    field :product_id, :string
  end
end

defmodule MyApp.Events.MbJoinsSourcesProductCatalogUpdated do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-sources-product-catalog-updated"

  schema do
    field :name, :string
    field :description, :string
  end
end

defmodule MyApp.Events.MbJoinsSourcesPricingUpdated do
  use Cratis.Chronicle.Events.EventType, id: "mb-joins-sources-pricing-updated"

  schema do
    field :current_price, :string
  end
end

defmodule MyApp.ReadModels.MbJoinsSourcesOrderLine do
  defstruct product_id: nil, product_name: nil, description: nil, unit_price: 0
end

defmodule MyApp.ReadModels.MbJoinsSourcesOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :lines, {:list, MyApp.ReadModels.MbJoinsSourcesOrderLine}
  end

  # The lines are keyed by product id, so both joins below resolve implicitly through the
  # child's own key.
  @impl true
  def define(projection) do
    projection
    |> children(:lines, [identified_by: :product_id], fn lines ->
      lines
      |> from(MyApp.Events.MbJoinsSourcesLineItemAdded,
        key: :product_id,
        set: [product_id: :product_id]
      )
      |> join(MyApp.Events.MbJoinsSourcesProductCatalogUpdated,
        set: [product_name: :name, description: :description]
      )
      |> join(MyApp.Events.MbJoinsSourcesPricingUpdated, set: [unit_price: :current_price])
    end)
  end
end
```
