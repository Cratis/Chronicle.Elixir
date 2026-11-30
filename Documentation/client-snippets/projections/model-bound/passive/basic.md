```elixir
defmodule MyApp.Events.PassiveSnapshotCreated do
  use Cratis.Chronicle.Events.EventType, id: "passive-snapshot-created-v1"

  schema do
    field :data, :string
  end
end

defmodule MyApp.ReadModels.PassiveHistoricalSnapshot do
  use Cratis.Chronicle.ReadModels.ReadModel, passive: true

  alias MyApp.Events.PassiveSnapshotCreated

  schema do
    field :id, :string
    field :data, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(PassiveSnapshotCreated, set: [id: :event_source_id, data: :data])
  end
end
```
