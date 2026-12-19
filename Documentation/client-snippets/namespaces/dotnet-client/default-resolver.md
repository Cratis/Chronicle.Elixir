```elixir
defmodule MyApp.DefaultNamespaceClient do
  def start_link do
    # Set the namespace directly; omitting it also selects "Default".
    Cratis.Chronicle.Client.start_link(event_store: "my-store", namespace: "Default")
  end
end
```
