```elixir
defmodule MyApp.Events.CountersUserLoggedInFull do
  use Cratis.Chronicle.Events.EventType, id: "counters-user-logged-in-full-v1"

  schema do
    field :timestamp, :string
  end
end

defmodule MyApp.Events.CountersUserLoggedOutFull do
  use Cratis.Chronicle.Events.EventType, id: "counters-user-logged-out-full-v1"

  schema do
    field :timestamp, :string
  end
end

defmodule MyApp.Events.CountersPurchaseMade do
  use Cratis.Chronicle.Events.EventType, id: "counters-purchase-made-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.CountersRefundIssued do
  use Cratis.Chronicle.Events.EventType, id: "counters-refund-issued-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.CountersUserActivity do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    CountersUserLoggedInFull,
    CountersUserLoggedOutFull,
    CountersPurchaseMade,
    CountersRefundIssued
  }

  schema do
    field :user_id, :string
    field :total_logins, :integer
    field :total_logouts, :integer
    field :active_sessions, :integer
    field :purchase_count, :integer
    field :refund_count, :integer
    field :net_spent, :integer
  end

  # Track login/logout counts and active sessions
  @impl true
  def define(projection) do
    projection
    |> from(CountersUserLoggedInFull,
      set: [user_id: :event_source_id],
      count: :total_logins,
      add: [active_sessions: 1]
    )
    |> from(CountersUserLoggedOutFull,
      count: :total_logouts,
      subtract: [active_sessions: 1]
    )
    |> from(CountersPurchaseMade,
      count: :purchase_count,
      add: [net_spent: :amount]
    )
    |> from(CountersRefundIssued,
      count: :refund_count,
      subtract: [net_spent: :amount]
    )
  end

  # Track transaction counts and net value
end
```
