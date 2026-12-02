```elixir
defmodule MyApp.Events.PersonRegistered do
  use Cratis.Chronicle.Events.EventType, id: "graph-person-registered"
  schema do
    field :person_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.PersonRemoved do
  use Cratis.Chronicle.Events.EventType, id: "graph-person-removed"
  schema do
    field :person_id, :string
  end
end

defmodule MyApp.Events.GroupCreated do
  use Cratis.Chronicle.Events.EventType, id: "graph-group-created"
  schema do
    field :group_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.MemberAdded do
  use Cratis.Chronicle.Events.EventType, id: "graph-member-added"
  schema do
    field :person_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Events.MemberRemoved do
  use Cratis.Chronicle.Events.EventType, id: "graph-member-removed"
  schema do
    field :person_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Graphs.Person do
  use Cratis.Chronicle.Graphs.Node
  defstruct person_id: "", name: ""
end

defmodule MyApp.Graphs.Group do
  use Cratis.Chronicle.Graphs.Node
  defstruct group_id: "", name: ""
end

defmodule MyApp.Graphs.MemberOf do
  use Cratis.Chronicle.Graphs.Edge, type: "MEMBER_OF"
  defstruct since: ""
end

defmodule MyApp.Graphs.Organization do
  use Cratis.Chronicle.Graphs.Graph, id: "Organization"

  alias MyApp.Events.{GroupCreated, MemberAdded, MemberRemoved, PersonRegistered, PersonRemoved}
  alias MyApp.Graphs.{Group, MemberOf, Person}

  node Person, key: :person_id do
    from PersonRegistered, key: :person_id, set: [name: :name]
    removed_with PersonRemoved, key: :person_id, detach: true
  end

  node Group, key: :group_id do
    from GroupCreated, key: :group_id
  end

  edge MemberOf, source: Person, target: Group do
    from MemberAdded,
      source_key: :person_id,
      target_key: :group_id,
      set: [since: {:event_context, :occurred}]

    removed_with MemberRemoved, source_key: :person_id, target_key: :group_id
  end
end
```
