```elixir
defmodule MyApp.Events.SubjectShippingAddressChanged do
  use Cratis.Chronicle.Events.EventType, id: "subject-shipping-address-changed"

  schema do
    field :street, :string
  end
end

defmodule MyApp.SubjectShippingService do
  alias MyApp.Events.SubjectShippingAddressChanged

  def change_address(order_id, customer_id, street) do
    Cratis.Chronicle.append(order_id, %SubjectShippingAddressChanged{street: street},
      subject: customer_id
    )
  end
end
```
