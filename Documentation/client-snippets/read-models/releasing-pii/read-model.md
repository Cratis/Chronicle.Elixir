```elixir
defmodule MyApp.Events.ReleasingPiiSupportTicketOpened do
  use Cratis.Chronicle.Events.EventType, id: "releasing-pii-support-ticket-opened"

  schema do
    field :customer_id, :string
    field :requester_name, :string
  end
end

defmodule MyApp.ReadModels.ReleasingPiiSupportTicket do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :customer_id, :string
    field :requester_name, :string, pii: true
  end

  subject :customer_id
end

defmodule MyApp.Reducers.ReleasingPiiSupportTicketReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.ReleasingPiiSupportTicket

  alias MyApp.Events.ReleasingPiiSupportTicketOpened

  @impl true
  def reduce(%ReleasingPiiSupportTicketOpened{} = event, _model, context) do
    %MyApp.ReadModels.ReleasingPiiSupportTicket{
      id: context.event_source_id,
      customer_id: event.customer_id,
      requester_name: event.requester_name
    }
  end
end
```
