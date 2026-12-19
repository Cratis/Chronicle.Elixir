```elixir
defmodule MyApp.CamelCasingConfiguredWebHost do
  def start_link(web_endpoint) do
    # Configure the store on the OTP child; camelCase event fields need no option.
    children = [
      {Cratis.Chronicle.Client,
       event_store: "MyEventStore", event_types: [MyApp.Events.CamelCasingUserRegistered]},
      web_endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
