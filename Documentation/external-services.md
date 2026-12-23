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

## Using a named client

```elixir
:ok =
  Cratis.Chronicle.ExternalServices.register(
    "CustomersApi",
    fn builder -> Cratis.Chronicle.ExternalServices.DefinitionBuilder.http(builder, "https://api.example.com") end,
    client: :bank_chronicle
  )
```
