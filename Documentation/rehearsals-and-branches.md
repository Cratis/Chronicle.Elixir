---
title: Rehearsals and branches
description: Register and merge rehearsals, start, renew, discard and merge branches, work in a rehearsal or branch, and opt reactors in to a branch from the Elixir client.
---

A **rehearsal** is a stage inside the production deployment, with its own events and read models that read the rehearsal's own over production's. A **branch** is a temporary copy of main or of a rehearsal for a long-running process or a simulation. It is held by a lease, and it ends when you merge or discard it. Use `Cratis.Chronicle.Branches` from Elixir to work with both. See [Rehearsals](/chronicle/rehearsals/) for the concepts.

The kernel keeps a rehearsal or branch as a namespace of its own: `{namespace}~{lowercased rehearsal}` for a rehearsal, and the namespace the kernel reports for a branch. Every function below works in the namespace of the selected client, or the `:namespace` you pass.

## Register a rehearsal

```elixir
:ok = Cratis.Chronicle.Branches.register_rehearsal("Staging", allow_merge: false)
```

A rehearsal name starts with a letter and holds at most 32 letters, digits and dashes. `Production` and `Main` are reserved, and names are compared ignoring case. An invalid name returns `{:error, %Cratis.Chronicle.Branches.InvalidRehearsalName{}}` before anything reaches the kernel; `Cratis.Chronicle.Branches.RehearsalName.valid?/1` checks one up front.

Registering is optional: the first append to a rehearsal registers it. Register it when it needs `allow_merge: true`, which is off unless you opt in.

## Work in a rehearsal

`for_rehearsal/2` returns the options that address the rehearsal. Pass them to any function that takes `:client` and `:namespace`:

```elixir
{:ok, staging} = Cratis.Chronicle.Branches.for_rehearsal("Staging")

:ok = Cratis.Chronicle.append("account-1", %MyApp.Events.AccountOpened{owner_name: "Ada"}, staging)
{:ok, account} = Cratis.Chronicle.read_model(MyApp.ReadModels.Account, "account-1", staging)
```

Appends go to the rehearsal. Read models read the rehearsal's own instances and fall back to production's for keys the rehearsal has not changed. The kernel does this overlay, so read models, projections and reducers need no change.

## Start a branch

A branch needs a name, which says what kind of work it holds, an id that your application chooses, and a lease. The lease has no default:

```elixir
alias Cratis.Chronicle.Branches
alias Cratis.Chronicle.Branches.BranchLease

lease = BranchLease.new([hour: 4], [day: 1])
{:ok, branch} = Branches.start("Simulation", simulation_id, lease, tags: ["pricing"])
```

`Cratis.Chronicle.EventSequences.EventLog.branch/4` does the same. Pass `rehearsal: "Staging"` to start the branch from a rehearsal instead of main.

`BranchLease.new/2` takes the duration and the grace period as milliseconds, a `Duration`, or a keyword list such as `[hour: 4]`. The duration is how long the branch lives after it was started or last renewed. The grace period is how long an expired branch stays read-only before it is purged. A length that isn't positive returns `{:error, %Cratis.Chronicle.Branches.InvalidBranchLease{}}`.

The branch is a `%Cratis.Chronicle.Branches.Branch{}` with:

- `:name`, `:id`, `:origin` (`"Main"` or the rehearsal) and `:tags`
- `:fork_point`, the tail of the origin's event log when the branch was started
- `:lease`, `:started` and `:lease_expires`
- `:status`: `:active`, `:expiring`, `:expired`, `:merged`, `:discarded` or `:purged`
- `:namespace`, the namespace the kernel addresses the branch as

## Work in a branch

```elixir
simulation = Cratis.Chronicle.Branches.for_branch(branch)

:ok = Cratis.Chronicle.append(product_id, %MyApp.Events.PriceChanged{price: 42}, simulation)
```

As in a rehearsal, appends go to the branch, and read models read the branch over its origin.

## Find, renew, discard and merge a branch

```elixir
{:ok, branch} = Branches.get("Simulation", simulation_id)
{:ok, branches} = Branches.get_open("Simulation")

{:ok, branch} = Branches.renew(branch)
{:ok, branch} = Branches.discard(branch)
{:ok, branch} = Branches.merge(branch, events: [3, 4])
```

- `get/3` returns `{:ok, nil}` when there is no such branch. `get_open/2` returns the branches with the name that are active, expiring or expired.
- `renew/1` renews the lease, and makes an expired branch writable again.
- `discard/1` ends the branch on purpose. `merge/2` appends the branch's events to its origin and ends the branch. Leave out `:events` to merge every event. A merge is rejected as a whole when the origin changed an event source after the branch last saw it.
- Each returns the branch as it is afterwards.

Choose renew, discard or merge for the branch; they are alternatives, not a sequence to run.

## Merge a rehearsal

```elixir
:ok = Branches.merge_rehearsal("Staging")
```

Only a rehearsal registered with `allow_merge: true` can be merged. Merging appends its events to production and deletes it, and its next use starts it again, fresh and empty.

## Reactors and reducers in a rehearsal or branch

A client observes the namespace it was started for. To run reactors and reducers in a rehearsal or a branch, start a client for it:

```elixir
{Cratis.Chronicle.Client,
  name: :staging_chronicle,
  connection_string: "chronicle://chronicle-dev-client:chronicle-dev-secret@localhost:35000",
  event_store: "banking",
  rehearsal: "Staging",
  otp_app: :my_app}
```

Pass `branch: branch` instead of `rehearsal:` for a branch. Reactors run in a rehearsal as they run in production. A branch is for trying things out without side effects, so a reactor runs in a branch only when it opts in for the branch name:

```elixir
defmodule MyApp.Reactors.QuoteCalculator do
  use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: "Simulation"

  @impl true
  def handle(%MyApp.Events.QuoteRequested{}, _context), do: :ok
end
```

`runs_in_branch:` takes one name or a list, and names are compared exactly. `Cratis.Chronicle.ReadModels.Reactor` takes the same option. Projection and event type definitions are shared by every rehearsal and branch.

## Where an event was appended

`Cratis.Chronicle.Events.EventContext` carries `:rehearsal`, the rehearsal name, and `:branch`, a `%Cratis.Chronicle.Branches.BranchReference{name: name, id: id}`. Both are `nil` for an event appended in production:

```elixir
defmodule MyApp.Rehearsals.EventOrigin do
  alias Cratis.Chronicle.Branches.BranchReference
  alias Cratis.Chronicle.Events.EventContext

  def describe(%EventContext{branch: %BranchReference{name: name, id: id}}),
    do: "branch #{name}/#{id}"

  def describe(%EventContext{rehearsal: rehearsal}) when is_binary(rehearsal),
    do: "rehearsal #{rehearsal}"

  def describe(%EventContext{}), do: "production"
end
```

## Requirements

Rehearsals and branches need a kernel at v19.239.0 or later. An older kernel does not have the branches service, so the calls return an error with the gRPC status `unimplemented`.
