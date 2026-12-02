```elixir
defmodule MyApp.Events.ReactorOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-order-placed-v1"

  schema do
    field :customer_email, :string
    field :total_amount, :string
  end
end
```
