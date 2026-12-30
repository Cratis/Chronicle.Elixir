---
title: External services
description: Register HTTP, gRPC or database services with Chronicle from Elixir so kernel features such as captures can reference those services by name.
---

`Cratis.Chronicle.ExternalServices` provides an idiomatic Elixir API for registering external service definitions with Chronicle.

External services let the Chronicle kernel talk to systems outside the event store — an HTTP or gRPC API or a MsSql/PostgreSql database — under a name other kernel features (such as [captures](captures.md)) can reference. They are usually configured in the Workbench, but the Elixir client also exposes a programmatic API.

Definitions are registered against the selected client's event store, not a namespace.
Choose an HTTP, gRPC or database definition and confirm the endpoint and authority before registration.
Keep credentials and connection details out of shared diagnostics.

## Registering an HTTP service

Register an HTTP endpoint with bearer-token authentication and a custom header:

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersApi", fn builder ->
    builder
    |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.http("https://api.example.com")
    |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_bearer_token(token)
    |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_header("X-Tenant", "acme")
  end)
```

`configure` receives a `Cratis.Chronicle.ExternalServices.DefinitionBuilder` and must return it (or a continuation of it) once the endpoint is configured.

## Registering a gRPC service

A gRPC service is registered like an HTTP one, with the same authorization and headers; the headers are sent as call metadata. A [capture](captures.md) on it names the method to call. Chronicle needs a description of the method's messages, and by default it asks the server's reflection for it, so **the server must have gRPC server reflection enabled**:

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("Spectrum", fn builder ->
    builder
    |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.grpc("https://spectrum.example.com")
    |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_bearer_token(token)
  end)
```

Many servers do not expose reflection. Give the service a **descriptor set** instead and Chronicle builds the method from it and never asks the server for its types. Write the set with `protoc --descriptor_set_out=spectrum.desc --include_imports spectrum.proto`:

```elixir
Cratis.Chronicle.ExternalServices.register("Spectrum", fn builder ->
  builder
  |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.grpc("https://spectrum.example.com")
  |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_grpc_descriptor_set_file("priv/spectrum.desc")
  |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_bearer_token(token)
end)
```

What the client registers is what the kernel reads with, so a changed `.proto` takes effect when the client registers the service again, which it does on every connection. `with_grpc_descriptor_set/2` takes the bytes, and `with_grpc_reflection/1` goes back to the default.

This needs a Chronicle kernel with gRPC external services; older kernels refuse the endpoint type.

## Registering a database service

Register a PostgreSQL database endpoint:

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersDb", fn builder ->
    Cratis.Chronicle.ExternalServices.DefinitionBuilder.postgre_sql(
      builder,
      "db.example.com",
      "customers",
      "postgres",
      password,
      5432
    )
  end)
```

Use `Cratis.Chronicle.ExternalServices.DefinitionBuilder.ms_sql/6` instead for a Microsoft SQL Server endpoint — it takes the same host, database, username, password, and port arguments.

## Builder API

`Cratis.Chronicle.ExternalServices.DefinitionBuilder` is immutable and pipeline-friendly.

The scope argument of `with_oauth/5` is optional. Omit it and no scope is requested from the authority. It applies to the outbound OAuth client-credentials call only, not to the client's own connection to the kernel.

- `http/2` configures an HTTP endpoint, `grpc/2` a gRPC endpoint.
- `ms_sql/6` and `postgre_sql/6` configure a database endpoint — mutually exclusive with `http/2`, `grpc/2` and each other; the last call wins.
- `with_basic_auth/3`, `with_bearer_token/2`, and `with_oauth/4` (or `with_oauth/5` with an optional scope) are mutually exclusive with each other and only meaningful for HTTP and gRPC endpoints.
- `with_managed_identity/2,3` authorizes with the Kernel's own [managed identity](#managed-identity); it is an alternative to the three above.
- `with_header/3` adds or replaces an HTTP header sent with every request.
- `allow_writes/1`, the typed HTTP declarations (`http_put_upsert/4`, `http_post_upsert/4`, `http_patch_upsert/4`, `http_delete_remove/4`, `http_post_remove/4`, `http_get_read/4` and `http_post_read/4`), the generic `http_upsert/5`, `http_remove/5` and `http_read/5`, and `grpc_upsert/6`, `grpc_remove/5` and `grpc_read/4` declare the [write operations](#writing-state-to-an-external-service) of an HTTP or gRPC service. A write also states its [idempotency](#idempotent-operations).
- `with_option/3` adds a provider-specific option to a database endpoint's connection configuration.

The authentication setters in this catalog are alternatives, not a cumulative pipeline to run.
Choose basic, bearer, OAuth or managed identity; a later authentication setter replaces the earlier choice.

```elixir
builder
|> DefinitionBuilder.http("https://api.example.com")
|> DefinitionBuilder.with_basic_auth("user", "password")
|> DefinitionBuilder.with_bearer_token("token")
|> DefinitionBuilder.with_oauth("https://login.example.com", "client-id", "client-secret", "api.read")
|> DefinitionBuilder.with_header("x-tenant", "acme")
```

## Managed identity

`with_managed_identity(builder, scope, client_id \\ nil)` has the Chronicle Kernel acquire the access token itself, with the managed or workload identity of its host, and send it as a bearer token with every request, including capture polls and the writes of a sink. No secret is registered or stored for the service. `client_id` names a user-assigned identity; leave it out for the host's system-assigned one.

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("OrdersApi", fn builder ->
    builder
    |> DefinitionBuilder.http("https://orders.example.com")
    |> DefinitionBuilder.with_managed_identity("api://<orders-application-id>/.default")
  end)
```

The Kernel operator approves identities, scopes and hosts (`ExternalServices:ManagedIdentity`) and registration is refused for one that is not approved. A token is acquired when the service is called, not when it is registered. It works for HTTP and gRPC endpoints and replaces any other authorization. See the Chronicle documentation on [managed identity for external services](/chronicle/external-services/#managed-identity).

## Credentials are encrypted at rest

The Kernel stores the credentials of an external service (a password, a bearer token, an OAuth client secret, a database password and the value of a header whose name looks like a credential, such as `X-Api-Key`) encrypted with its encryption certificate, and never returns them. Nothing changes in how the client registers a service: it keeps sending the credential, and registering again with the same credential leaves the stored value as it is. A production Kernel with no certificate refuses to register a service that carries a credential. To keep a credential out of the registration entirely, use [managed identity](#managed-identity) or a [stored secret](secrets.md) that an operation declares.

## Writing state to an external service

A service can also be the storage of a read model: Chronicle writes the read model's state to it and nothing is materialized in Chronicle. Declare the write operations on the service, allow writes, and name the service and operations in a read model's [external service sink](sinks.md#storing-a-read-model-in-an-external-service). HTTP and gRPC services have separate operation shapes; a service takes only the shape of its own endpoint kind.

Writes are off until you call `allow_writes/1`: the permission is per service.

### Idempotent operations

Replaying a read model into a service is only safe when sending a write again leaves the same result. That is a property of the **operation**, so it is declared on each write operation: an upsert or a remove. A read is always safe to repeat and states nothing.

| Operation | Idempotent when |
| --- | --- |
| HTTP, stated | `idempotency: :idempotent` or `idempotency: :not_idempotent`. What is stated always wins. |
| HTTP, not stated | The verb is `GET`, `HEAD`, `OPTIONS`, `PUT` or `DELETE` (RFC 9110). `POST` and `PATCH` are not idempotent. |
| gRPC, stated | `:idempotent` or `:not_idempotent`. |
| gRPC, not stated | Never: a method has no verb to say it, so it is treated as **not** idempotent. `grpc_upsert/6` and `grpc_remove/5` therefore require you to state it. |

A service, and so a sink that writes to it, can be replayed only when every write operation the sink uses is idempotent. See [what the sink's replay setting does with it](sinks.md#replay-and-idempotency).

Three things have similar names:

| | What it is | Who decides |
| --- | --- | --- |
| **Idempotent operation** | A statement about one write operation: repeating it leaves the same result. | You, per operation, when you register the service. |
| **Idempotency key** (the `Idempotency-Key` header, the `idempotency-key` gRPC metadata) | The mechanism: a stable key Chronicle sends with every write, the same one for the same write each time, so a service can recognize a repeat. | Chronicle always sends it; the service chooses whether to honor it. |
| **Replay policy** (`:replay` on the sink) | Whether a sink may be replayed: `:allowed`, `:none` or not stated (derived). | The author of the read model. It can only *narrow* what the operations allow. |

The idempotency of an operation and the derived replay need a Chronicle kernel from the release that brought per-operation idempotency. Do not rely on an older kernel to understand the idempotency a write states or a sink whose replay is not stated.

Stating an operation idempotent says that the service honors the key, or that the write is naturally repeatable, such as a `PUT` that replaces the whole resource. It does not change what Chronicle sends. A `POST` that creates a new resource every time and ignores the key is *not* idempotent, however it is declared.

### HTTP operations

There is one declaration per verb, so the verb and the idempotency it implies are one decision:

| Role | Declarations |
| --- | --- |
| Upsert | `http_put_upsert/4` (idempotent), `http_post_upsert/4` and `http_patch_upsert/4` (not idempotent unless stated) |
| Remove | `http_delete_remove/4` (idempotent), `http_post_remove/4` (not idempotent unless stated) |
| Read | `http_get_read/4`, `http_post_read/4` (a read is always safe to repeat) |

They take the operation name, a route relative to the service's address holding `{key}`, or a placeholder such as `{group}` for a part of a composite key, where the instance goes, in the path or the query string, and options. Options: `headers:` (a map sent with the call), `body: :empty` to send no body (the default sends the read model as JSON) and `idempotency:` (`:idempotent` or `:not_idempotent`), which overrides what the verb implies. A read takes no `idempotency:`; asking for one raises `ArgumentError`.

```elixir
alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersApi", fn builder ->
    builder
    |> DefinitionBuilder.http("https://api.example.com")
    |> DefinitionBuilder.with_bearer_token(token)
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_put_upsert("PutCustomer", "/customers/{key}")
    |> DefinitionBuilder.http_delete_remove("DeleteCustomer", "/customers/{key}", body: :empty)
    |> DefinitionBuilder.http_get_read("GetCustomer", "/customers/{key}", body: :empty)
  end)
```

State the idempotency where the verb is not the whole story: a `POST` whose service honors the `Idempotency-Key` header is idempotent, and a `DELETE` that appends to an audit trail is not.

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("OrdersApi", fn builder ->
    builder
    |> DefinitionBuilder.http("https://orders.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_post_upsert("CreateOrder", "/orders/{key}", idempotency: :idempotent)
    |> DefinitionBuilder.http_delete_remove("CancelOrder", "/orders/{key}", idempotency: :not_idempotent)
    |> DefinitionBuilder.http_get_read("GetOrder", "/orders/{key}")
  end)
```

`http_upsert/5`, `http_remove/5` and `http_read/5`, which take the verb as an atom or a string, keep working and follow the same rule: what is not stated follows the verb.

#### Shaping the request and finding the instance

A resource addressed by several values uses a placeholder for each part of the composite key, such as `/groups/{group}/members/{member}`. An operation can also shape its request and say where the instance is in the response:

| Option | Meaning |
| --- | --- |
| `body: :patch` | Send a JSON Patch (RFC 6902) of what differs between the state the service holds and the desired state, over the top level properties, instead of the read model. `body: :merge_patch` sends a JSON Merge Patch (RFC 7386). |
| `rename:` | A map from the property name the service expects to the read model property sent under it. |
| `omit:` | A list of read model properties left out of the body, such as ones the service owns. |
| `values:` | A map of properties with a fixed value added to the body. |
| `secret_headers:` | A map from a header to the name of a [stored secret](secrets.md). The Kernel reads the secret when the request is built, so a credential is neither in the registration nor recorded in an event. The name may hold `{key}` or a placeholder for a part of a composite key, so each instance uses its own secret. |
| `secret_values:` | A map from a body property to the name of a stored secret, the same way. The operation needs a body. |
| `response_path:` | Where in the response the instance is, or the list that holds it, as a dot separated path such as `"items"`. |
| `response_match:` | A map that picks the instance out of that list: the item whose property equals the value, which is text or a placeholder such as `"{member}"`. When no item matches the instance is absent. |

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("Groups", fn builder ->
    builder
    |> DefinitionBuilder.http("https://api.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_patch_upsert("PatchMember", "/groups/{group}/members/{member}",
      body: :patch,
      idempotency: :idempotent,
      rename: %{"display_name" => "DisplayName"},
      omit: ["Id"],
      secret_values: %{"password" => "member-password"},
      secret_headers: %{"X-Api-Key" => "groups-api-key"}
    )
    |> DefinitionBuilder.http_get_read("ListMembers", "/groups/{group}/members",
      response_path: "items",
      response_match: %{"id" => "{member}"}
    )
  end)
```

Store the secrets with `Cratis.Chronicle.Secrets.set/3` **before** you register the service: the Kernel refuses a service whose operation names a secret that is not stored in any scope the event store sees (a name with a placeholder is checked when it is first used). A header or a body property takes either a fixed value or a secret, not both, and gRPC operations declare no secrets.

```elixir
:ok = Cratis.Chronicle.Secrets.set("orders-api-key", api_key)

:ok =
  Cratis.Chronicle.ExternalServices.register("OrdersApi", fn builder ->
    builder
    |> DefinitionBuilder.http("https://orders.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_put_upsert("PutOrder", "/orders/{key}",
      secret_headers: %{"X-Api-Key" => "orders-api-key", "X-Customer-Token" => "customer-{key}-token"},
      secret_values: %{"client_secret" => "orders-client-secret"}
    )
  end)
```

The `:env_values` option, which read an environment variable of the Kernel into the request, is **removed**: the Kernel refuses `{env:NAME}` values. The option raises `ArgumentError` naming `:secret_values` and `:secret_headers` as the replacement; a stored value left over from before fails the write with a clear message until the operation is registered again.

A patch is computed from what differs between the state read back and the desired state, so sending it again changes nothing, which is why the example states it `:idempotent`: a `PATCH` is not idempotent by its verb.

### gRPC operations

`grpc_upsert/6`, `grpc_remove/5` and `grpc_read/4` take the operation name, a unary method as `package.Service/Method`, and the request field the key goes in. A gRPC write **requires** its idempotency, `:idempotent` or `:not_idempotent`, as the argument after the key field: a method has no verb, so there is no default. `grpc_upsert/6` takes an optional last argument, the request field the read model goes in; leave it empty and the read model is the request message. A read states no idempotency.

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersGrpc", fn builder ->
    builder
    |> DefinitionBuilder.grpc("https://customers.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.grpc_upsert("Put", "customers.Customers/Put", "id", :idempotent, "customer")
    |> DefinitionBuilder.grpc_remove("Delete", "customers.Customers/Delete", "id", :idempotent)
    |> DefinitionBuilder.grpc_read("Get", "customers.Customers/Get", "id")
  end)
```

`grpc_upsert/4`, `grpc_upsert/5` with a body field, and `grpc_remove/4`, the forms without an idempotency, still build but are **deprecated**: the operation is then treated as not idempotent, so a sink that uses it cannot be replayed. The compiler warns on `grpc_upsert/4` and `grpc_remove/4`, and the body field form warns when it runs. State the idempotency instead.

Building raises `ArgumentError` before anything is sent when:

- an HTTP operation is declared on a gRPC service, a gRPC operation on an HTTP service, or either on a database service, or `allow_writes/1` is called on a database service;
- an HTTP verb is not one of GET, PUT, POST, PATCH or DELETE, a route has no `{key}` or other placeholder, or is not relative to the service;
- a gRPC method is not `package.Service/Method`, or a name, route or key field is blank;
- an idempotency is neither `:idempotent` nor `:not_idempotent`, a gRPC write does not state one, or a read states one.

Every write carries a stable idempotency key (the mechanism, see [Idempotent operations](#idempotent-operations)) and the correlation id (HTTP headers `Idempotency-Key` and `X-Correlation-Id`, gRPC metadata `idempotency-key` and `x-correlation-id`). The kernel refuses a read model whose service is not registered yet, so declare the service with the `:external_services` start option of `Cratis.Chronicle.Client` (a list of `{name, configure}` using the same `configure` function as `register/3`): the client registers those before the read models. `register/3` is for a service that is added while the application runs. See [External service sinks](/chronicle/sinks/external-service/) for what happens on a write, replay and echo protection.

## Using a named client

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register(
    "CustomersApi",
    fn builder -> Cratis.Chronicle.ExternalServices.DefinitionBuilder.http(builder, "https://api.example.com") end,
    client: :bank_chronicle
  )
```
