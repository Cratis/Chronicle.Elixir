```elixir
defmodule MyApp.Events.CapturesIndexInvoiceStatusChanged do
  use Cratis.Chronicle.Events.EventType, id: "InvoiceStatusChanged"

  schema do
    field :status, :string
  end
end

defmodule MyApp.Captures.CapturesIndexInvoiceCapture do
  use Cratis.Chronicle.Captures.Capture, name: "InvoiceCapture"

  alias MyApp.Events.CapturesIndexInvoiceStatusChanged

  api_source("InvoicingApi", route: "/invoices", poll: "10m")

  key("id")

  append CapturesIndexInvoiceStatusChanged, when: "status" do
    set(:status, "$.status")
  end
end
```
