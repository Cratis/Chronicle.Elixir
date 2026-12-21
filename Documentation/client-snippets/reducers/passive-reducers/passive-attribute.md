```elixir
defmodule PassiveReducersTransactionCompleted do
  use Cratis.Chronicle.Events.EventType, id: "passive-reducers-transaction-completed"

  schema do
    field :amount, :string
  end
end

defmodule PassiveReducersAdHocReport do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :total_revenue, :integer
    field :transaction_count, :integer
    field :generated_at, :string
  end
end

# active: false makes the reducer passive: Chronicle does not observe it, so the
# stored read model is not kept up to date. Fold a current value with
# Cratis.Chronicle.ReadModels.DecisionReads.get_detached/2.
defmodule PassiveReducersAdHocReportReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: PassiveReducersAdHocReport, active: false

  @impl true
  def reduce(%PassiveReducersTransactionCompleted{} = event, model, context) do
    revenue = if model, do: model.total_revenue, else: 0
    count = if model, do: model.transaction_count, else: 0

    struct!(PassiveReducersAdHocReport,
      total_revenue: revenue + event.amount,
      transaction_count: count + 1,
      generated_at: Map.get(context, :occurred)
    )
  end
end
```
