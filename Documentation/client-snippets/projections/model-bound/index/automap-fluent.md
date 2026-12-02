```elixir
defmodule MyApp.Events.IndexAutoMapAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "index-automap-account-opened-v1"

  schema do
    field :name, :string
    field :balance, :string
  end
end

defmodule MyApp.ReadModels.IndexAutoMapAccountInfo do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :balance, :integer
  end
end

defmodule MyApp.Projections.IndexAutoMapAccountProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.IndexAutoMapAccountInfo

  alias MyApp.Events.IndexAutoMapAccountOpened

  # No `set:` list — matching properties are mapped automatically.
  @impl true
  def define(projection) do
    projection
    |> from(IndexAutoMapAccountOpened)
  end
end
```
