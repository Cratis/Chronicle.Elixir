```elixir
defmodule MyApp.Events.TaggingByCommunicationChannelExample do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-by-communication-channel-example",
    tags: ["Email", "SMS", "Push", "Webhook"]

  schema do
    field :data, :string
  end
end
```
