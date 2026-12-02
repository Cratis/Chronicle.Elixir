```elixir
defmodule MyApp.ReadModels.DesigningReadModelsCustomerDetail do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
  end
end

defmodule MyApp.DesigningReadModelsCustomerDetailService do
  alias MyApp.ReadModels.DesigningReadModelsCustomerDetail

  def get_detail(customer_id) do
    Cratis.Chronicle.read_model(DesigningReadModelsCustomerDetail, customer_id)
  end
end
```
