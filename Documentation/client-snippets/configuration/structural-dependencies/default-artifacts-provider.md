```elixir
defmodule MyApp.StructuralDepsDiscovery do
  def start_link do
    # Limit built-in discovery to the modules in the named OTP application.
    Cratis.Chronicle.Client.start_link(event_store: "my-store", otp_app: :my_app)
  end
end
```
