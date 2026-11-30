```elixir
defmodule MyApp.Events.MbClearingNullableNoted do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-nullable-noted"

  schema do
    field :note, :string
  end
end

defmodule MyApp.Events.MbClearingNullableCleared do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-nullable-cleared"

  schema do
  end
end

defmodule MyApp.ReadModels.MbClearingNullableProject do
  use Cratis.Chronicle.ReadModels.ReadModel

  # The member a clear_with/2 or clear: target names has to default to `nil`. A struct field
  # that defaults to a concrete value such as "" is not nullable to the kernel, and clearing it
  # writes the type default back instead of no value — the same ambiguity .NET's
  # CannotClearNonNullableMember check exists to prevent.
  schema do
    field :project_id, :string
    field :note, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbClearingNullableNoted, set: [note: :note])
    |> clear_with(MyApp.Events.MbClearingNullableCleared, [:note])
  end
end
```
