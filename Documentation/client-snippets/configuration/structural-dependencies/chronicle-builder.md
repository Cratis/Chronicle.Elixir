```elixir
defmodule MyApp.StructuralDependenciesWorkerHost do
  def start_link(connection_string, event_types, worker) do
    # OTP child options carry runtime settings and artifact modules directly.
    children = [
      {Cratis.Chronicle.Client,
       connection_string: connection_string, event_store: "my-store", event_types: event_types},
      worker
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end

  def append_as(authenticated_identity, event_source_id, event) do
    Cratis.Chronicle.append(event_source_id, event, identity: authenticated_identity)
  end
end
```
