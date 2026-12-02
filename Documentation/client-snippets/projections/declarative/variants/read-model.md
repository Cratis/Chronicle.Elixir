```elixir
# Anchors the logical identity shared by DecVariantBacklogItem and DecVariantPullRequestItem.
# Deliberately not a read model itself, and does not need a common shape with either variant.
defmodule MyApp.ReadModels.DecVariantWorkItem do
end

defmodule MyApp.ReadModels.DecVariantBacklogItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
  end
end

defmodule MyApp.ReadModels.DecVariantPullRequestItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :pull_request_url, :string
  end
end
```
