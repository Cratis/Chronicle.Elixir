```elixir title="Multiple set mappings"
defmodule MyApp.Events.AccountOpenedForRename do
  use Cratis.Chronicle.Events.EventType, id: "account-opened-for-rename-v1"

  schema do
    field :account_name, :string
  end
end

defmodule MyApp.Events.AccountRenamedForRename do
  use Cratis.Chronicle.Events.EventType, id: "account-renamed-for-rename-v1"

  schema do
    field :new_name, :string
  end
end

defmodule MyApp.ReadModels.RenameableAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{AccountOpenedForRename, AccountRenamedForRename}

  schema do
    field :id, :string
    field :name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(AccountOpenedForRename,
      set: [
        id: :event_source_id,
        name: :account_name
      ]
    )
    |> from(AccountRenamedForRename, set: [name: :new_name])
  end
end
```
