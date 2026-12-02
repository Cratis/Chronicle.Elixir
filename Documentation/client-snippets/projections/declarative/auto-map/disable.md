```elixir
defmodule MyApp.Events.AutoMapDisabledAccountRegistered do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-disabled-account-registered"

  schema do
    field :account_name, :string
    field :contact_email, :string
  end
end

defmodule MyApp.ReadModels.AutoMapDisabledAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :created_at, :string
  end

  # Nothing is mapped by name - every property has to be stated.
  @impl true
  def define(projection) do
    projection
    |> no_auto_map()
    |> from(MyApp.Events.AutoMapDisabledAccountRegistered,
      set: [
        name: :account_name,
        email: :contact_email,
        created_at: :occurred
      ]
    )
  end
end
```
