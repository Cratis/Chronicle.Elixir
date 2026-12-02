```elixir
defmodule MyApp.Events.WaitlistNotificationSent do
  use Cratis.Chronicle.Events.EventType, id: "waitlist-notification-sent"

  schema do
  end
end
```
