---
sharedTopicBridge: true
---

# Projections

Projections are shared Chronicle read-model behavior. Use the shared docs for projection styles, model-bound projections, declarative projections, and client-tabbed examples.

- [Projections](/chronicle/projections/)
- [Choosing a read model style](/chronicle/projections/choosing-a-read-model-style/)
- [Model-bound projections](/chronicle/projections/model-bound/)
- [Declarative projections](/chronicle/projections/declarative/)
- [Graph projections](./graph-projections.md) - project events onto nodes and edges
- [Elixir client setup](./get-started.md)

## Declaring the projection on the read model

The fluent `define/1` pipeline is one way to say how events project into a read model. The other is
the counterpart of the .NET model-bound attributes: the **type** says which events create, update
or remove it (`from_event`, `removed_with_event`), and each **field** says where its value comes
from (`set_from:`, `set_value:`, `set_from_context:`, `add_from:`, `count:`, `clear_with:`,
`from_every:`, `join:`, `children_from:`, ...). AutoMap still copies same-named properties.

```elixir
defmodule MyApp.ReadModels.OrderLedger do
  use Cratis.Chronicle.ReadModels.ReadModel

  from_event MyApp.Events.OrderPlaced
  removed_with_event MyApp.Events.OrderCancelled

  schema do
    field :id, :string, set_from_event_source_id: MyApp.Events.OrderPlaced
    field :reference, :string, set_from: {MyApp.Events.OrderPlaced, set_once: true}
    field :placed_at, :datetime, set_from_context: {MyApp.Events.OrderPlaced, :occurred}
    field :status, :string, set_value: {MyApp.Events.OrderPlaced, "open"}
    field :times_held, :integer, count: MyApp.Events.OrderHeld
  end
end
```

Both forms can be used on one read model: `define/1` starts from what the declarations say and adds
to it, and an event that both map gets both mappings. Use the declarations when a field says where
it comes from in one line, and the pipeline for what they do not cover: dictionary entries keyed by
event data, a composite key on the root, keys from the event context, `from_all`, initial values
and a container name. Those are not attributes in .NET either.

The tables of every declaration and its .NET counterpart are on `Cratis.Chronicle.ReadModels.ReadModel`;
the field options are listed on `Cratis.Chronicle.Schema.Mappings`.

A field that is set once (`set_once: true`) or cleared (`clear_with:`) starts without a value
unless it has a `default:`, because the kernel only sets a once-field while it has none.

### Child collections on the field

A `{:list, Child}` field with `children_from:` is a child collection, and `removed_with:` on the same
field removes a child. The child type is a `use Cratis.Chronicle.Schema` module that can carry its own
`from_event` and field options for the events of its collection. The collection is identified by
`identified_by:`, else the property named like `key:`, else `:id`.

```elixir
field :items, {:list, MyApp.ReadModels.BasketItem},
  children_from: {MyApp.Events.ItemAdded, key: :item_id, parent_key: :basket_id},
  removed_with: {MyApp.Events.ItemRemoved, key: :item_id, parent_key: :basket_id}
```

## Child collections

`children/4` declares a list on the parent that grows, changes and shrinks with events. Mirrors
the .NET `[ChildrenFrom<T>]`. It works in the `define/1` of a
`use Cratis.Chronicle.ReadModels.ReadModel` and a `use Cratis.Chronicle.Projections.Projection`
module:

```elixir
defmodule MyApp.ReadModels.Basket do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :basket_id, :string
    field :items, {:list, MyApp.ReadModels.BasketItem}
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.BasketCreated, set: [basket_id: :event_source_id])
    |> children(:items, [identified_by: :item_id], fn items ->
      items
      |> from(MyApp.Events.ItemAdded,
        key: :item_id,
        parent_key: :event_source_id,
        set: [item_id: :item_id, name: :name, quantity: :quantity]
      )
      |> from(MyApp.Events.QuantityIncreased,
        key: :item_id,
        parent_key: :event_source_id,
        add: [quantity: :amount]
      )
      |> removed_with(MyApp.Events.ItemRemoved, key: :item_id, parent_key: :event_source_id)
    end)
  end
end
```

`identified_by` names the property that identifies a child. The function receives an empty child
definition and returns it; in it `from/3`, `join/3`, `removed_with/3`, `removed_with_join/3`,
`clear_with/4`, `from_every/2` and a nested `children/4` take the options they take on the read
model. `key` identifies the child an event applies to and
`parent_key` the parent it belongs to.

:::caution[Give nested children identifiers that are unique across read models]
In a nested `children/4`, `parent_key` names a child of the collection one level up, not the
root. The kernel finds that child by its identifier across every instance of the read model.
If two instances both have an entry `"e-1"`, a note for `"e-1"` can land in the wrong one.
Use globally unique identifiers, such as UUIDs, for child collections that have children of
their own.
:::

A collection that only ever grows from a single event can use the one-line `children/3`:

```elixir
projection
|> children(:entries,
  from: MyApp.Events.EntryAdded,
  identified_by: :entry_id,
  key: :entry_id,
  set: [entry_id: :entry_id, name: :name]
)
```

Unlike a root `join/3`, a join inside a child collection does not require `:on` — it defaults to
the collection's `identified_by`, since a child is always joined by its own identifying property.
An explicit `:on` that disagrees with `identified_by` is accepted but produces a compile-time
warning rather than an error.

`removed_with_join/3` removes a child when a secondary event — from a different event source —
matches it by a property instead of by the collection's own key:

```elixir
entries
|> removed_with_join(MyApp.Events.EntryArchivedElsewhere, key: :archived_entry_id)
```

Use `clear: [:field]` in a mapping, or `clear_with(event, [:field])`, to set a scalar
back to no value. The target field must default to `nil` (`default: nil` on its `field`): a field whose default is
a concrete value (such as `""`) is not nullable to the kernel, and clearing it writes the type default back
instead of no value.

### Ordering new children

New children are appended by default. `prepend: true` inserts each new child first, and
`order_by` inserts it in order of a child property — `order_by: :priority` (ascending),
`order_by: [asc: :priority]` or `order_by: [desc: :priority]`:

```elixir
projection
|> children(:tasks, [identified_by: :task_id, order_by: [desc: :priority]], fn tasks ->
  tasks
  |> from(MyApp.Events.TaskAdded, key: :task_id)
end)
```

Ordering only places new children: updating a child never moves it. Use one of `prepend` and
`order_by` per collection; both, or a malformed `order_by`, is a compile-time error. Children
ordering needs Chronicle 19.150.0 or later.

A few mistakes are caught when the module compiles rather than at registration: a `children/4`
collection without `:identified_by`, a root `join/3` without `:on`, the same target property
assigned twice by one event's mapping, and a `from/3` or `join/3` target or `children/4` name that
is not a field of the read model's schema.

## Dictionary entries keyed by the event

A map field can hold one entry per value an event carries. A key source names where the key comes
from: `{:event_content, :sku}` (an atom is sent camelCase, so it matches the event's wire name; a
string such as `"customer.id"` is used as written and is case-sensitive), `{:event_context, :type}`
or `{:caused_by, :subject | :name | :user_name}`.

```elixir
projection
|> from(MyApp.Events.PriceSet, set: [prices: {:entry, {:event_content, :sku}, :price}])
|> from(MyApp.Events.PriceWithdrawn, remove: [prices: {:event_content, :sku}])
|> from(MyApp.Events.ItemSold,
  add: [units: {:entry, {:event_content, :sku}, :quantity}],
  count: [sales_by_user: {:caused_by, :subject}]
)
```

`:set`, `:set_once`, `:add` and `:subtract` take `{:entry, key_source, expression}`; `:count`,
`:increment`, `:decrement` and `:remove` take the key source itself. The kernel checks at
registration that an event content key exists on the event.

## Setting a value only once

`set_once:` sets a field, or a dictionary entry, only while it has no value yet, so the first
event wins and later ones leave it alone:

```elixir
projection
|> from(MyApp.Events.DocumentRevised,
  set_once: [original_title: :title, created_by: {:caused_by, :subject}, created: :occurred],
  set: [title: :title]
)
```

## Projection or reducer

Keeping the first value an event supplies, adding and removing dictionary entries keyed by an event
value, and keeping children newest first or sorted are projection operations. None of them alone is
a reason to write a reducer: reach for a [reducer](./reducers.md) when the next state depends on
logic a declaration cannot express. These operations need Chronicle 19.150.0 or later.

## Pinning the id

`use Cratis.Chronicle.Projections.Projection` derives a declarative projection's id from its full
module path: `MyApp.Projections.AccountSummary` becomes `"my-app-projections-account-summary"`.
Renaming or moving the module then changes that id, and Chronicle treats it as a *different*
projection: its observation position resets and it rebuilds its read model. Pin the id explicitly so
the module can be renamed or moved freely:

```elixir
use Cratis.Chronicle.Projections.Projection, id: "account-summary", model: MyApp.ReadModels.AccountSummary
```

A model-bound read model derives its id from the last segment of its module name, and that id is
also the name of its container in the sink, so renaming the read model module starts a new,
empty container that is rebuilt from the beginning of the log.
Pin it with `use Cratis.Chronicle.ReadModels.ReadModel, id: "..."`.
`mix chronicle.ids --otp-app my_app` lists each projection's and read model's id and whether it is
pinned. See [Discovery and artifact identity drift](./discovery.md).

## Ad-hoc querying with `Cratis.Chronicle.Projections`

`Cratis.Chronicle.Projections.query/2` sends a Projection Declaration Language (PDL) string straight to
the kernel and returns the projected entries, without registering a permanent projection or
defining a read model module:

```elixir
{:ok, result} =
  Cratis.Chronicle.Projections.query("""
  projection OrderSummary
    from OrderPlaced
  """)

result.instances      # decoded as plain maps unless :read_model is given
```

Pass `:read_model` to decode each entry as a struct instead. A declaration with syntax or type
errors returns `{:error, {:invalid_declaration, [%{message:, line:, column:}]}}`. See the shared
[Ad-hoc Querying](/chronicle/projections/projection-declaration-language/adhoc-querying/) page for
the full picture — Elixir now joins C# in supporting this.

`Cratis.Chronicle.Projections.preview/2` runs an already-registered projection's own declaration the same
way, looked up by read model module or projection identifier.

## Waiting for a projection

`Cratis.Chronicle.Projections.wait_for/3` polls until a projection has handled a given event sequence
number, or returns `{:error, :timeout}`:

```elixir
{:ok, %{sequence_number: sequence}} =
  Cratis.Chronicle.EventSequences.EventLog.append_with_result(account_id, event)

:ok = Cratis.Chronicle.Projections.wait_for(MyApp.ReadModels.Account, sequence)
```

## Event context values

`:occurred` maps to the event's occurred time (`$eventContext(Occurred)`). The old `$occurred`
spelling was rejected by the kernel and is now translated.

`{:caused_by, :subject | :name | :user_name}` maps to a property of the identity that caused the
event (`$causedBy(subject)`, `$causedBy(name)`, `$causedBy(userName)`). A bare `:caused_by` is not
special: like any other atom it reads the event field `caused_by`.
