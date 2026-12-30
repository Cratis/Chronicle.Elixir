---
title: Captures
description: Define Chronicle captures with the Elixir DSL, then register, start, stop, delete, list and validate them through the Cratis.Chronicle.Captures API.
---

`Cratis.Chronicle.Captures.Capture` provides a DSL for defining Chronicle captures, and `Cratis.Chronicle.Captures` provides an idiomatic Elixir API for registering, starting, stopping, deleting, listing, and validating them.

Captures turn data that arrives from outside the event log — an external API, an inbound webhook, or another event store's public events — into events appended to this event store. The DSL compiles at build time to Capture Declaration Language (CDL) text, the same text the kernel's Workbench and `SaveCapture` accept. See the Chronicle documentation's Capture Declaration Language reference for the full grammar.

:::caution[The capturing engine runs a subset of the language]
As of Chronicle 19.6, the kernel's capturing engine reads only `api` and `events` sources, and runs only root-level `append` rules — `map`, `nested`, and `children` compile and validate, but are not applied at runtime.
:::

## Defining a capture

```elixir
defmodule MyApp.Captures.InvoiceCapture do
  use Cratis.Chronicle.Captures.Capture, name: "InvoiceCapture"

  api_source("InvoicingApi", route: "/invoices", poll: "10m")

  key("id")

  append MyApp.Events.InvoiceStatusChanged, when: "status" do
    set(:status, "$.status")
  end
end
```

- `use Cratis.Chronicle.Captures.Capture` registers `:name` (defaults to the module's last segment) and `:id` (defaults to a deterministic UUIDv5 derived from the module's full name, so re-registering the same module updates the same kernel-side capture rather than creating a new one every deploy). Pass `start: true` to have `Cratis.Chronicle.Captures.Registrar` start the capture once it has been saved.
- Exactly one source is required: `api_source/1,2` (polls a named [External Service](external-services.md)), `webhook_source/1` (an inbound webhook path), or `events_source/1` (captures from another event store's public events, given as a list of registered `Cratis.Chronicle.Events.EventType` modules).
- On a **gRPC** external service, `route:` is the method to call, `"package.Service/Method"`, and each response message is read as JSON with the property names the fields have in the `.proto` file (a response whose only field is a repeated message is a page of items). The kernel finds the method through the server's reflection, or in the descriptor set you registered with the service when the server has none; see [External services](external-services.md).
- An HTTP API that wraps its list in an envelope, or serves it a page at a time, adds `response:`, `paging:` and `pages:` to `api_source` (see [Wrapped lists and paging](#wrapped-lists-and-paging)).
- `key/1` names the property path used to identify and diff a captured item. For an events source, use `"$eventSourceId"`.
- `append/2,3` declares an event to append when its `when:` condition matches; `set/2` inside its block maps a target field of the event's struct from a source expression (`"$.path"` for the current payload, `"$context.<property>"` for the capture or event context).

:::note[An append names the event type by its id]
`append <EventType>` takes the event type's registered id as written, so a kebab-case id works as well as a PascalCase one:

```elixir
use Cratis.Chronicle.Events.EventType, id: "InvoiceStatusChanged"
use Cratis.Chronicle.Events.EventType, id: "invoice-status-changed"
```

An id is valid when it starts with a letter and has only letters, digits, underscores and single hyphens between words. `append/2,3` raises `ArgumentError` at compile time for any other id, rather than letting the capture fail validation on the kernel. Kernels before Chronicle 19.230.3 only accept ids that start with an uppercase letter.
:::

## Wrapped lists and paging

```elixir
api_source("InvoicingApi",
  route: "/invoices",
  poll: "10m",
  response: "data.items",
  paging: {:token, "meta.cursor", "after"},
  pages: 20
)
```

- `response:` is the dot-separated path to the list (or a single instance) in each response. Without it the response itself is the list.
- `paging:` says how the next page is found: `{:url, path}` (the next page's URL at a path in the response, absolute on the service's origin or relative to it), `{:token, path, parameter}` (a next-page token at a path, sent as a query parameter) or `:link` (the `rel="next"` target of the `Link` header). The declaration text (`"url paging.next"`) is accepted too. Chronicle stops when there is no next page.
- `pages:` is the most pages to follow, at most the Kernel's `Captures:MaximumPages`. Reaching it with pages remaining fails the poll instead of reading a truncated list. It needs `paging:`.

They render to the `response`, `paging` and `pages` source properties of the declaration and are for HTTP external services. A malformed value raises `ArgumentError` when the module compiles. See [Wrapped lists and paging](/chronicle/external-services/#wrapped-lists-and-paging) for how each style behaves.

## `when:` conditions

```elixir
append MyApp.Events.CustomerChanged, when: "firstName" do
  set(:first_name, "$.firstName")
end

append MyApp.Events.CustomerChanged, when: {:any, ["firstName", "lastName"]} do
  set(:first_name, "$.firstName")
end

append MyApp.Events.CustomerActivated, when: {:transition, "status", "inactive", "active"} do
  set(:status, "$.status")
end

append MyApp.Events.ItemAdded, when: :added do
  set(:line_number, "$.lineNumber")
end
```

- a string — fires when that property changes
- `{:any, [...]}` / `{:all, [...]}` — an "or"/"and" of several properties
- `{:transition, property, from, to}` — fires when a property moves between two specific values
- `:added` / `:removed` — fires when the item is first seen or disappears
- `{:expression, "template"}` — a raw CDL expression

## Map operations

```elixir
map do
  rename(:full_name, :fornavn)
  template(:greeting, "Hello, ${fornavn}")
  translate(:status, :status, [{"aktiv", "active"}, {"inaktiv", "inactive"}])
  split(:full_name, by: ",", into: [:first_name, :last_name])
end
```

## Nested and children scopes

```elixir
nested :billing_address do
  map do
    rename(:street, :"fakturaAdresse.gate")
  end

  append MyApp.Events.BillingAddressChanged, when: "street" do
    set(:street, "$.street")
  end
end

children :line_items, identified_by: :line_number do
  append MyApp.Events.ItemAdded, when: :added do
    set(:line_number, "$.lineNumber")
  end
end
```

## Registering a capture

Register a capture module explicitly with `Cratis.Chronicle.Client`:

```elixir
{Cratis.Chronicle.Client,
  connection_string: "chronicle://localhost:35000",
  event_store: "my-store",
  captures: [MyApp.Captures.InvoiceCapture]}
```

Or rely on `otp_app:` auto-discovery — modules that export `__chronicle_capture__/1` are discovered automatically, the same way reactors, reducers, and webhooks are. Either way, `Cratis.Chronicle.Captures.Registrar` saves every discoverable capture once the client's connection reaches the `:registered` phase, and re-registers on every reconnect:

- It is idempotent: it compares the compiled declaration against what `Cratis.Chronicle.Captures.list/1` reports and skips a capture whose declaration already matches.
- The kernel refuses to save a started capture, so when a `:started` capture's declaration changed, it warns, stops the capture, saves the new declaration and starts it again if the module declares `start: true`.
- It starts a capture only when it declares `start: true`.

## Managing a capture directly

```elixir
{:ok, capture} = Cratis.Chronicle.Captures.register(MyApp.Captures.InvoiceCapture)
:ok = Cratis.Chronicle.Captures.start(MyApp.Captures.InvoiceCapture)
{:ok, captures} = Cratis.Chronicle.Captures.list()
{:ok, messages} = Cratis.Chronicle.Captures.validate(MyApp.Captures.InvoiceCapture)
{:ok, events} = Cratis.Chronicle.Captures.captured_events("InvoiceCapture")
:ok = Cratis.Chronicle.Captures.stop(MyApp.Captures.InvoiceCapture)
:ok = Cratis.Chronicle.Captures.delete(MyApp.Captures.InvoiceCapture)
```

Every function also accepts a raw capture id (a GUID string) instead of a module for `start/2`, `stop/2`, and `delete/2`, and raw CDL text instead of a module for `validate/2` — useful for validating a declaration before it is ever saved.

## Introspection

```elixir
MyApp.Captures.InvoiceCapture.__chronicle_capture__(:id)
MyApp.Captures.InvoiceCapture.__chronicle_capture__(:name)
MyApp.Captures.InvoiceCapture.__chronicle_capture__(:declaration)
MyApp.Captures.InvoiceCapture.__chronicle_capture__(:start?)
```
