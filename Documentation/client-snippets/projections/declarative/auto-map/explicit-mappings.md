```elixir title="AutoMap with explicit mappings"
defmodule MyApp.Events.AutoMapAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-account-opened"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.AutoMapAccountEmailChanged do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-account-email-changed"

  schema do
    field :email, :string
  end
end

defmodule MyApp.ReadModels.AutoMapAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :status, :string
    field :created_at, :string
  end
end

defmodule MyApp.Projections.AutoMapAccountProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.AutoMapAccount

  alias MyApp.Events.{AutoMapAccountEmailChanged, AutoMapAccountOpened}

  # `name` and `email` are mapped automatically by AutoMap; only the
  # exceptions below need an explicit set:.
  @impl true
  def define(projection) do
    projection
    |> from(AutoMapAccountOpened,
      set: [
        status: "$value(Active)",
        created_at: :occurred
      ]
    )
    |> from(AutoMapAccountEmailChanged)
  end

  # Uses AutoMap for `email` — no set: list needed.
end
```
