```elixir title="Multiple events sharing a constant key"
defmodule MyApp.Events.DecConstantKeyPageViewed do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-page-viewed"

  schema do
    field :page_url, :string
  end
end

defmodule MyApp.Events.DecConstantKeyButtonClicked do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-button-clicked"

  schema do
    field :button_id, :string
  end
end

defmodule MyApp.Events.DecConstantKeyFormSubmitted do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-form-submitted"

  schema do
    field :form_id, :string
  end
end

defmodule MyApp.ReadModels.DecConstantKeyEngagementMetrics do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :page_views, :integer
    field :button_clicks, :integer
    field :form_submissions, :integer
  end
end

defmodule MyApp.Projections.DecConstantKeyEngagementMetricsProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecConstantKeyEngagementMetrics

  alias MyApp.Events.{
    DecConstantKeyPageViewed,
    DecConstantKeyButtonClicked,
    DecConstantKeyFormSubmitted
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecConstantKeyPageViewed,
      key: "metrics",
      count: :page_views
    )
    |> from(DecConstantKeyButtonClicked,
      key: "metrics",
      count: :button_clicks
    )
    |> from(DecConstantKeyFormSubmitted,
      key: "metrics",
      count: :form_submissions
    )
  end
end
```
