```elixir
defmodule MyApp.Events.SetValueThingHappened do
  use Cratis.Chronicle.Events.EventType, id: "set-value-thing-happened-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.SetValueThing do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.SetValueThingHappened

  schema do
    field :id, :string
    field :status_label, :string
    field :priority, :integer
    field :is_active, :boolean
    field :score, :float
  end

  @impl true
  def define(projection) do
    projection
    |> from(SetValueThingHappened,
      set: [
        id: :event_source_id,
        status_label: "$value(pending)",
        priority: 42,
        is_active: true,
        score: "$value(3.14)"
      ]
    )
  end
end
```
