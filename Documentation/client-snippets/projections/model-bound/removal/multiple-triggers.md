```elixir
defmodule MyApp.Events.MbRemovalMultipleAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-multiple-account-opened"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.MbRemovalMultipleAccountClosed do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-multiple-account-closed"

  schema do
  end
end

defmodule MyApp.Events.MbRemovalMultipleAccountMerged do
  use Cratis.Chronicle.Events.EventType, id: "mb-removal-multiple-account-merged"

  schema do
    field :source_account_id, :string
  end
end

defmodule MyApp.ReadModels.MbRemovalMultipleAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbRemovalMultipleAccountOpened, set: [id: :event_source_id, name: :name])
    |> removed_with(MyApp.Events.MbRemovalMultipleAccountClosed, [])
    |> removed_with(MyApp.Events.MbRemovalMultipleAccountMerged, key: :source_account_id)
  end

  # The merged event is raised on the surviving account; its `source_account_id` names the
  # account that is removed.
end
```
