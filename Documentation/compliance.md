---
sharedTopicBridge: true
---

# Compliance

Compliance and PII handling are shared Chronicle topics. The shared docs own the concepts, storage behavior, and client-tabbed examples.

- [Compliance](/chronicle/compliance/)
- [PII](/chronicle/compliance/pii/)
- [Compliance in read models](/chronicle/compliance/read-models/)
- [Elixir client setup](./get-started.md)

## Marking personal data

Mark a field as PII with `pii: true`, or with a string that records why the data is classified as personal. The string is the `details` value; `pii: true` leaves it empty. Both work in an event type and in a read model, and the generated JSON schema carries the marking to the kernel as `compliance` metadata. The kernel then encrypts the value.

Declare which field identifies the person. On an event type, pass `subject:` to `use`. On a read model, call `subject/1` inside the module. A read model without `subject/1` uses its `:id` field.

```elixir
defmodule MyApp.Events.CustomerRegistered do
  use Cratis.Chronicle.Events.EventType,
    id: "customer-registered", subject: :customer_id

  schema do
    field :customer_id, :string
    field :email, :string, pii: "Customer email address"
    field :full_name, :string, pii: true
    field :country, :string
  end
end

defmodule MyApp.ReadModels.Customer do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :customer_id, :string
    field :email, :string, pii: "Customer email address"
    field :full_name, :string, pii: true
    field :country, :string
  end

  subject :customer_id

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.CustomerRegistered,
      set: [id: :event_source_id, customer_id: :customer_id,
            email: :email, full_name: :full_name, country: :country]
    )
  end
end
```

If a value is personal wherever it is used, declare `pii` once in a `Cratis.Chronicle.Concept` instead, as in the shared PII page. Each module exposes its marked fields through `__chronicle_pii__/0`, as `{field, details}` tuples.

## Encryption per subject

When you append the event, Chronicle resolves the subject from the field named in `subject:`. An explicit `:subject` option on `EventLog.append/3` wins over the declaration. If the event type declares no subject, the kernel falls back to the event source id, so the source id must then identify the person.

```elixir
alias Cratis.Chronicle.EventSequences.EventLog

:ok =
  EventLog.append(
    "customer-42",
    %MyApp.Events.CustomerRegistered{
      customer_id: "customer-42",
      email: "ada@example.com",
      full_name: "Ada Lovelace",
      country: "UK"
    }
  )
```

The marked fields are stored encrypted under the key for `"customer-42"`. Each subject has its own key, so erasing one person does not affect another. Unmarked fields such as `country` stay readable.

## What readers see

Read through `Cratis.Chronicle.ReadModels`. While the key exists, the caller receives plain values:

```elixir
{:ok, customer} =
  Cratis.Chronicle.ReadModels.get_instance_by_id(MyApp.ReadModels.Customer, "customer-42")
```

For a projection-backed model, the kernel applies the compliance rules before it returns data. For a model backed by a registered reducer, the client calls the kernel's `Release` endpoint itself, using the subject field (or `:id`) of each instance. That client-side step only runs when the model declares PII fields directly. If the subject value is empty, or the release call fails, the original instance is returned unchanged, so an `{:ok, model}` result does not prove that the values were released.

## Erasure and re-enrollment

`Cratis.Chronicle.Compliance.delete_encryption_key/2` is the right-to-erasure operation for a PII subject.
Deleting a key does not by itself permit a replacement: until the kernel is told a new key is
allowed, new PII values for that subject are rejected. When the subject has legitimately returned,
authorize a new key with `Cratis.Chronicle.Compliance.allow_new_encryption_key_for/2`:

```elixir
:ok = Cratis.Chronicle.Compliance.delete_encryption_key("customer-42")

# later, the person registers again
:ok = Cratis.Chronicle.Compliance.allow_new_encryption_key_for("customer-42")
```

A kernel that does not support the operation returns `{:error, :not_supported}`.

## After erasure

Once `delete_encryption_key/2` returns `:ok`, the values that were encrypted under that subject decrypt as empty for every event and read model that refers to them. Only the marked fields of that person are affected. Other fields and other subjects are unchanged. Deletion cannot be undone.

```elixir
{:ok, customer} =
  Cratis.Chronicle.ReadModels.get_instance_by_id(MyApp.ReadModels.Customer, "customer-42")

# email and full_name are now empty; country is still "UK"
```

Both key operations accept `:client` (default `Cratis.Chronicle.Client`) and `:namespace` (default: the client's namespace), and return `{:error, reason}` on failure. Until you call `allow_new_encryption_key_for/2`, new PII values for the deleted subject are rejected rather than encrypted under a fresh key. An empty value on its own does not prove an erasure happened; query again after the call and check the result.
