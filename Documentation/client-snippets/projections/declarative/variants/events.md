```elixir
defmodule MyApp.Events.DecVariantIssueCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-variant-issue-created-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.Events.DecVariantPullRequestCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-variant-pull-request-created-v1"

  schema do
    field :pull_request_url, :string
  end
end
```
