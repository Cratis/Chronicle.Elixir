```elixir
defmodule MyApp.Rehearsals.EventOrigin do
  alias Cratis.Chronicle.Branches.BranchReference
  alias Cratis.Chronicle.Events.EventContext

  def describe(%EventContext{branch: %BranchReference{name: name, id: id}}),
    do: "branch #{name}/#{id}"

  def describe(%EventContext{rehearsal: rehearsal}) when is_binary(rehearsal),
    do: "rehearsal #{rehearsal}"

  def describe(%EventContext{}), do: "production"
end
```
