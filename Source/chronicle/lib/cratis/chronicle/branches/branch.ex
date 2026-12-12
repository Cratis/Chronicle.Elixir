# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.Branch do
  @moduledoc """
  A branch: a copy of main or of a rehearsal, started at runtime and held by a lease.

  It describes the branch as it was when it was read; `Cratis.Chronicle.Branches.renew/1`,
  `Cratis.Chronicle.Branches.discard/1` and `Cratis.Chronicle.Branches.merge/2` return one
  describing it afterwards.

    * `:name` — what kind of work the branch holds, such as `"Simulation"`
    * `:id` — the identifier the application supplied, unique among branches with the name
    * `:origin` — what it was started from: `"Main"` or the name of a rehearsal
    * `:fork_point` — the origin's event log tail when the branch was started
    * `:tags` — the tags it was given
    * `:lease` — the `Cratis.Chronicle.Branches.BranchLease`
    * `:status` — `:active`, `:expiring`, `:expired`, `:merged`, `:discarded` or `:purged`
    * `:started`, `:lease_expires` — `DateTime`s, or `nil` when the kernel sent none
    * `:namespace` — the namespace the kernel addresses the branch as
    * `:client` and `:parent_namespace` — the client and namespace the branch belongs to, which
      the functions in `Cratis.Chronicle.Branches` address it through
  """

  alias Cratis.Chronicle.Branches.BranchLease

  @type status :: :active | :expiring | :expired | :merged | :discarded | :purged

  @type t :: %__MODULE__{
          name: String.t(),
          id: String.t(),
          origin: String.t(),
          fork_point: non_neg_integer(),
          tags: [String.t()],
          lease: BranchLease.t(),
          status: status(),
          started: DateTime.t() | nil,
          lease_expires: DateTime.t() | nil,
          namespace: String.t(),
          client: atom() | pid() | reference(),
          parent_namespace: String.t()
        }

  defstruct name: "",
            id: "",
            origin: "",
            fork_point: 0,
            tags: [],
            lease: nil,
            status: :active,
            started: nil,
            lease_expires: nil,
            namespace: "",
            client: nil,
            parent_namespace: ""

  @doc false
  @spec from_wire(map(), atom() | pid() | reference(), String.t()) :: t()
  def from_wire(information, client, parent_namespace) do
    %__MODULE__{
      name: Map.get(information, :Name, ""),
      id: Map.get(information, :Id, ""),
      origin: Map.get(information, :Origin, ""),
      fork_point: Map.get(information, :ForkPoint, 0),
      tags: Map.get(information, :Tags) || [],
      lease: %BranchLease{
        duration: BranchLease.from_time_span(Map.get(information, :LeaseDuration)),
        grace_period: BranchLease.from_time_span(Map.get(information, :GracePeriod))
      },
      status: status(Map.get(information, :Status)),
      started: date_time(Map.get(information, :Started)),
      lease_expires: date_time(Map.get(information, :LeaseExpires)),
      namespace: Map.get(information, :Namespace, ""),
      client: client,
      parent_namespace: parent_namespace
    }
  end

  @doc false
  @spec branch?(map()) :: boolean()
  def branch?(information), do: Map.get(information, :Kind) in [:Branch, 1]

  defp status(status) when status in [:Expiring, 1], do: :expiring
  defp status(status) when status in [:Expired, 2], do: :expired
  defp status(status) when status in [:Merged, 3], do: :merged
  defp status(status) when status in [:Discarded, 4], do: :discarded
  defp status(status) when status in [:Purged, 5], do: :purged
  defp status(_), do: :active

  defp date_time(%{Value: value}) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, date_time, _offset} -> date_time
      _ -> nil
    end
  end

  defp date_time(_), do: nil
end
