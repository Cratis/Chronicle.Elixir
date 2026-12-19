```elixir
defmodule MyApp.StructuralDependenciesDirectClient do
  def start_link(connection_string, event_types, projections) do
    # Pass artifact modules as options; client diagnostics use Elixir's Logger.
    Cratis.Chronicle.Client.start_link(
      connection_string: connection_string,
      discover: false,
      event_types: event_types,
      projections: projections
    )
  end
end
```
