```elixir
defmodule MyApp.Events.SliceCreatedForNestedBasic do
  use Cratis.Chronicle.Events.EventType, id: "nested-basic-slice-created"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.CommandSetForNestedBasic do
  use Cratis.Chronicle.Events.EventType, id: "nested-basic-command-set"

  schema do
    field :name, :string
    field :schema, :string
  end
end

defmodule MyApp.Events.CommandClearedForNestedBasic do
  use Cratis.Chronicle.Events.EventType, id: "nested-basic-command-cleared"

  schema do
  end
end

defmodule MyApp.ReadModels.CommandItemForNestedBasic do
  use Cratis.Chronicle.Schema

  schema do
    field :name, :string
    field :schema, :string
  end
end

defmodule MyApp.ReadModels.SliceForNestedBasic do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :command, MyApp.ReadModels.CommandItemForNestedBasic, default: nil
  end
end

defmodule MyApp.Reducers.SliceForNestedBasic do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.SliceForNestedBasic

  alias MyApp.Events.{CommandClearedForNestedBasic, CommandSetForNestedBasic, SliceCreatedForNestedBasic}
  alias MyApp.ReadModels.{CommandItemForNestedBasic, SliceForNestedBasic}

  # A reducer sets or clears the optional struct without replacing the parent slice.
  @impl true
  def reduce(%SliceCreatedForNestedBasic{name: name}, _current, _context),
    do: %SliceForNestedBasic{name: name}

  def reduce(%CommandSetForNestedBasic{} = event, %SliceForNestedBasic{} = slice, _context),
    do: %{slice | command: %CommandItemForNestedBasic{name: event.name, schema: event.schema}}

  def reduce(%CommandClearedForNestedBasic{}, %SliceForNestedBasic{} = slice, _context),
    do: %{slice | command: nil}

  def reduce(_event, nil, _context), do: nil
end
```
