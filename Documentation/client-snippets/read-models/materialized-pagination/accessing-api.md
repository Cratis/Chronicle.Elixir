```elixir
defmodule MyApp.ReadModels.MaterializedPaginationOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :customer_name, :string
    field :total, :float
  end
end

defmodule MyApp.MaterializedPaginationAccessingApi do
  alias MyApp.ReadModels.MaterializedPaginationOrder

  def get_orders do
    # Query the materialized read-model container directly, rather than replaying events
    Cratis.Chronicle.ReadModels.query(MaterializedPaginationOrder)
  end
end
```
