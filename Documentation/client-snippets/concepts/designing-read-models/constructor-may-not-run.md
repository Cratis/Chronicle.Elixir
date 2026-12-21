```elixir
defmodule MyApp.ReadModels.ConstructorLineItem do
  use Cratis.Chronicle.Schema

  schema do
    field :product_name, :string
    field :quantity, :integer
    field :price, :float
  end
end

defmodule MyApp.ReadModels.ConstructorOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :lines, {:list, MyApp.ReadModels.ConstructorLineItem}, default: []
  end

  def from_storage do
    # The decoder fills the struct directly; a separate factory would not run.
    %__MODULE__{lines: []} =
      Cratis.Chronicle.Serialization.decode(__MODULE__, ~s({"id":"order-1"}))
  end
end
```
