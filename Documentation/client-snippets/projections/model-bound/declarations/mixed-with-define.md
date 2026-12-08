```elixir title="Declarations and the fluent pipeline on one read model"
defmodule MyApp.Events.DeclTicketOpened do
  use Cratis.Chronicle.Events.EventType, id: "decl-ticket-opened-v1"

  schema do
    field :title, :string
  end
end

defmodule MyApp.ReadModels.DeclTicket do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.DeclTicketOpened

  schema do
    field :title, :string, set_from: DeclTicketOpened
    field :opened_by, :string
    field :opened_per_user, {:map, :integer}
  end

  # What a field cannot say on its own goes in the pipeline; it adds to the declarations.
  @impl true
  def define(projection) do
    from(projection, DeclTicketOpened,
      set: [opened_by: {:caused_by, :name}],
      count: [opened_per_user: {:caused_by, :subject}]
    )
  end
end
```
