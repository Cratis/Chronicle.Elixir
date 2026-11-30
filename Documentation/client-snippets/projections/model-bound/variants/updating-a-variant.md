```elixir
defmodule MyApp.Events.MbVariantUpdatingPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-updating-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end

defmodule MyApp.Events.MbVariantUpdatingBuildCompleted do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-updating-build-completed-v1"

  schema do
    field :build_status, :string
  end
end

defmodule MyApp.ReadModels.MbVariantUpdatingWorkItem do
end

# build_status is mapped from MbVariantUpdatingBuildCompleted - an event that is NOT this
# variant's entering event, so it is automatically reclassified into an update-only join. It can
# bring an already-active instance up to date, but it can never create one on its own.
defmodule MyApp.ReadModels.MbVariantUpdatingPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{MbVariantUpdatingPullRequestCreated, MbVariantUpdatingBuildCompleted}
  alias MyApp.ReadModels.MbVariantUpdatingWorkItem

  schema do
    field :id, :string
    field :pull_request_url, :string
    field :build_status, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantUpdatingWorkItem, key: :id)
    |> enters_on(MbVariantUpdatingPullRequestCreated)
    |> from(MbVariantUpdatingPullRequestCreated,
      set: [id: :event_source_id, pull_request_url: :pull_request_url]
    )
    |> from(MbVariantUpdatingBuildCompleted, set: [build_status: :build_status])
  end
end
```
