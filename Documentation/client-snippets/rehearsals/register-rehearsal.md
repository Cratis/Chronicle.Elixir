```elixir
defmodule MyApp.Rehearsals.Registration do
  def register, do: Cratis.Chronicle.Branches.register_rehearsal("Staging", allow_merge: false)
end
```
