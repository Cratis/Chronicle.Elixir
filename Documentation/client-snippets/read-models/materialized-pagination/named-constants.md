```elixir
defmodule MyApp.MaterializedPaginationFirstPage do
  alias Cratis.Chronicle.ReadModels
  alias MyApp.ReadModels.MaterializedPaginationOrder

  def get_orders do
    # Omit page_size to use the default of 50 instances.
    ReadModels.query(MaterializedPaginationOrder, page: 0)
  end
end
```
