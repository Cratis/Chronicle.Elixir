```elixir title="Nested object events"
defmodule MyApp.Events.NestedSliceCreated do
  use Cratis.Chronicle.Events.EventType, id: "nested-slice-created"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.NestedSliceCommandSet do
  use Cratis.Chronicle.Events.EventType, id: "nested-slice-command-set"

  schema do
    field :name, :string
    field :schema, :string
  end
end

defmodule MyApp.Events.NestedSliceCommandCleared do
  use Cratis.Chronicle.Events.EventType, id: "nested-slice-command-cleared"

  schema do
  end
end
```
