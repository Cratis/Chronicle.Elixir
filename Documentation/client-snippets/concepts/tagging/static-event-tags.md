```elixir
defmodule MyApp.Events.TaggingStaticUserLoggedIn do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-static-user-logged-in",
    tags: ["analytics", "user-action"]

  schema do
    field :user_id, :string
    field :logged_in_at, :string
  end
end

# There is one `tags:` option: list every tag the event type carries in it.
defmodule MyApp.Events.TaggingStaticUserPasswordChanged do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-static-user-password-changed",
    tags: ["security", "audit"]

  schema do
    field :user_id, :string
    field :changed_at, :string
  end
end
```
