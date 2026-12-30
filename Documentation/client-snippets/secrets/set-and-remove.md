```elixir
defmodule MyApp.SecretsSetAndRemove do
  alias Cratis.Chronicle.Secrets

  def manage(api_key, tenant_api_key, token) do
    # A secret of the event store: every namespace of it sees the secret.
    :ok = Secrets.set("orders-api-key", api_key)

    # A secret of one namespace, the namespace the client works in, takes precedence over one of the event store.
    :ok = Secrets.set("orders-api-key", tenant_api_key, scope: :namespace)

    # A global secret is visible to every event store, so only an administrator can set it.
    :ok = Secrets.set("shared-webhook-token", token, scope: :global)

    # Only names and scopes come back; there is no way to read a value.
    {:ok, secrets} = Secrets.list()
    Enum.each(secrets, fn secret -> IO.puts("#{secret.name} (#{secret.scope})") end)

    {:ok, _removed} = Secrets.remove("orders-api-key", scope: :namespace)
  end
end
```
