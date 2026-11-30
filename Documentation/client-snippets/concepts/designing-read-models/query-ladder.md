```elixir
defmodule MyApp.ReadModels.DesigningReadModelsCustomerListItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
  end
end

defmodule MyApp.DesigningReadModelsCustomerListService do
  alias MyApp.ReadModels.DesigningReadModelsCustomerListItem

  def get_all_strongly_consistent do
    # Strongly consistent — Chronicle replays the read model's events on demand
    Cratis.Chronicle.all(DesigningReadModelsCustomerListItem)
  end

  def get_page_eventually_consistent do
    # Eventually consistent — a page of materialized instances straight from storage
    Cratis.Chronicle.ReadModels.query(DesigningReadModelsCustomerListItem, page: 0, page_size: 20)
  end
end
```
