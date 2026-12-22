---
title: Chronicle Elixir client
description: The cratis_chronicle Hex package, its requirements and known limitations, and where to find Elixir setup and API details.
---

`cratis_chronicle` is the Elixir client for Chronicle. You declare events, read models, reactors, reducers and seeders as modules with `use` macros, start `Cratis.Chronicle.Client` in your supervision tree, and append and query with plain functions that return `:ok`, `{:ok, value}` or `{:error, reason}`.

Shared Chronicle concepts and workflows live in the main Chronicle docs and show an Elixir tab where the code differs by client. This section covers what is specific to Elixir: Mix setup, supervision, connections, process-scoped context, and Elixir-only APIs.

**New here?** Start with [Get started](get-started.md). It takes you from `mix new` to a projected read model in a few minutes.

## Requirements and compatibility

| Requirement | Details |
|---|---|
| Package | [`cratis_chronicle`](https://hex.pm/packages/cratis_chronicle) on Hex. |
| Elixir | 1.18 or later. CI uses Elixir 1.19.5 on Erlang/OTP 28.5. |
| Dependencies | `grpc ~> 1.1`, Mint 1.11 or later, `opentelemetry_api ~> 1.4`, and `cratis_chronicle_contracts` 19.268.1 or later in the 19.x series. |
| Kernel | A kernel whose gRPC contracts match the `cratis_chronicle_contracts` version in your `mix.lock`. A mismatch returns `{:error, {:incompatible_server, ...}}`; see [Get started](get-started.md#troubleshooting). |
| API reference | [HexDocs](https://hexdocs.pm/cratis_chronicle) |

## Known limitations

See [Limits and gaps](limits-and-gaps.md) for the kernel limits, the consistency guarantees and what the Elixir client does not do yet.


- The client doesn't validate the kernel's TLS certificate unless you set `skipTlsValidation=false`. See [Connection strings](connections/connection-strings.md#tls).
- Version 3.5.0 had defects in read model mappings, reducer registration, constraint registration, seeding, read model paging, and sequence number lookups. Upgrade to 3.5.1 or later.

## Shared Chronicle topics

- [Get started](/chronicle/get-started/)
- [Events and event logs](/chronicle/events/)
- [Appending events](/chronicle/events/appending/)
- [Read models](/chronicle/read-models/)
- [Projections](/chronicle/projections/)
- [Reactors](/chronicle/reactors/)
- [Reducers](/chronicle/reducers/)
- [Constraints](/chronicle/constraints/)
- [Event seeding](/chronicle/event-seeding/)
- [Compliance](/chronicle/compliance/)
- [Transactions and unit of work](/chronicle/events/transactions/)
- [Event evolution](/chronicle/understanding-event-evolution/)

## Elixir-specific pages

- [Get started](get-started.md): install the client, connect to a development kernel, append an event and read a read model
- [Connections](connections/index.md): connection strings, credentials, TLS, and how the client recovers from dropped connections
- [Context management](context.md): process-scoped correlation ids, identities, and causation chains
- [Concepts](concepts.md): strongly typed values and PII classification with `Cratis.Chronicle.Concept`
- [Graph projections](graph-projections.md): projecting events onto nodes and edges of a property graph
- [Seeding](seeding.md): seeders and when seed data is appended
- [Sinks](sinks.md): choosing where read models are stored, and running several clients
- [Event store discovery](event-stores.md): listing event stores and namespaces
- [Event store subscriptions](event-store-subscriptions.md): importing events between event stores
- [Rehearsals and branches](rehearsals-and-branches.md): working in a rehearsal or a branch, leases, merging, and reactors in a branch
- [Jobs](jobs.md): inspecting and controlling Chronicle jobs
- [Webhooks](webhooks.md): registering webhooks from Elixir
- [External services](external-services.md): registering HTTP and database external services
- [Failed partitions](failed-partitions.md): inspecting observers whose partitions have failed
- [Observers](observers.md): listing observers and removing one whose declaring code is gone
- [Captures](captures.md): declaring captures that turn external input into events
- [Dynamic Consistency Boundary](dynamic-consistency-boundary.md): decision reads that guard a unit of work against concurrent appends
- [Behavior patterns](patterns.md): asking what a scope usually does at a given moment
- [Discovery and identity drift](discovery.md): the discovery report, identity drift policies and `mix chronicle.discover`
- [Observability](observability.md): OpenTelemetry spans, `:telemetry` events and trace propagation
- [Testing](testing.md): the in-memory kernel, assertions and isolated integration helpers
