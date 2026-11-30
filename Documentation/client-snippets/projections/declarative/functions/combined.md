```elixir title="Combined functions"
defmodule MyApp.Events.DecFunctionsTransaction do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-transaction"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.DecFunctionsTransactionSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :transaction_count, :integer
    field :total_amount, :integer
    field :processed_events, :integer
  end
end

defmodule MyApp.Projections.DecFunctionsTransactionSummaryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecFunctionsTransactionSummary

  alias MyApp.Events.DecFunctionsTransaction

  @impl true
  def define(projection) do
    projection
    |> from(DecFunctionsTransaction,
      count: :transaction_count,
      add: [total_amount: :amount, processed_events: 1]
    )
  end
end
```
