```elixir title="Set a value only once"
defmodule MyApp.Events.DecSetOnceDocumentRevised do
  use Cratis.Chronicle.Events.EventType, id: "dec-set-once-document-revised"

  schema do
    field :title, :string
  end
end

defmodule MyApp.ReadModels.DecSetOnceDocument do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :original_title, :string
    field :title, :string
    field :created_by, :string
    field :created, :datetime
    field :last_revised, :datetime
  end
end

defmodule MyApp.Projections.DecSetOnceDocumentProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecSetOnceDocument

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.DecSetOnceDocumentRevised,
      set_once: [
        original_title: :title,
        created_by: {:caused_by, :subject},
        created: :occurred
      ],
      set: [title: :title, last_revised: :occurred]
    )
  end
end
```
