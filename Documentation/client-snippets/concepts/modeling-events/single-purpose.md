```elixir
defmodule MyApp.ModelingEventsCustomerName do
  defstruct [:value]
end

defmodule MyApp.ModelingEventsEmail do
  defstruct [:value]
end

defmodule MyApp.ModelingEventsDeactivationReason do
  defstruct [:value]
end

defmodule MyApp.ModelingEventsCustomerAddress do
  defstruct [:street, :city]
end

# One event trying to be everything — consumers must guess what changed
defmodule MyApp.Events.ModelingEventsCustomerUpdated do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-customer-updated"

  schema do
    field :name, :string
    field :address, :string
    field :email, :string
    field :deactivated, :string
  end
end

# Distinct facts — each consumer subscribes to exactly what it cares about
defmodule MyApp.Events.ModelingEventsCustomerRenamed do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-customer-renamed"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.ModelingEventsCustomerAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-customer-address-changed"

  schema do
    field :address, :string
  end
end

defmodule MyApp.Events.ModelingEventsCustomerDeactivated do
  use Cratis.Chronicle.Events.EventType, id: "modeling-events-customer-deactivated"

  schema do
    field :reason, :string
  end
end
```
