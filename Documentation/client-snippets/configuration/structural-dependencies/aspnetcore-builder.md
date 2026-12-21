```elixir
defmodule MyApp.StructuralDependenciesWebHost do
  def start_link(web_endpoint) do
    children = [{Cratis.Chronicle.Client, event_store: "my-store"}, web_endpoint]
    Supervisor.start_link(children, strategy: :one_for_one)
  end

  def append_as(authenticated_identity, event_source_id, event) do
    # Pass the authenticated identity on the append, not through an injected provider.
    Cratis.Chronicle.append(event_source_id, event, identity: authenticated_identity)
  end
end
```
