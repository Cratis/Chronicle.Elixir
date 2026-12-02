```elixir
defmodule MyApp.ReadModels.DecFromEventSequenceOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  # status is one of "Created", "Processing", "Shipped", "Delivered", "Canceled"
  schema do
    field :order_number, :string
    field :customer_id, :string
    field :total_amount, :float
    field :status, :string
    field :created_at, :string
    field :shipped_at, :string
  end
end
```
