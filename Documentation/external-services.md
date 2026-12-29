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
- `with_header/3` adds or replaces an HTTP header sent with every request.
- `allow_writes/1`, `http_upsert/5`, `http_remove/5`, `http_read/5`, `grpc_upsert/5`, `grpc_remove/4` and `grpc_read/4` declare the [write operations](#writing-state-to-an-external-service) of an HTTP or gRPC service.
- `with_option/3` adds a provider-specific option to a database endpoint's connection configuration.

The authentication setters in this catalog are alternatives, not a cumulative pipeline to run.
Choose basic, bearer or OAuth; a later authentication setter replaces the earlier choice.

```elixir
builder
|> DefinitionBuilder.http("https://api.example.com")
|> DefinitionBuilder.with_basic_auth("user", "password")
|> DefinitionBuilder.with_bearer_token("token")
|> DefinitionBuilder.with_oauth("https://login.example.com", "client-id", "client-secret", "api.read")
|> DefinitionBuilder.with_header("x-tenant", "acme")
```

## Writing state to an external service

A service can also be the storage of a read model: Chronicle writes the read model's state to it and nothing is materialized in Chronicle. Declare the write operations on the service, allow writes, and name the service and operations in a read model's [external service sink](sinks.md#storing-a-read-model-in-an-external-service). HTTP and gRPC services have separate operation shapes; a service takes only the shape of its own endpoint kind.

Writes are off until you call `allow_writes/1`: the permission is per service.

### HTTP operations

`http_upsert/5`, `http_remove/5` and `http_read/5` take the operation name, an HTTP verb (an atom or a string), and a route relative to the service's address holding `{key}`, or a placeholder such as `{group}` for a part of a composite key, where the instance goes, in the path or the query string. Options: `headers:` (a map sent with the call) and `body: :empty` to send no body (the default sends the read model as JSON).

```elixir
alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersApi", fn builder ->
    builder
    |> DefinitionBuilder.http("https://api.example.com")
    |> DefinitionBuilder.with_bearer_token(token)
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_upsert("PutCustomer", :put, "/customers/{key}")
    |> DefinitionBuilder.http_remove("DeleteCustomer", :delete, "/customers/{key}", body: :empty)
    |> DefinitionBuilder.http_read("GetCustomer", :get, "/customers/{key}", body: :empty)
  end)
```

#### Shaping the request and finding the instance

A resource addressed by several values uses a placeholder for each part of the composite key, such as `/groups/{group}/members/{member}`. An operation can also shape its request and say where the instance is in the response:

| Option | Meaning |
| --- | --- |
| `body: :patch` | Send a JSON Patch (RFC 6902) of what differs between the state the service holds and the desired state, over the top level properties, instead of the read model. `body: :merge_patch` sends a JSON Merge Patch (RFC 7386). |
| `rename:` | A map from the property name the service expects to the read model property sent under it. |
| `omit:` | A list of read model properties left out of the body, such as ones the service owns. |
| `values:` | A map of properties with a fixed value added to the body. |
| `env_values:` | A map from a property to the name of an environment variable of the Chronicle server. The kernel reads the value when the request is built, so a secret is neither stored in the registration nor recorded in an event. |
| `response_path:` | Where in the response the instance is, or the list that holds it, as a dot separated path such as `"items"`. |
| `response_match:` | A map that picks the instance out of that list: the item whose property equals the value, which is text or a placeholder such as `"{member}"`. When no item matches the instance is absent. |

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("Groups", fn builder ->
    builder
    |> DefinitionBuilder.http("https://api.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.http_upsert("PatchMember", :patch, "/groups/{group}/members/{member}",
      body: :patch,
      rename: %{"display_name" => "DisplayName"},
      omit: ["Id"],
      env_values: %{"password" => "MEMBER_PASSWORD"}
    )
    |> DefinitionBuilder.http_read("ListMembers", :get, "/groups/{group}/members",
      response_path: "items",
      response_match: %{"id" => "{member}"}
    )
  end)
```

### gRPC operations

`grpc_upsert/5`, `grpc_remove/4` and `grpc_read/4` take the operation name, a unary method as `package.Service/Method`, and the request field the key goes in. `grpc_upsert/5` takes an optional last argument, the request field the read model goes in; leave it empty and the read model is the request message.

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register("CustomersGrpc", fn builder ->
    builder
    |> DefinitionBuilder.grpc("https://customers.example.com")
    |> DefinitionBuilder.allow_writes()
    |> DefinitionBuilder.grpc_upsert("Put", "customers.Customers/Put", "id", "customer")
    |> DefinitionBuilder.grpc_remove("Delete", "customers.Customers/Delete", "id")
    |> DefinitionBuilder.grpc_read("Get", "customers.Customers/Get", "id")
  end)
```

Building raises `ArgumentError` before anything is sent when:

- an HTTP operation is declared on a gRPC service, a gRPC operation on an HTTP service, or either on a database service, or `allow_writes/1` is called on a database service;
- an HTTP verb is not one of GET, PUT, POST, PATCH or DELETE, a route has no `{key}` or other placeholder, or is not relative to the service;
- a gRPC method is not `package.Service/Method`, or a name, route or key field is blank.

Every write carries a stable idempotency key and the correlation id (HTTP headers `Idempotency-Key` and `X-Correlation-Id`, gRPC metadata `idempotency-key` and `x-correlation-id`). The kernel refuses a read model whose service is not registered yet, so declare the service with the `:external_services` start option of `Cratis.Chronicle.Client` (a list of `{name, configure}` using the same `configure` function as `register/3`): the client registers those before the read models. `register/3` is for a service that is added while the application runs. See [External service sinks](/chronicle/sinks/external-service/) for what happens on a write, replay and echo protection.

## Using a named client

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register(
    "CustomersApi",
    fn builder -> Cratis.Chronicle.ExternalServices.DefinitionBuilder.http(builder, "https://api.example.com") end,
    client: :bank_chronicle
  )
```
