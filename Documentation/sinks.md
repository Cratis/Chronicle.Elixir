---
title: Sinks
description: Choose where the Elixir client's projections and reducers store read models, set a default sink per client, and run clients with different sinks.
---

See [Sinks](/chronicle/sinks/) for what a sink is and the storage backends Chronicle ships with. This page covers Elixir-specific configuration: setting the default sink per client, running multiple clients with different sinks, and the `Cratis.Chronicle.Sinks.WellKnownSinkTypes` reference.

## Default sink

Unless configured otherwise, Chronicle writes read models into MongoDB.
You do not need to set anything — the default is correct for most applications.

## Changing the default sink

Pass `:default_sink_type_id` when starting `Cratis.Chronicle.Client`:

```elixir
{Cratis.Chronicle.Client,
  connection_string: "chronicle://chronicle-dev-client:chronicle-dev-secret@localhost:35000",
  event_store: "my-store",
  default_sink_type_id: :sql,
  read_models: [MyApp.ReadModels.Account],
  reducers: [MyApp.Reducers.AccountReducer]}
```

The option accepts an atom from `Cratis.Chronicle.Sinks.WellKnownSinkTypes` or a raw
string identifier for custom sink types. The kernel must be configured with the sink you choose; `:sql` needs a kernel with SQL read model storage, as described in the shared [Sinks](/chronicle/sinks/) page.

| Atom | String | Storage backend |
|---|---|---|
| `:mongodb` | `"MongoDB"` | MongoDB (default) |
| `:sql` | `"SQL"` | SQL database |
| `:in_memory` | `"InMemory"` | In-process memory only |
| `:none` | `"None"` | No sink: the read model is not persisted |
| `:neo4j` | `"Neo4j"` | Neo4j graph; the default for [graph projections](./graph-projections.md) |
| `:in_memory_graph` | `"InMemoryGraph"` | In-process graph memory, for development and tests |

The configured sink applies to the projections and reducers that client registers, with one exception: a read model declared with `passive: true` is registered with the `None` sink, because it is computed on demand rather than stored. There is no other per-read-model sink override. An unknown atom raises `ArgumentError` when the client starts.

## Storing a read model in an external service

A read model can be stored in an external HTTP or gRPC service instead of Chronicle: the service is the storage, nothing is materialized in Chronicle, and the read model is in the shape the service expects. See [External service sinks](/chronicle/sinks/external-service/) for the behavior and [External services](external-services.md#writing-state-to-an-external-service) for declaring the service's operations.

Name the service and its operations with `external_service_sink:` on the read model. The same configuration serves an HTTP and a gRPC service; the operations are declared on the service. Its projection or reducer then writes there, whatever the client's default sink is:

```elixir
defmodule MyApp.ReadModels.Customer do
  use Cratis.Chronicle.ReadModels.ReadModel,
    external_service_sink: [
      service: "CustomersApi",
      upsert: "PutCustomer",
      remove: "DeleteCustomer",
      read: "GetCustomer"
    ]

  schema do
    field :id, :string, default: nil
    field :name, :string, default: nil
  end

  # define/1 or a Projection / Reducer module for this read model, as usual
end
```

| Option | Meaning |
|---|---|
| `:service` | The name of the registered external service. Required. |
| `:upsert` | The operation that stores an instance. Required. |
| `:read` | The operation that reads an instance back, so Chronicle writes only when the state differs. Required. |
| `:remove` | The operation that removes an instance. Without it, removals are refused. |
| `:replay` | Not stated (`:derived`, the default): replay is allowed when every write operation the sink uses is [idempotent](external-services.md#idempotent-operations), otherwise the observer is non-replayable. `:allowed` re-sends with the same idempotency keys and is refused by the kernel when a write operation is not idempotent. `:none` (older name `:disallowed`) makes the observer non-replayable. |
| `:then` | Further services the same state is written to, in order after the first: a list of keyword lists with `:service`, `:upsert`, `:read` and optionally `:remove`. A removal goes in the reverse order, so a resource that depends on another is removed before the one it depends on. Every service needs a read operation and a service can be named once. |

A missing or blank `:service`, `:upsert` or `:read`, an unknown option or a replay other than `:derived`, `:allowed`, `:none` and `:disallowed` raises `ArgumentError` when the read model compiles, and so does combining the sink with `passive: true`. The kernel refuses the registration when the service does not exist, does not allow writes, or lacks the named operation, and refuses a read model that carries compliance markers (`pii`, `encrypted`).

### Replay and idempotency

Replay is a policy of the sink and it can only **narrow** what the operations allow; it never widens it. Whether a write can be repeated is declared on each write operation as [idempotent or not](external-services.md#idempotent-operations): an HTTP operation follows its verb when it says nothing, a gRPC one is not idempotent unless stated. That is separate from the idempotency key every call carries, which is the mechanism, and from the replay policy, which is what the sink then does.

| `:replay` | Write operations | Result |
| --- | --- | --- |
| Not stated (the default) | All idempotent | Replay is allowed |
| Not stated (the default) | Any not idempotent | The observer is not replayable, as with `:none` |
| `:allowed` | All idempotent | Replay is allowed |
| `:allowed` | Any not idempotent | **Refused** when the read model is registered, naming the operation |
| `:none` | Any | The observer is not replayable |

The write operations of every service in `:then` count. The result is always the narrower of the two. Stating `:allowed` is only needed to make the intent explicit, and it is checked:

```elixir
defmodule MyApp.ReadModels.Customer do
  use Cratis.Chronicle.ReadModels.ReadModel,
    external_service_sink: [
      service: "CustomersApi",
      upsert: "PutCustomer",
      remove: "DeleteCustomer",
      read: "GetCustomer",
      replay: :allowed
    ]

  # ...
end
```

The kernel refuses `:allowed` over a write that is not idempotent with the gRPC status `FailedPrecondition` and a message that names the operation and how to fix it: declare the operation idempotent if the service honors the key (or the write is naturally repeatable), or declare replay `:none`. The client keeps retrying a registration the kernel refuses, because a service registered later makes the same registration succeed, so the refusal is logged with the kernel's message at every attempt. To have `Cratis.Chronicle.Client.await_registration/2` return it, limit the attempts with `registration: [max_attempts: 1]`: it returns `{:error, {:failed, %{error: {:register_read_models, %GRPC.RPCError{message: message}}}}}`.

The default changed in the kernel release that brought idempotency: a sink that did not state its replay used to be replayable; it now derives from the operations, so a sink over a `POST` or `PATCH` upsert, or an unstated gRPC write, stops being replayable until its operation is declared idempotent.

`Cratis.Chronicle.Sinks.WellKnownSinkTypes.external_service/0` returns the sink type id `"ExternalService"`. It is not a default sink: `default_sink_type_id: :external_service` raises, because a default has no service to name.

## Multiple clients with different sinks

If your application needs some read models in MongoDB and others in SQL, start
two separate `Cratis.Chronicle.Client` instances with different names and assign the
relevant read models to each. `connection_string` here stands for your connection string:

```elixir
children = [
  Supervisor.child_spec(
    {Cratis.Chronicle.Client,
     name: :mongo_client,
     connection_string: connection_string,
     event_store: "store",
     discover: false,
     default_sink_type_id: :mongodb,
     read_models: [MyApp.ReadModels.AccountSummary]},
    id: :mongo_client
  ),
  Supervisor.child_spec(
    {Cratis.Chronicle.Client,
     name: :sql_client,
     connection_string: connection_string,
     event_store: "store",
     discover: false,
     default_sink_type_id: :sql,
     read_models: [MyApp.ReadModels.AccountReport]},
    id: :sql_client
  )
]

Supervisor.start_link(children, strategy: :one_for_one)
```

Each client needs its own child id through `Supervisor.child_spec/2`: every `Cratis.Chronicle.Client` child spec defaults to the id `Cratis.Chronicle.Client`, and a supervisor refuses two children with the same id. `discover: false` keeps each client from also discovering, and registering, the other client's read models; list each client's event types, reducers and other artifacts explicitly instead.

Pass `:client` when querying to target the right instance:

```elixir
{:ok, summary} = Cratis.Chronicle.ReadModels.get(MyApp.ReadModels.AccountSummary, id, client: :mongo_client)
{:ok, report} = Cratis.Chronicle.ReadModels.get(MyApp.ReadModels.AccountReport, id, client: :sql_client)
```

## Reference — `Cratis.Chronicle.Sinks.WellKnownSinkTypes`

| Function | Returns |
|---|---|
| `WellKnownSinkTypes.mongodb/0` | `"MongoDB"` |
| `WellKnownSinkTypes.sql/0` | `"SQL"` |
| `WellKnownSinkTypes.in_memory/0` | `"InMemory"` |
| `WellKnownSinkTypes.none/0` | `"None"` |
| `WellKnownSinkTypes.external_service/0` | `"ExternalService"` |
| `WellKnownSinkTypes.resolve/1` | Resolves an atom or passthrough string |

`resolve/1` is used internally by `Cratis.Chronicle.Client` to normalize the
`:default_sink_type_id` option. You rarely need to call it directly, but it is
useful when building custom tooling or test helpers:

```elixir
alias Cratis.Chronicle.Sinks.WellKnownSinkTypes

WellKnownSinkTypes.resolve(:mongodb)    # => "MongoDB"
WellKnownSinkTypes.resolve(:sql)        # => "SQL"
WellKnownSinkTypes.resolve("Custom")    # => "Custom"
```
