```elixir
defmodule MyApp.ReadModels.IndexExplicitMbAccountInfo do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.IndexExplicitAccountOpened

  schema do
    field :name, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(IndexExplicitAccountOpened, set: [name: :name, balance: :initial_balance])
  end
end
```
