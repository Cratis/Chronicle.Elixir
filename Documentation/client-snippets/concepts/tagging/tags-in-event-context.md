```elixir
defmodule MyApp.ReadModels.TaggingUserAnalytics do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :login_count, :integer
    field :critical_login_count, :integer
  end
end

defmodule MyApp.Reducers.TaggingUserAnalyticsReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.TaggingUserAnalytics

  alias MyApp.Events.TaggingUserLoggedIn
  alias MyApp.ReadModels.TaggingUserAnalytics

  @impl true
  def reduce(%TaggingUserLoggedIn{}, model, context) do
    analytics = model || %TaggingUserAnalytics{id: context.event_source_id}

    # Access tags from the event context
    critical? = "critical" in context.tags

    %{
      analytics
      | login_count: analytics.login_count + 1,
        critical_login_count: analytics.critical_login_count + if(critical?, do: 1, else: 0)
    }
  end
end
```
