---
title: Secrets
description: Store credentials in Chronicle's write-only secret store from Elixir and have external service operations use them by name.
---

`Cratis.Chronicle.Secrets` is the client of the Chronicle Kernel's **write-only secret store**. A secret is a named value the Kernel keeps encrypted and uses when it builds a request for an [external service](external-services.md). The store is write-only: you can set, replace, remove and list secrets, and nothing returns a value, not even to the client that set it. A secret is therefore never part of a registration, an event or a read model.

```elixir
alias Cratis.Chronicle.Secrets

# A secret of the event store: every namespace of it sees the secret.
:ok = Secrets.set("orders-api-key", api_key)

# A secret of the namespace the client works in takes precedence over one of the event store.
:ok = Secrets.set("orders-api-key", tenant_api_key, scope: :namespace)

# A global secret is visible to every event store, so only an administrator can set it.
:ok = Secrets.set("shared-webhook-token", token, scope: :global)

# Only names and scopes come back.
{:ok, secrets} = Secrets.list()

{:ok, removed?} = Secrets.remove("orders-api-key", scope: :namespace)
```

| Function | Result |
| --- | --- |
| `set(name, value, opts \\ [])` | `:ok`. Sets or replaces the secret in `scope:` (`:event_store` by default, `:namespace`, `:global`). |
| `remove(name, opts \\ [])` | `{:ok, true}` when the secret existed, `{:ok, false}` when it did not. |
| `list(opts \\ [])` | `{:ok, [%Cratis.Chronicle.Secrets.SecretDescription{}]}` with `name`, `scope`, `event_store`, `namespace` and `modified`, across every scope the event store sees. |

`:client` selects a named client, as for the other APIs. The Kernel resolves a name from the narrowest scope to the widest: namespace, event store, global. A name is 1 to 200 characters of letters, digits, space and `_ . - @ :`, and a value is 1 to 65536 characters. A refusal comes back as `{:error, {:validation_results, results}}` and never repeats the value; setting or removing a global secret needs an administrator when the Kernel enforces the administrator policy.

## Using a secret in an operation

A write operation of an HTTP external service declares the secrets it needs by name, with `secret_headers:` (header to secret) and `secret_values:` (body property to secret). The Kernel reads them when it builds the request. A secret name may hold `{key}` (or a placeholder for a part of a composite key) so every instance uses its own secret. Store the secrets before registering the service: registration is refused for a plain name that is not stored. See [External services](external-services.md#shaping-the-request-and-finding-the-instance).

```elixir
:ok = Secrets.set("orders-api-key", api_key)

DefinitionBuilder.http_put_upsert(builder, "PutOrder", "/orders/{key}",
  secret_headers: %{"X-Api-Key" => "orders-api-key"},
  secret_values: %{"client_secret" => "orders-client-secret"}
)
```

Secrets are for external service operations. The Kernel encrypts them with its encryption certificate in the configured store (the database, Vault or Azure Key Vault); see the Chronicle documentation on [secrets](/chronicle/hosting/configuration/secrets/) for the backends, rotation and limits.
