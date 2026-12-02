```elixir
defmodule MyApp.ReadModels.ReducersGettingStartedOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :total_amount, :integer
    field :item_count, :integer
    field :last_updated, :string
  end
end
```
