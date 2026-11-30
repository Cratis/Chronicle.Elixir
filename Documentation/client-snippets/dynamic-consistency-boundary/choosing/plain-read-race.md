```elixir
defmodule MyApp.Events.PlainReadRaceSeatOpened do
  use Cratis.Chronicle.Events.EventType, id: "plain-read-race-seat-opened"

  schema do
    field :row, :string
  end
end

defmodule MyApp.Events.PlainReadRaceSeatClaimed do
  use Cratis.Chronicle.Events.EventType, id: "plain-read-race-seat-claimed"

  schema do
    field :claimed_by, :string
  end
end

defmodule MyApp.ReadModels.PlainReadRaceSeatAvailability do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :claims, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.PlainReadRaceSeatOpened, set: [id: :event_source_id])
    |> from(MyApp.Events.PlainReadRaceSeatClaimed, count: :claims)
  end
end

defmodule MyApp.ClaimSeatWithAPlainRead do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.PlainReadRaceSeatClaimed

  # Do not use this to make a rule hold. Two requests can both read claims = 0
  # and both append. The read guards nothing.
  def claim(seat_id, claimed_by) do
    {:ok, seat} =
      Cratis.Chronicle.read_model(MyApp.ReadModels.PlainReadRaceSeatAvailability, seat_id)

    if seat != nil and seat.claims > 0 do
      false
    else
      EventLog.append(seat_id, %PlainReadRaceSeatClaimed{claimed_by: claimed_by}) == :ok
    end
  end
end
```
