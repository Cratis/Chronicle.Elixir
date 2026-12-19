```elixir
defmodule MyApp.CamelCasingWorkerHost do
  def start_link(worker) do
    # OTP supervises the worker and client; camelCase event fields need no option.
    children = [
      {Cratis.Chronicle.Client, event_types: [MyApp.Events.CamelCasingUserRegistered]},
      worker
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
