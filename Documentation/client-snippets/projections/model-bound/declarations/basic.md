```elixir title="A read model that declares where its values come from"
defmodule MyApp.Events.DeclOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "decl-order-placed-v1"

  schema do
    field :reference, :string
    field :deposit, :integer
  end
end

defmodule MyApp.Events.DeclOrderHeld do
  use Cratis.Chronicle.Events.EventType, id: "decl-order-held-v1"

  schema do
    field :reason, :string
  end
end

defmodule MyApp.Events.DeclOrderReleased do
  use Cratis.Chronicle.Events.EventType, id: "decl-order-released-v1"

  schema do
  end
end

defmodule MyApp.Events.DeclOrderCancelled do
  use Cratis.Chronicle.Events.EventType, id: "decl-order-cancelled-v1"

  schema do
  end
end

defmodule MyApp.Events.DeclAmountCharged do
  use Cratis.Chronicle.Events.EventType, id: "decl-amount-charged-v1"

  schema do
    field :amount, :integer
  end
end

defmodule MyApp.Events.DeclAmountRefunded do
  use Cratis.Chronicle.Events.EventType, id: "decl-amount-refunded-v1"

  schema do
    field :amount, :integer
  end
end

defmodule MyApp.ReadModels.DeclOrderLedger do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    DeclAmountCharged,
    DeclAmountRefunded,
    DeclOrderCancelled,
    DeclOrderHeld,
    DeclOrderPlaced,
    DeclOrderReleased
  }

  from_event DeclOrderPlaced
  removed_with_event DeclOrderCancelled

  schema do
    field :id, :string, set_from_event_source_id: DeclOrderPlaced
    field :reference, :string, set_from: {DeclOrderPlaced, set_once: true}
    field :placed_at, :datetime, set_from_context: {DeclOrderPlaced, :occurred}
    field :status, :string, set_value: {DeclOrderPlaced, "open"}
    field :hold_reason, :string, set_from: {DeclOrderHeld, :reason}, clear_with: DeclOrderReleased
    field :times_held, :integer, count: DeclOrderHeld

    field :charged, :integer,
      add_from: {DeclAmountCharged, :amount},
      subtract_from: {DeclAmountRefunded, :amount}

    field :last_changed, :datetime, from_every: [context: :occurred]
  end
end
```
