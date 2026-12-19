```elixir
defmodule MyApp.NamespaceWorkerHost do
  def start_link(authorized_namespace, worker) do
    # Configure a tenant-specific worker's client with the namespace selected by the host.
    children = [
      {Cratis.Chronicle.Client, event_store: "my-store", namespace: authorized_namespace},
      worker
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
```
