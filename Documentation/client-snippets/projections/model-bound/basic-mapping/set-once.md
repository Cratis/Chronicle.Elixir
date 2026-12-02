```elixir title="Model-bound set once"
defmodule MyApp.Events.MbSetOnceDocumentRevised do
  use Cratis.Chronicle.Events.EventType, id: "mb-set-once-document-revised"

  schema do
    field :title, :string
  end
end

defmodule MyApp.ReadModels.MbSetOnceDocument do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbSetOnceDocumentRevised

  schema do
    field :original_title, :string
    field :title, :string
    field :created_by, :string
    field :created, :datetime
    field :last_revised, :datetime
  end

  @impl true
  def define(projection) do
    projection
    |> from(MbSetOnceDocumentRevised,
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
