```elixir
defmodule MyApp.ModelingEventsAddress do
  defstruct [:street, :city]
end

# A fact that happened
defmodule MyApp.Events.ModelingEventsAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-address-changed"

  schema do
    field :address, :string
  end
end

# An intent (that's a command) or a state blob (that's a read model) — not an event
defmodule MyApp.Events.ModelingEventsUpdateAddress do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-update-address"

  schema do
    field :address, :string
  end
end
```
