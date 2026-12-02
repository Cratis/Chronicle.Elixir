```elixir title="Business defaults"
defmodule MyApp.Events.DecInitialValuesOrderSubmitted do
  use Cratis.Chronicle.Events.EventType, id: "dec-initial-values-order-submitted"

  schema do
    field :customer_name, :string
    field :total_amount, :string
  end
end

defmodule MyApp.ReadModels.DecInitialValuesOrderSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :customer_name, :string
    field :status, :string, default: "Draft"
    field :total_amount, :integer
    field :submitted_at, :datetime, default: ~U[1970-01-01 00:00:00Z]
    field :notes, :string, default: "No notes"
  end
end

defmodule MyApp.Projections.DecInitialValuesOrderSummaryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecInitialValuesOrderSummary

  alias MyApp.Events.DecInitialValuesOrderSubmitted

  @impl true
  def define(projection) do
    projection
    |> from(DecInitialValuesOrderSubmitted,
      set: [
        status: "$value(Submitted)",
        submitted_at: :occurred
      ]
    )
  end
end
```
