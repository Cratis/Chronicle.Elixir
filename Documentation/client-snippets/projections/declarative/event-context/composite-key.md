```elixir
defmodule MyApp.Events.DecEventContextUserActionForKey do
  use Cratis.Chronicle.Events.EventType, id: "dec-event-context-user-action-for-key"

  schema do
    field :user_id, :string
    field :action_type, :string
  end
end

defmodule MyApp.ReadModels.DecEventContextEventLogKey do
  defstruct [:date, :sequence_number]
end

defmodule MyApp.ReadModels.DecEventContextEventLogEntry do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :action_type, :string
    field :user_id, :string
  end
end

defmodule MyApp.Projections.DecEventContextEventLogProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecEventContextEventLogEntry

  alias MyApp.Events.DecEventContextUserActionForKey

  @impl true
  def define(projection) do
    projection
    |> from(DecEventContextUserActionForKey,
      key:
        {:composite,
         [
           date: {:event_context, "Occurred"},
           sequence_number: {:event_context, "SequenceNumber"}
         ]}
    )
  end
end
```
