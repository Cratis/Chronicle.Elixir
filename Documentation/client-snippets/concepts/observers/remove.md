```elixir
defmodule MyApp.ObserverRemoval do
  alias Cratis.Chronicle.Observers
  alias Cratis.Chronicle.Observers.RemovalResult

  def remove(observer_id) do
    {:ok, result} = Observers.remove(observer_id)

    unless RemovalResult.removed?(result) do
      IO.puts("Not removed: #{result.outcome} in namespace #{result.blocking_namespace}")
    end
  end
end
```
