```elixir
defmodule MyApp.Events.RemovalWithKeyAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "removal-with-key-account-opened-v1"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.RemovalWithKeyAccountClosed do
  use Cratis.Chronicle.Events.EventType, id: "removal-with-key-account-closed-v1"

  schema do
    field :account_id, :string
  end
end

defmodule MyApp.ReadModels.RemovalWithKeyAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{RemovalWithKeyAccountOpened, RemovalWithKeyAccountClosed}

  schema do
    field :id, :string
    field :name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(RemovalWithKeyAccountOpened, set: [id: :event_source_id, name: :name])
    |> removed_with(RemovalWithKeyAccountClosed, key: :account_id)
  end
end
```
