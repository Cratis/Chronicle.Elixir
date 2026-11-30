```elixir title="Add/subtract functions"
defmodule MyApp.Events.DecFunctionsAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-account-opened"

  schema do
    field :number, :string
  end
end

defmodule MyApp.Events.DecFunctionsMoneyDeposited do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-money-deposited"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.DecFunctionsMoneyWithdrawn do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-money-withdrawn"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.DecFunctionsAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :number, :string
    field :balance, :integer
  end
end

defmodule MyApp.Projections.DecFunctionsAccountProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecFunctionsAccount

  alias MyApp.Events.{
    DecFunctionsAccountOpened,
    DecFunctionsMoneyDeposited,
    DecFunctionsMoneyWithdrawn
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecFunctionsAccountOpened, set: [balance: 0])
    |> from(DecFunctionsMoneyDeposited, add: [balance: :amount])
    |> from(DecFunctionsMoneyWithdrawn, subtract: [balance: :amount])
  end
end
```
