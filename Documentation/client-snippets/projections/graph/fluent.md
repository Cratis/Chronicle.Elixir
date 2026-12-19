```elixir
defmodule MyApp.Events.GraphPersonRegistered do
  use Cratis.Chronicle.Events.EventType, id: "graph-fluent-person-registered"

  schema do
    field :person_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.GraphPersonRemoved do
  use Cratis.Chronicle.Events.EventType, id: "graph-fluent-person-removed"

  schema do
    field :person_id, :string
  end
end

defmodule MyApp.Events.GraphGroupCreated do
  use Cratis.Chronicle.Events.EventType, id: "graph-fluent-group-created"

  schema do
    field :group_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.GraphMemberAdded do
  use Cratis.Chronicle.Events.EventType, id: "graph-fluent-member-added"

  schema do
    field :person_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Events.GraphMemberRemoved do
  use Cratis.Chronicle.Events.EventType, id: "graph-fluent-member-removed"

  schema do
    field :person_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Graphs.Fluent.Person do
  use Cratis.Chronicle.Graphs.Node
  defstruct person_id: "", name: ""
end

defmodule MyApp.Graphs.Fluent.Group do
  use Cratis.Chronicle.Graphs.Node
  defstruct group_id: "", name: ""
end

defmodule MyApp.Graphs.Fluent.MemberOf do
  use Cratis.Chronicle.Graphs.Edge, type: "MEMBER_OF"
  defstruct since: ""
end

defmodule MyApp.Graphs.Fluent.Organization do
  use Cratis.Chronicle.Graphs.Graph, id: "Organization"

  alias MyApp.Events.{
    GraphGroupCreated,
    GraphMemberAdded,
    GraphMemberRemoved,
    GraphPersonRegistered,
    GraphPersonRemoved
  }

  alias MyApp.Graphs.Fluent.{Group, MemberOf, Person}

  node Person, key: :person_id do
    from GraphPersonRegistered, key: :person_id
    removed_with GraphPersonRemoved, key: :person_id, detach: true
  end

  node Group, key: :group_id do
    from GraphGroupCreated, key: :group_id
  end

  edge MemberOf, source: Person, target: Group do
    from GraphMemberAdded,
      source_key: :person_id,
      target_key: :group_id,
      set: [since: {:event_context, :occurred}]

    removed_with GraphMemberRemoved, source_key: :person_id, target_key: :group_id
  end
end
```
