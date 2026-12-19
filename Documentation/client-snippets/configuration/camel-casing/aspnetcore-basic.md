```elixir
defmodule MyApp.CamelCasingWebHost do
  def start_link(web_endpoint) do
    # Elixir serializes event fields as camelCase by default; there is no naming-policy switch.
    children = [
      {Cratis.Chronicle.Client, event_types: [MyApp.Events.CamelCasingUserRegistered]},
      web_endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
