```elixir
defmodule MyApp.Events.RepairReactorConcertAnnounced do
  use Cratis.Chronicle.Events.EventType, id: "repair-reactor-concert-announced"

  schema do
    field :name, :string
    field :capacity, :string
  end
end

defmodule MyApp.Events.RepairReactorSeatReserved do
  use Cratis.Chronicle.Events.EventType, id: "repair-reactor-seat-reserved"

  schema do
    field :reserved_by, :string
  end
end

defmodule MyApp.Events.RepairReactorConcertOverbooked do
  use Cratis.Chronicle.Events.EventType, id: "repair-reactor-concert-overbooked"

  schema do
    field :excess, :string
  end
end

defmodule MyApp.ReadModels.RepairReactorConcertSeats do
  use Cratis.Chronicle.ReadModels.ReadModel, passive: true

  schema do
    field :id, :string
    field :capacity, :integer
    field :reserved, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.RepairReactorConcertAnnounced,
      set: [id: :event_source_id, capacity: :capacity]
    )
    |> from(MyApp.Events.RepairReactorSeatReserved, count: :reserved)
  end
end

defmodule MyApp.Reactors.RepairReactorOverbookingRepair do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.{RepairReactorConcertOverbooked, RepairReactorSeatReserved}
  alias MyApp.ReadModels.RepairReactorConcertSeats

  # A passive read model is folded when it is read, so it includes the reservation that triggered this call.
  @impl true
  def handle(%RepairReactorSeatReserved{}, context) do
    {:ok, seats} = Cratis.Chronicle.read_model(RepairReactorConcertSeats, context.event_source_id)

    case seats do
      %RepairReactorConcertSeats{reserved: reserved, capacity: capacity}
      when reserved > capacity ->
        {:ok, %RepairReactorConcertOverbooked{excess: reserved - capacity}}

      _ ->
        :ok
    end
  end
end
```
