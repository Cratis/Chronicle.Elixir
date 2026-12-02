```elixir
defmodule MyApp.Events.MbVariantFullIssueCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-full-issue-created-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.Events.MbVariantFullPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-full-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end

defmodule MyApp.Events.MbVariantFullBuildCompleted do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-full-build-completed-v1"

  schema do
    field :build_status, :string
  end
end

defmodule MyApp.Events.MbVariantFullTitleChanged do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-full-title-changed-v1"

  schema do
    field :title, :string
  end
end

# Anchors the logical identity shared by MbVariantFullBacklogItem and
# MbVariantFullPullRequestItem. Deliberately not a read model itself.
defmodule MyApp.ReadModels.MbVariantFullWorkItem do
end

# The variant an entity is in before a pull request exists for it.
defmodule MyApp.ReadModels.MbVariantFullBacklogItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbVariantFullIssueCreated
  alias MyApp.ReadModels.MbVariantFullWorkItem

  schema do
    field :id, :string
    field :title, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantFullWorkItem, key: :id)
    |> enters_on(MbVariantFullIssueCreated)
    |> from(MbVariantFullIssueCreated, set: [id: :event_source_id])
  end
end

# The variant an entity enters once a pull request is created for it. build_status is mapped
# from MbVariantFullBuildCompleted - an event that is NOT this variant's entering event, so it
# becomes an update-only join and can never create the row on its own.
defmodule MyApp.ReadModels.MbVariantFullPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{MbVariantFullPullRequestCreated, MbVariantFullBuildCompleted}
  alias MyApp.ReadModels.MbVariantFullWorkItem

  schema do
    field :id, :string
    field :title, :string
    field :pull_request_url, :string
    field :build_status, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantFullWorkItem, key: :id)
    |> enters_on(MbVariantFullPullRequestCreated)
    |> from(MbVariantFullPullRequestCreated,
      set: [id: :event_source_id, pull_request_url: :pull_request_url]
    )
    |> from(MbVariantFullBuildCompleted, set: [build_status: :build_status])
  end
end

# Declares a mapping every variant of MbVariantFullWorkItem shares.
defmodule MyApp.Projections.MbVariantFullSharedHandlers do
  use Cratis.Chronicle.Projections.GlobalHandler, identity: MyApp.ReadModels.MbVariantFullWorkItem

  alias MyApp.Events.MbVariantFullTitleChanged

  @impl true
  def define(handler) do
    handler
    |> from(MbVariantFullTitleChanged, set: [title: :title])
  end
end
```
