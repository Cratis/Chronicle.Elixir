```elixir
defmodule MyApp.Events.ConstraintsDeclarativeUniqueMappingVersionRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-unique-mapping-version-registered"

  # per_value keeps every version id claimed until a removal event releases it.
  unique :version_id, name: "UniqueMappingVersionId", mode: :per_value

  schema do
    field :version_id, :string
  end
end

defmodule MyApp.Events.ConstraintsDeclarativeUniqueMappingVersionRemoved do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-unique-mapping-version-removed"

  schema do
    field :version_id, :string
  end

  remove_constraint("UniqueMappingVersionId", properties: [:version_id])
end

defmodule MyApp.Events.ConstraintsDeclarativeUniqueMappingVersionsRemoved do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-unique-mapping-versions-removed"

  # Without properties, every claimed value for the event source is released.
  remove_constraint "UniqueMappingVersionId"

  schema do
  end
end
```
