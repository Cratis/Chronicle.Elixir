```elixir
defmodule MyApp.StructuralDepsExplicitArtifactsClient do
  def start_link do
    # Disable discovery when the app's explicit artifact lists are exhaustive.
    options = [event_store: "my-store", discover: false] ++ MyApp.StructuralDepsBookArtifacts.options()
    Cratis.Chronicle.Client.start_link(options)
  end
end
```
