```elixir
defmodule MyApp.Events.SetValueSubscriptionStarted do
  use Cratis.Chronicle.Events.EventType, id: "set-value-subscription-started-v1"

  schema do
  end
end

defmodule MyApp.Events.SetValueSubscriptionPaused do
  use Cratis.Chronicle.Events.EventType, id: "set-value-subscription-paused-v1"

  schema do
  end
end

defmodule MyApp.Events.SetValueSubscriptionCanceled do
  use Cratis.Chronicle.Events.EventType, id: "set-value-subscription-canceled-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.SetValueSubscription do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    SetValueSubscriptionStarted,
    SetValueSubscriptionPaused,
    SetValueSubscriptionCanceled
  }

  schema do
    field :id, :string
    field :state, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(SetValueSubscriptionStarted, set: [id: :event_source_id, state: "$value(active)"])
    |> from(SetValueSubscriptionPaused, set: [state: "$value(paused)"])
    |> from(SetValueSubscriptionCanceled, set: [state: "$value(canceled)"])
  end
end
```
