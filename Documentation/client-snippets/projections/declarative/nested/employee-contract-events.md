```elixir title="Employee contract events"
defmodule MyApp.Events.NestedContractEmployeeHired do
  use Cratis.Chronicle.Events.EventType, id: "nested-contract-employee-hired"

  schema do
    field :name, :string
    field :department, :string
  end
end

defmodule MyApp.Events.NestedContractStarted do
  use Cratis.Chronicle.Events.EventType, id: "nested-contract-started"

  schema do
    field :contract_id, :uuid
    field :start_date, :date
    field :end_date, :date
    field :type, :string
  end
end

defmodule MyApp.Events.NestedContractExtended do
  use Cratis.Chronicle.Events.EventType, id: "nested-contract-extended"

  schema do
    field :new_end_date, :date
  end
end

defmodule MyApp.Events.NestedContractEnded do
  use Cratis.Chronicle.Events.EventType, id: "nested-contract-ended"

  schema do
  end
end
```
