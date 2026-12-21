```elixir
defmodule MyApp.GetStartedWorkerRegistration do
  def start_link(connection_string) do
    children = [
      {Cratis.Chronicle.Client,
       connection_string: connection_string,
       event_store: "Quickstart",
       event_types: [MyApp.Events.GetStartedBookAdded]},
      # The task appends once. The Chronicle client stays up under the supervisor.
      {Task,
       fn ->
         :ok = Cratis.Chronicle.Client.await_registration()
         :ok = MyApp.GetStartedWorker.add_book()
       end}
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
