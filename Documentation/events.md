---
sharedTopicBridge: true
---

# Events

Events and event logs are shared Chronicle topics. Use the shared docs for event modeling, event types, appending, querying, and evolution.

- [Events and event logs](/chronicle/events/)
- [Event concept](/chronicle/concepts/event/)
- [Appending events](/chronicle/events/appending/)
- [Event evolution](/chronicle/understanding-event-evolution/)
- [Elixir client setup](./get-started.md)

## Event type options

```elixir
use Cratis.Chronicle.Events.EventType,
  id: "customer-registered",
  generation: 1,
  subject: :customer_id,        # the field naming the data subject (see below)
  tags: ["billing"],            # tags every append of this event carries
  tombstone: true,              # the last event of an event source's life
  public: true,                 # visible to other event stores' subscriptions
  compensation_for: MyApp.Events.CustomerRegisteredInError
```

`id:` is optional. Without it the id is derived from the last module segment, kebab-case by
default: `MyApp.Events.CustomerRegistered` becomes `"customer-registered"` (see
`Cratis.Chronicle.Ids`). The id is stored with every event, so pin it with `id:` before you rename
the module.

`subject:` resolves the data subject of an append from the event itself, so the right erasure key
protects the PII even when the person is not the event source. An explicit `subject:` option on the
append wins; without either, the kernel uses the event source id. `tombstone`, `public` and
`compensation_for` mirror .NET's `[Tombstone]`, `[Public]` and `[CompensationFor<T>]`.

`public:` makes the event type visible to other event stores through event store subscriptions;
it does not change who can append to or read from this event store directly.

## A previous generation: `generation_for:`

A module that represents an **older** generation of an existing event type declares
`generation_for:` instead of its own `:id`. The event type id is resolved from the target module,
so the two generations can never drift apart by a hand-typed, mismatched id string:

```elixir
defmodule MyApp.Events.CustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "customer-registered", generation: 2
  schema do
    field :customer_id, :string
    field :full_name, :string
  end
end

defmodule MyApp.Events.CustomerRegisteredV1 do
  use Cratis.Chronicle.Events.EventType, generation_for: MyApp.Events.CustomerRegistered, generation: 1
  schema do
    field :customer_id, :string
    field :owner_name, :string
  end
end
```

`generation_for:` requires an explicit `generation:` (the generation this module represents) and
cannot be combined with `:id` - a module is either the current event type or a previous generation
of one, not both. See [Migrations](./migrations.md) for bridging generations with a
`Cratis.Chronicle.Events.Migration`.

### Append optional fields as nil

On Chronicle 19.226.1 or later, registration adds a bare `?` format marker to unformatted text,
list, object, and date/time fields with a `nil` default. Elixir declares dates and times as plain
text on the wire. From Chronicle 19.268.0, the kernel preserves an explicit `nil` for marked fields
instead of refusing it as it would for an unmarked field. Omitting the field is unchanged. Once
recorded, the marker remains even if you roll the client back. On older kernels or when the client
cannot determine the kernel version, registration sends no marker.

In the Chronicle 19.269.0 test, two event sources could append `nil` to a unique text field, but a
second source could not append the same non-null text. A typed .NET reader with a non-nullable
`string` on a positional record read the stored nulls as `null` without an error; that reader
must check for `null` even though the property is declared non-nullable. This check did not
register the .NET type.

An explicit `nil` for an integer or boolean field is still refused; making either nullable requires
a new generation. UUIDs, enums, and fields with an existing format do not get the marker. Elixir
struct defaults remain local and are not published at registration. See [Discovery](./discovery.md)
for how the drift policy handles added fields.

The registration matrix on Chronicle 19.269.0 used matching camelCase property names and .NET
event generation validation enabled. The tested .NET types with non-nullable `string` or
`IEnumerable<string>` init properties registered with Elixir in either order, with or without the
marker. The tested nullable counterparts and positional records with `required` fields were
refused in either order, with or without the marker. The matrix does not establish compatibility
for other property types or record shapes.

## Validation errors

A few event type and migration mistakes are checked before the client connects. The client logs
the full error and continues by default; set `strict_validation: true` on `Cratis.Chronicle.Client` to
raise instead, so a bad set fails immediately rather than being retried by the registration
coordinator. `Cratis.Chronicle.Events.EventTypes.validate/2` returns `:ok | {:error, exception}` and
`validate!/2` raises:

- `Cratis.Chronicle.Events.MultipleEventTypesWithSameIdFound` - two modules represent the same
  generation of the same event type id. Each generation must be represented by exactly one
  module.
- `Cratis.Chronicle.Events.MultipleMigratorsForSameEventTypeGeneration` - more than one
  `Cratis.Chronicle.Events.Migration` module bridges the same pair of generations for an event type.
  Exactly one migrator may bridge a pair of generations.
- `ArgumentError` - a migration's `:from` and `:to`
  resolve to different event type ids. Mark the previous generation with `generation_for:`
  instead of giving it a separate `:id`.
- `Cratis.Chronicle.Events.EventTypeGenerationForCannotBeCombinedWithEventType` - a module gives both
  `:id` and `:generation_for`.
- `Cratis.Chronicle.Events.EventTypeGenerationReferencesNonEventType` - `generation_for:` names a module
  that doesn't `use Cratis.Chronicle.Events.EventType`.

## Maps and nested structs

Event payloads are written with camelCase field names at every depth, and the schema is generated
the same way, so a nested struct's `series_name` arrives as `seriesName`. A plain map field
(`field :parameters, :map`) is an object whose keys are *data* and are never transformed. Declare
each field with its type in the `schema` block, including nested structs (`field :address,
MyApp.Address`) and lists of them (`field :addresses, {:list, MyApp.Address}`). See
`Cratis.Chronicle.Schema` and `Cratis.Chronicle.Serialization`.
