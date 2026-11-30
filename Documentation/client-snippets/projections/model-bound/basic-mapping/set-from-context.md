```elixir title="Map event context"
defmodule MyApp.Events.OrderPlacedForAudit do
  use Cratis.Chronicle.Events.EventType, id: "order-placed-for-audit-v1"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.ReadModels.AuditedOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.OrderPlacedForAudit

  schema do
    field :id, :string
    field :customer_name, :string
    field :ordered_at, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(OrderPlacedForAudit,
      set: [
        id: :event_source_id,
        customer_name: :customer_name,
        ordered_at: :occurred
      ]
    )
  end
end
```
