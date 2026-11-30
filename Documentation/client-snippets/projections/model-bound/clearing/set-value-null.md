```elixir
defmodule MyApp.Events.MbClearingSetValueNullNoted do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-set-value-null-noted"

  schema do
    field :note, :string
  end
end

defmodule MyApp.Events.MbClearingSetValueNullCleared do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-set-value-null-cleared"

  schema do
  end
end

defmodule MyApp.ReadModels.MbClearingSetValueNullProject do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :project_id, :string
    field :note, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbClearingSetValueNullNoted, set: [note: :note])
    |> from(MyApp.Events.MbClearingSetValueNullCleared, clear: [:note])
  end

  # clear: [...] builds the same "$null" mapping as clear_with/2 — reach for whichever reads
  # better alongside the rest of a from/2 call's options.
end
```
