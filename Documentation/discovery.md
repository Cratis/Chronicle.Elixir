---
title: Discovery and artifact identity drift
description: See which event types, reactors, reducers and projections Chronicle.Elixir discovered at startup, and catch artifact identities that drifted from the kernel.
---

`Cratis.Chronicle.Client` discovers your event types, reactors, reducers, projections, read models,
constraints, webhooks, event store subscriptions, seeders, migrations, global handlers and
captures at startup — whether through `otp_app:` auto-discovery, loaded-module discovery, or
explicit module lists. This page covers two things that build on that discovery: a report of
what was found, and a check for likely artifact identity drift before registration.

## The discovery report

`Cratis.Chronicle.Client` builds a `%Cratis.Chronicle.Discovery.Report{}` during `init/1`, logs a one-line
summary at `:info` and the full report at `:debug`, and exposes it afterwards:

```elixir
report = Cratis.Chronicle.Client.discovery_report()
Cratis.Chronicle.Discovery.Report.format(report)
```

```text
Chronicle discovery report:
  event types (2): account-opened (gen 1), funds-deposited (gen 1)
  event sources (0)
  reactors (1): notification-reactor
  reducers (1): account-reducer
  projections (0)
  read models (1): account-summary
  constraints (0)
  webhooks (0)
  event store subscriptions (0)
  seeders (0)
  migrations (0)
  global handlers (0)
  captures (0)
```

`Cratis.Chronicle.Artifacts.report/1` builds the same report directly from an OTP application, without
starting a client — `Cratis.Chronicle.Artifacts.discover/1` keeps returning its plain map unchanged, so
existing callers are unaffected:

```elixir
report = Cratis.Chronicle.Artifacts.report(:my_app)
Cratis.Chronicle.Discovery.Report.count_of(report, :reactor)
```

`mix chronicle.discover --otp-app my_app` prints the same report from the command line — see
below.

## Ids are persisted

An artifact without `id:` gets one derived from its module name: event types, read models and
webhooks from the last module segment, and reactors, reducers, projections, seeders and event
store subscriptions from the full module path (see `Cratis.Chronicle.Ids`). Chronicle stores that
id: an event type's id with every event, an observer's id with its observation position, and a
read model's id as its container name. Renaming or moving a module changes a derived id, and
Chronicle treats the artifact as a different one. Pin the id with `id:` before you rename or move
the module (see [Reactors](./reactors.md#pinning-the-id),
[Reducers](./reducers.md#pinning-the-id), [Projections](./projections.md#pinning-the-id)).

`mix chronicle.ids --otp-app my_app` lists every event type, read model, reactor, reducer and
projection with the id it registers under, whether that id is pinned, and the id it would derive.

## Artifact identity drift

Before registering, `Cratis.Chronicle.Client` can compare what it is about to register with what the
kernel already has, and flag three kinds of drift:

- **`:schema_changed_without_generation`** — an event type generation's schema no longer matches
  what the kernel has recorded for it. Comparison is by coarse shape (property names, nesting,
  and type category), so reordering keys or widening `integer` to `number` isn't drift, but an
  added, removed or retyped field is.
- **`:observer_missing_from_code`** — the kernel has a client-owned reactor, reducer, or
  projection/read-model observer on the `event-log` sequence whose id no longer appears in your
  current code. This finding is always `:info`, for every observer type: an event store can be
  shared by several clients, and the observers another client registered are client-owned too,
  so it is evidence only. It is logged at info level and never fails startup under
  `drift_policy: :fail`. Observers on other event sequences are not compared.
- **`:observer_event_types_changed`** — a still-declared observer's handled event types no longer
  match what the kernel has recorded for it.

Control this with the `:drift_policy` client option:

```elixir
{Cratis.Chronicle.Client,
  connection_string: "chronicle://localhost:35000",
  event_store: "my-store",
  otp_app: :my_app,
  drift_policy: :warn}
```

- `:ignore` — skip the check and its kernel calls entirely.
- `:warn` (default) — log any findings and register anyway.
- `:fail` — log findings and refuse to register when a `:warning`-severity finding exists (a
  changed event type schema or a reactor whose handled event types changed). `:info` findings,
  including every `:observer_missing_from_code`, never block registration under any policy. If
  the check itself cannot complete (the kernel is unreachable, an exception, or the 5 second
  deadline passes), `:warn` logs and continues and `:fail` stops — an indeterminate result is
  never treated the same as a clean one. A drift finding under `:fail` is not retried, because
  the same code drifts the same way on every attempt.

The check costs one `AllEventTypes` call, plus one `AllEventTypeGenerations` call for each event
type whose local generation is not the latest the kernel has (a few in parallel). It runs once
per client start; registration retries reuse its result.

:::note[The kernel has its own rule for schema changes]
The kernel validates schemas in `RegisterEventTypes`, independent of `:drift_policy`. Drift ignores
bare `?` format markers. Registration sends them only on Chronicle 19.226.1 or later, as described in
[Events](./events.md#append-optional-fields-as-nil). From 19.268.0, an added text, list, or object field
must be nullable or have an explicit default. The kernel records that default and fills it into older
events. Use a constant, not a computed value such as the current time. The kernel refuses a later
change to the recorded default; use a new generation instead. A server administrator can turn off
additions for an event store. An added number or boolean field needs no default. An added PII or
encrypted field cannot have a non-nil default. A breaking change needs a new generation.

Under `:warn`, a change the kernel accepts is logged and registered. A change it rejects makes registration fail
for the kernel's own reason. `:fail` stops before the kernel is asked, also for an added property.
:::

Read the most recent findings at any time:

```elixir
Cratis.Chronicle.Client.identity_drift()
# => [%Cratis.Chronicle.Discovery.Drift{kind: :reactor, id: "notification-reactor",
#      reason: :observer_missing_from_code, severity: :info}]
```

## `mix chronicle.discover`

Prints the discovery report from the command line, optionally checking it against a running
kernel:

```bash
mix chronicle.discover --otp-app my_app
mix chronicle.discover --otp-app my_app \
  --connection-string "chronicle://localhost:35000" --fail-on-drift
```

- `--otp-app` — **(required)** the OTP application to discover artifacts from.
- `--connection-string` — compare the report with a kernel's event types and observers (event
  store `"default"`, namespace `"Default"` — the same defaults `Cratis.Chronicle.Client` uses).
- `--fail-on-drift` — exit `1` when a `:warning`-severity finding exists; has no effect without
  `--connection-string`.

Exit codes: `0` printed cleanly with no drift (or none requested), `1` drift found with
`--fail-on-drift`, `2` could not run (missing `--otp-app`, or the kernel couldn't be reached).
