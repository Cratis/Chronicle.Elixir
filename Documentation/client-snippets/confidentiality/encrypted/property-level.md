```elixir
defmodule MyApp.Events.EncryptedAttrPartnerIntegrationConfigured do
  use Cratis.Chronicle.Events.EventType, id: "encrypted-attr-partner-integration-configured"

  schema do
    field :partner_name, :string
    field :api_key, :string, encrypted: {:subject, "Partner API key"}
  end

end

# When this event is written, api_key is encrypted. partner_name is stored as plaintext.
```
