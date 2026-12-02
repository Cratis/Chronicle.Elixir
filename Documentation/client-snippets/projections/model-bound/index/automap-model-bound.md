```elixir
defmodule MyApp.ReadModels.IndexAutoMapMbAccountInfo do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.IndexAutoMapAccountOpened

  # `name` and `balance` are mapped automatically from the matching event
  # fields — no `set:` list needed.
  schema do
    field :name, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(IndexAutoMapAccountOpened)
  end
end
```
