```elixir title="Dictionary entries keyed by event content"
defmodule MyApp.Events.DecDictionarySeriesAssigned do
  use Cratis.Chronicle.Events.EventType, id: "dec-dictionary-series-assigned"

  schema do
    field :slot, :string
    field :series_id, :string
  end
end

defmodule MyApp.Events.DecDictionarySlotCleared do
  use Cratis.Chronicle.Events.EventType, id: "dec-dictionary-slot-cleared"

  schema do
    field :slot, :string
  end
end

defmodule MyApp.ReadModels.DecDictionarySchedule do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :series_by_slot, :map
  end
end

defmodule MyApp.Projections.DecDictionaryScheduleProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecDictionarySchedule

  alias MyApp.Events.{DecDictionarySeriesAssigned, DecDictionarySlotCleared}

  @impl true
  def define(projection) do
    projection
    |> from(DecDictionarySeriesAssigned,
      set: [series_by_slot: {:entry, {:event_content, :slot}, :series_id}]
    )
    |> from(DecDictionarySlotCleared, remove: [series_by_slot: {:event_content, :slot}])
  end
end
```
