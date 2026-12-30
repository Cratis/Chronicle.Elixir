```elixir
defmodule MyApp.ConsoleApplication do
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Cratis.Chronicle.Client,
       connection_string: "chronicle://localhost:35000",
       event_store: "my-store",
       otp_app: :my_app}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.ConsoleSupervisor)
  end
end
```
