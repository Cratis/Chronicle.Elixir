```elixir
defmodule MyApp.Events.MbVariantSharedIssueCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-shared-issue-created-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.Events.MbVariantSharedPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-shared-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end

defmodule MyApp.Events.MbVariantSharedTitleChanged do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-shared-title-changed-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.ReadModels.MbVariantSharedWorkItem do
end

defmodule MyApp.ReadModels.MbVariantSharedBacklogItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbVariantSharedIssueCreated
  alias MyApp.ReadModels.MbVariantSharedWorkItem

  schema do
    field :id, :string
    field :title, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantSharedWorkItem, key: :id)
    |> enters_on(MbVariantSharedIssueCreated)
    |> from(MbVariantSharedIssueCreated, set: [id: :event_source_id])
  end
end

defmodule MyApp.ReadModels.MbVariantSharedPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbVariantSharedPullRequestCreated
  alias MyApp.ReadModels.MbVariantSharedWorkItem

  schema do
    field :id, :string
    field :title, :string
    field :pull_request_url, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantSharedWorkItem, key: :id)
    |> enters_on(MbVariantSharedPullRequestCreated)
    |> from(MbVariantSharedPullRequestCreated,
      set: [id: :event_source_id, pull_request_url: :pull_request_url]
    )
  end
end

# Declares a mapping every variant of MbVariantSharedWorkItem shares. Every variant must have a
# title member - one that does not is a declaration error, not a silently skipped mapping. Never
# registered as a projection on its own.
defmodule MyApp.Projections.MbVariantSharedHandlers do
  use Cratis.Chronicle.Projections.GlobalHandler,
    identity: MyApp.ReadModels.MbVariantSharedWorkItem

  alias MyApp.Events.MbVariantSharedTitleChanged

  @impl true
  def define(handler) do
    handler
    |> from(MbVariantSharedTitleChanged, set: [title: :title])
  end
end
```
