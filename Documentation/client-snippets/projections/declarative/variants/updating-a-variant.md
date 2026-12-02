```elixir
defmodule MyApp.Events.DecVariantUpdatingPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-variant-updating-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end

defmodule MyApp.Events.DecVariantUpdatingBuildCompleted do
  use Cratis.Chronicle.Events.EventType, id: "dec-variant-updating-build-completed-v1"

  schema do
    field :build_status, :string
  end
end

defmodule MyApp.ReadModels.DecVariantUpdatingWorkItem do
end

defmodule MyApp.ReadModels.DecVariantUpdatingPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :pull_request_url, :string
    field :build_status, :string
  end
end

# `from DecVariantUpdatingBuildCompleted` is declared exactly like an ordinary multi-event
# projection. Because that event is NOT the one named with enters_on, it is automatically
# reclassified into an update-only join on the variant's own key when the definition is built -
# it can bring an already-active instance up to date, but it can never create one on its own.
defmodule MyApp.Projections.DecVariantUpdatingPullRequestItemProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecVariantUpdatingPullRequestItem

  alias MyApp.Events.{DecVariantUpdatingPullRequestCreated, DecVariantUpdatingBuildCompleted}
  alias MyApp.ReadModels.DecVariantUpdatingWorkItem

  @impl true
  def define(projection) do
    projection
    |> variant_of(DecVariantUpdatingWorkItem, key: :id)
    |> enters_on(DecVariantUpdatingPullRequestCreated)
    |> from(DecVariantUpdatingPullRequestCreated,
      set: [id: :event_source_id, pull_request_url: :pull_request_url]
    )
    |> from(DecVariantUpdatingBuildCompleted, set: [build_status: :build_status])
  end
end
```
