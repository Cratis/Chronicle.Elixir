```elixir
defmodule MyApp.Security.SecurityOverviewPartnerApiKey do
  use Cratis.Chronicle.Concept, type: :string
  encrypted()
end

defmodule MyApp.Events.SecurityOverviewPartnerIntegrationConfigured do
  use Cratis.Chronicle.Events.EventType, id: "security-overview-partner-integration-configured"

  schema do
    field :api_key, MyApp.Security.SecurityOverviewPartnerApiKey, default: %MyApp.Security.SecurityOverviewPartnerApiKey{}
  end
end
```
