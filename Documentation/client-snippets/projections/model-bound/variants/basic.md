```elixir
defmodule MyApp.Events.MbVariantIssueCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-issue-created-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.Events.MbVariantPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "mb-variant-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end

# Anchors the logical identity shared by every variant. It does not need to be a read model
# itself, and it does not need a common shape with any of the variants.
defmodule MyApp.ReadModels.MbVariantWorkItem do
end

defmodule MyApp.ReadModels.MbVariantBacklogItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbVariantIssueCreated
  alias MyApp.ReadModels.MbVariantWorkItem

  schema do
    field :id, :string
    field :title, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantWorkItem, key: :id)
    |> enters_on(MbVariantIssueCreated)
    |> from(MbVariantIssueCreated, set: [id: :event_source_id, title: :title])
  end
end

defmodule MyApp.ReadModels.MbVariantPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbVariantPullRequestCreated
  alias MyApp.ReadModels.MbVariantWorkItem

  schema do
    field :id, :string
    field :pull_request_url, :string
  end

  @impl true
  def define(projection) do
    projection
    |> variant_of(MbVariantWorkItem, key: :id)
    |> enters_on(MbVariantPullRequestCreated)
    |> from(MbVariantPullRequestCreated,
      set: [id: :event_source_id, pull_request_url: :pull_request_url]
    )
  end
end
```
