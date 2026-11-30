```elixir
# Raises Cratis.Chronicle.Confidentiality.PiiAndEncryptedCombinedNotSupported when the
# module compiles.
#
# defmodule MyApp.Events.EncryptedAttrCustomerRegistered do
#   use Cratis.Chronicle.Events.EventType, id: "encrypted-attr-customer-registered"
#
#   schema do
#     field :some_value, :string, pii: true, encrypted: true
#   end
# end
```
