```elixir
defmodule MyApp.ClaimsNamespace do
  alias Cratis.Chronicle.EventSequences.EventLog

  # Select a namespace from verified claims and a server-owned map of authorized tenants.
  def append(%{"tenant_id" => tenant_id}, authorized_namespaces, event_source_id, event)
      when is_binary(tenant_id) and tenant_id != "" do
    case Map.fetch(authorized_namespaces, tenant_id) do
      {:ok, namespace} when is_binary(namespace) and namespace != "" ->
        EventLog.append(event_source_id, event, namespace: namespace)

      _ ->
        {:error, :tenant_not_authorized}
    end
  end

  def append(_verified_claims, _authorized_namespaces, _event_source_id, _event),
    do: {:error, :missing_tenant}
end
```
