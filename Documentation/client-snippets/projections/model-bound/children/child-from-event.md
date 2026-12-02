```elixir
defmodule MyApp.Events.MbChildrenChildFromEventConfigurationAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-child-from-event-configuration-added"

  schema do
    field :dashboard_id, :string
    field :configuration_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.MbChildrenChildFromEventConfigurationRenamed do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-child-from-event-configuration-renamed"

  schema do
    field :dashboard_id, :string
    field :id, :string
    field :name, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenChildFromEventConfiguration do
  defstruct id: nil, name: nil
end

defmodule MyApp.ReadModels.MbChildrenChildFromEventDashboard do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
    field :configurations, {:list, MyApp.ReadModels.MbChildrenChildFromEventConfiguration}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:configurations, [identified_by: :id], fn configurations ->
      configurations
      |> from(MyApp.Events.MbChildrenChildFromEventConfigurationAdded,
        key: :configuration_id,
        parent_key: :dashboard_id,
        set: [id: :configuration_id, name: :name]
      )
      |> from(MyApp.Events.MbChildrenChildFromEventConfigurationRenamed,
        key: :id,
        parent_key: :dashboard_id,
        set: [name: :name]
      )
    end)
  end
end
```
