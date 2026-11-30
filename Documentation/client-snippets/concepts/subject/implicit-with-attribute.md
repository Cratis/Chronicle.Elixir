```elixir
defmodule MyApp.Events.SubjectShippingAddressChangedWithImplicitSubject do
  # `subject:` names the field that holds the data subject, so the subject is
  # derived from `customer_id` and no explicit subject is needed on append.
  use Cratis.Chronicle.Events.EventType,
    id: "subject-shipping-address-changed-with-implicit-subject",
    subject: :customer_id

  schema do
    field :order_id, :string
    field :customer_id, :string
    field :street, :string, pii: true
    field :city, :string, pii: true
  end

end

defmodule MyApp.SubjectImplicitSubjectService do
  alias MyApp.Events.SubjectShippingAddressChangedWithImplicitSubject

  def change_address(order_id, customer_id, street, city) do
    Cratis.Chronicle.append(
      order_id,
      %SubjectShippingAddressChangedWithImplicitSubject{
        order_id: order_id,
        customer_id: customer_id,
        street: street,
        city: city
      }
    )
  end
end
```
