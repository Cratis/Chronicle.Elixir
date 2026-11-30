```elixir
defmodule MyApp.Events.CapturesIndexCustomerChanged do
  use Cratis.Chronicle.Events.EventType, id: "CustomerChanged"

  schema do
    field :first_name, :string
    field :last_name, :string
  end
end

defmodule MyApp.Events.CapturesIndexBillingAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "BillingAddressChanged"

  schema do
    field :street, :string
  end
end

defmodule MyApp.Events.CapturesIndexItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "ItemAdded"

  schema do
    field :line_number, :string
  end
end

defmodule MyApp.Captures.CapturesIndexCustomerCapture do
  use Cratis.Chronicle.Captures.Capture, name: "CustomerCapture"

  alias MyApp.Events.{
    CapturesIndexBillingAddressChanged,
    CapturesIndexCustomerChanged,
    CapturesIndexItemAdded
  }

  api_source("CustomersApi", poll: "5m")

  key("customerId")

  map do
    rename(:full_name, :fornavn)
    translate(:status, :status, [{"aktiv", "active"}, {"inaktiv", "inactive"}])
  end

  append CapturesIndexCustomerChanged, when: {:any, ["firstName", "lastName"]} do
    set(:first_name, "$.firstName")
  end

  nested :billing_address do
    map do
      rename(:street, :"fakturaAdresse.gate")
    end

    append CapturesIndexBillingAddressChanged, when: "street" do
      set(:street, "$.street")
    end
  end

  children :line_items, identified_by: :line_number do
    append CapturesIndexItemAdded, when: :added do
      set(:line_number, "$.lineNumber")
    end
  end
end
```
