```elixir
# The encrypted: option of a schema field marks one struct field:
#
#   field :api_key, :string, encrypted: true                        # subject scope
#   field :secret, :string, encrypted: :namespace                   # a scope
#   field :token, :string, encrypted: {:global, "Partner token"}    # a scope and details
#
# Cratis.Chronicle.Concept.encrypted/0,1,2 - imported automatically inside modules
# that `use Cratis.Chronicle.Concept`. Marks the concept's value itself.
#
#   defmacro encrypted(scope \\ :subject, details \\ "")
```
