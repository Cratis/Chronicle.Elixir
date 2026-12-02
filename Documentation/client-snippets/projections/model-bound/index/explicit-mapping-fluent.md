```elixir
defmodule MyApp.Events.IndexExplicitAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "index-explicit-account-opened-v1"

  schema do
    field :name, :string
    field :initial_balance, :string
  end
end

defmodule MyApp.ReadModels.IndexExplicitAccountInfo do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :balance, :integer
  end
end

defmodule MyApp.Projections.IndexExplicitAccountProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.IndexExplicitAccountInfo

  alias MyApp.Events.IndexExplicitAccountOpened

  @impl true
  def define(projection) do
    projection
    |> from(IndexExplicitAccountOpened, set: [name: :name, balance: :initial_balance])
  end
end
```
