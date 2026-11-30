```elixir
defmodule MyApp.Events.RemovalAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "removal-account-opened-v1"

  schema do
    field :name, :string
    field :balance, :string
  end
end

defmodule MyApp.Events.RemovalAccountClosed do
  use Cratis.Chronicle.Events.EventType, id: "removal-account-closed-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.RemovalAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{RemovalAccountOpened, RemovalAccountClosed}

  schema do
    field :id, :string
    field :name, :string
    field :balance, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(RemovalAccountOpened, set: [id: :event_source_id, name: :name, balance: :balance])
    |> removed_with(RemovalAccountClosed, [])
  end
end
```
