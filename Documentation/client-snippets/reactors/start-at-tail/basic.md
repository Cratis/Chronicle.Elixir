```elixir
defmodule WelcomeEmailRequested do
  use Cratis.Chronicle.Events.EventType, id: "welcome-email-requested"

  schema do
    field :email, :string
  end
end

defmodule SendWelcomeEmails do
  # Begin at the tail of the event sequence the first time this reactor is
  # registered, so it never acts on history that predates it.
  use Cratis.Chronicle.Reactors.Reactor, start_at_tail: true

  @impl true
  def handle(%WelcomeEmailRequested{}, _context) do
    # Send the email.
    :ok
  end
end
```
