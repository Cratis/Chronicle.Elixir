```elixir
defmodule MyApp.Events.ConstantKeyProductPurchased do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-product-purchased-v1"

  schema do
    field :product_id, :string
    field :amount, :string
  end
end

defmodule MyApp.Events.ConstantKeyProductReturned do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-product-returned-v1"

  schema do
    field :product_id, :string
    field :amount, :string
  end
end

defmodule MyApp.Events.ConstantKeyPageViewed do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-page-viewed-v1"

  schema do
    field :page_url, :string
  end
end

defmodule MyApp.ReadModels.StoreMetrics do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    ConstantKeyProductPurchased,
    ConstantKeyProductReturned,
    ConstantKeyPageViewed
  }

  schema do
    field :total_purchases, :integer
    field :total_returns, :integer
    field :net_transactions, :integer
    field :total_page_views, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConstantKeyProductPurchased,
      key: "$value(store)",
      count: :total_purchases,
      add: [net_transactions: 1]
    )
    |> from(ConstantKeyProductReturned,
      key: "$value(store)",
      count: :total_returns,
      subtract: [net_transactions: 1]
    )
    |> from(ConstantKeyPageViewed,
      key: "$value(store)",
      count: :total_page_views
    )
  end
end
```
