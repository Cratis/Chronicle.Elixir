```elixir
defmodule MyApp.Events.CopyPersonalDetailsRecorded do
  use Cratis.Chronicle.Events.EventType, id: "copy-personal-details-recorded"

  schema do
    field :name, :string
    field :social_security_number, :string
  end
end

defmodule MyApp.Events.CopyAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "copy-address-changed"

  schema do
    field :street, :string
    field :city, :string
  end
end

defmodule MyApp.CopyByEventSourceAndTypesService do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{CopyAddressChanged, CopyPersonalDetailsRecorded}

  def copy_personal_data(source_id, target_id) do
    {:ok, job_id} =
      EventLog.copy(source_id, target_id, [CopyPersonalDetailsRecorded, CopyAddressChanged])

    job_id
  end
end
```
