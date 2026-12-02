```elixir title="The projection - builds queryable state"
defmodule MyApp.ReadModels.TestProjection do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.TestEvent

  schema do
    field :id, :string
    field :message, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestEvent,
      set: [
        id: :event_source_id,
        message: :message
      ]
    )
  end
end
```
