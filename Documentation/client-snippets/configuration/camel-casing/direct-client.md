```elixir
defmodule MyApp.CamelCasingDirectClient do
  alias Cratis.Chronicle.{Client, Serialization}
  alias MyApp.Events.CamelCasingUserRegistered

  def start_link do
    Client.start_link(event_types: [CamelCasingUserRegistered])
  end

  # Event fields use camelCase without a naming policy.
  def event_payload do
    CamelCasingUserRegistered
    |> struct!(first_name: "Alex")
    |> Serialization.encode()
  end
end
```
