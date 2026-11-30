```elixir
defmodule MyApp.Events.TeamFormed do
  use Cratis.Chronicle.Events.EventType, id: "graph-team-formed"
  schema do
    field :team_id, :string
    field :name, :string
  end
end

defmodule MyApp.Events.TeamMemberJoined do
  use Cratis.Chronicle.Events.EventType, id: "graph-team-member-joined"
  schema do
    field :team_id, :string
  end
end

defmodule MyApp.Events.TeamMemberLeft do
  use Cratis.Chronicle.Events.EventType, id: "graph-team-member-left"
  schema do
    field :team_id, :string
  end
end

defmodule MyApp.Graphs.Team do
  use Cratis.Chronicle.Graphs.Node
  defstruct team_id: "", name: "", member_count: 0
end

defmodule MyApp.Graphs.Teams do
  use Cratis.Chronicle.Graphs.Graph, id: "Teams"

  alias MyApp.Events.{TeamFormed, TeamMemberJoined, TeamMemberLeft}
  alias MyApp.Graphs.Team

  node Team, key: :team_id do
    from TeamFormed, key: :team_id
    from TeamMemberJoined, key: :team_id, increment: :member_count
    from TeamMemberLeft, key: :team_id, decrement: :member_count
  end
end
```
