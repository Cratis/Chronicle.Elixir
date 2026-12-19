```elixir
defmodule SelfBalanceRegistrations do
  alias Cratis.Chronicle.Client

  # Register the same module as a read model and as its reducer.
  def client_child(connection_string, event_store) do
    {Client,
     connection_string: connection_string,
     event_store: event_store,
     discover: false,
     event_types: [SelfBalanceAdded, SelfBalanceCleared],
     read_models: [SelfAccountBalance],
     reducers: [SelfAccountBalance]}
  end
end
```
