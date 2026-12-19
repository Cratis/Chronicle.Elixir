```elixir
defmodule MyApp.GetStartedWebRegistration do
  def start_link(web_endpoint) do
    # OTP supervises the client, which discovers artifacts from the named application.
    children = [
      {Cratis.Chronicle.Client, event_store: "Quickstart", otp_app: :my_app},
      web_endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
