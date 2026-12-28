# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches do
  @moduledoc """
  The rehearsals and branches of the namespace a client works in.

  A **rehearsal** is a stage inside the production deployment: declared by the application, with
  its own isolated events, and read models that read the rehearsal's own over production's. A
  **branch** is a temporary copy of main or of a rehearsal, started at runtime for a long-running
  process or a simulation, held by a required lease, and merged or discarded when done.

  ## Rehearsals

      :ok = Cratis.Chronicle.Branches.register_rehearsal("Staging", allow_merge: false)

      {:ok, staging} = Cratis.Chronicle.Branches.for_rehearsal("Staging")
      :ok = Cratis.Chronicle.append("account-1", %AccountOpened{}, staging)
      {:ok, account} = Cratis.Chronicle.read_model(Account, "account-1", staging)

  `for_rehearsal/2` returns the options that address the rehearsal - the client and the namespace
  the kernel keeps it as (`{namespace}~{lowercased name}`) - so every function that takes
  `:client` and `:namespace` works in it: appends go to the rehearsal, and read models read the
  rehearsal over production. The first append registers a rehearsal the application did not
  register.

  ## Branches

      lease = Cratis.Chronicle.Branches.BranchLease.new(:timer.hours(4), :timer.hours(24))
      {:ok, branch} = Cratis.Chronicle.Branches.start("Simulation", simulation_id, lease, tags: ["pricing"])

      simulation = Cratis.Chronicle.Branches.for_branch(branch)
      :ok = Cratis.Chronicle.append(product_id, %PriceChanged{price: 42}, simulation)

      {:ok, branch} = Cratis.Chronicle.Branches.renew(branch)
      {:ok, _merged} = Cratis.Chronicle.Branches.merge(branch, events: [3, 4])

  ## Reactors, reducers and projections in a rehearsal or branch

  A client observes the namespace it was started for. To run reactors and reducers in a rehearsal
  or a branch, start a client for it with the `:rehearsal` or `:branch` option of
  `Cratis.Chronicle.Client`. Reactors run in rehearsals like they run in production. No reactor
  runs in a branch unless it opts in for the branch name with
  `use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: "Simulation"`. Projection and event
  type definitions are shared by every rehearsal and branch.

  ## Options

  Every function takes:

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's namespace: the namespace the rehearsals and branches
      belong to
  """

  alias Cratis.Chronicle.Branches.{
    Branch,
    BranchLease,
    BranchNotFound,
    RehearsalName
  }

  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.WireResult

  alias Cratis.Chronicle.Contracts.Branches.{
    Branches,
    DiscardBranchRequest,
    GetBranchRequest,
    GetOpenBranchesRequest,
    MergeBranchRequest,
    MergeRehearsalRequest,
    RegisterRehearsalRequest,
    RenewBranchRequest,
    StartBranchRequest
  }

  @main_origin "Main"
  @separator "~"

  @doc """
  Registers a rehearsal the application declared, with its merge setting.

  Options: `:allow_merge` — whether the rehearsal may be merged into production; `false` unless
  the application opts in.
  """
  @spec register_rehearsal(String.t(), keyword()) :: :ok | {:error, term()}
  def register_rehearsal(rehearsal, opts \\ []) do
    with {:ok, rehearsal} <- RehearsalName.validate(rehearsal),
         {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(RegisterRehearsalRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Rehearsal: rehearsal,
          AllowMerge: Keyword.get(opts, :allow_merge, false) == true
        )

      command(
        Branches.Stub.register_rehearsal(
          channel,
          request,
          Cratis.Chronicle.Connections.CallDeadline.opts(Branches.Stub, :register_rehearsal)
        )
      )
    end
  end

  @doc """
  Starts a branch of main, or of a rehearsal with the `:rehearsal` option.

  `name` says what kind of work the branch holds; `id` gets it back later with `get/3`. The
  `lease` is required; there is no default.

  Options: `:rehearsal` — the rehearsal to start the branch from; `:tags` — a list of strings.
  """
  @spec start(String.t(), String.t(), BranchLease.t(), keyword()) ::
          {:ok, Branch.t()} | {:error, term()}
  def start(name, id, lease, opts \\ []) when is_binary(name) and is_binary(id) do
    with {:ok, lease} <- BranchLease.validate(lease),
         {:ok, origin} <- origin(Keyword.get(opts, :rehearsal)),
         {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(StartBranchRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Name: name,
          Id: id,
          Origin: origin,
          Tags: Keyword.get(opts, :tags, []),
          LeaseDuration: BranchLease.to_time_span(lease.duration),
          GracePeriod: BranchLease.to_time_span(lease.grace_period)
        )

      with :ok <-
             command(
               Branches.Stub.start_branch(
                 channel,
                 request,
                 Cratis.Chronicle.Connections.CallDeadline.opts(Branches.Stub, :start_branch)
               )
             ) do
        get_required(name, id, opts)
      end
    end
  end

  @doc """
  Gets a branch by its name and identifier. Returns `{:ok, nil}` when there is none.
  """
  @spec get(String.t(), String.t(), keyword()) :: {:ok, Branch.t() | nil} | {:error, term()}
  def get(name, id, opts \\ []) when is_binary(name) and is_binary(id) do
    with {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(GetBranchRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Name: name,
          Id: id
        )

      with {:ok, information} <-
             query(
               Branches.Stub.get_branch(
                 channel,
                 request,
                 Cratis.Chronicle.Connections.CallDeadline.opts(Branches.Stub, :get_branch)
               )
             ) do
        {:ok, information && Branch.from_wire(information, client(opts), namespace)}
      end
    end
  end

  @doc """
  Gets the open branches with a name: those that are active, expiring or expired. Rehearsals
  are left out.
  """
  @spec get_open(String.t(), keyword()) :: {:ok, [Branch.t()]} | {:error, term()}
  def get_open(name, opts \\ []) when is_binary(name) do
    with {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(GetOpenBranchesRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Name: name
        )

      with {:ok, branches} <-
             query(
               Branches.Stub.get_open_branches(
                 channel,
                 request,
                 Cratis.Chronicle.Connections.CallDeadline.opts(Branches.Stub, :get_open_branches)
               )
             ) do
        {:ok,
         (branches || [])
         |> Enum.filter(&Branch.branch?/1)
         |> Enum.map(&Branch.from_wire(&1, client(opts), namespace))}
      end
    end
  end

  @doc """
  Renews the lease of a branch, which also makes an expired branch writable again.
  """
  @spec renew(Branch.t()) :: {:ok, Branch.t()} | {:error, term()}
  def renew(%Branch{} = branch), do: change(branch, RenewBranchRequest, :renew_branch, [])

  @doc """
  Discards a branch on purpose, which ends it.
  """
  @spec discard(Branch.t()) :: {:ok, Branch.t()} | {:error, term()}
  def discard(%Branch{} = branch), do: change(branch, DiscardBranchRequest, :discard_branch, [])

  @doc """
  Merges a branch into its origin, which ends it. An expired branch can still be merged within
  its grace period.

  Merging appends the branch's events to its origin with a reference to the event each came
  from, and never changes what the origin already has. It is rejected as a whole when the origin
  changed an event source after the branch last saw it.

  Options: `:events` — the sequence numbers of the events in the branch's event log to merge;
  omit it to merge every event of every event sequence.
  """
  @spec merge(Branch.t(), keyword()) :: {:ok, Branch.t()} | {:error, term()}
  def merge(%Branch{} = branch, opts \\ []),
    do:
      change(branch, MergeBranchRequest, :merge_branch,
        SequenceNumbers: Keyword.get(opts, :events, [])
      )

  @doc """
  Merges a rehearsal into production, which deletes the rehearsal. Only a rehearsal registered
  with `allow_merge: true` can be merged; its next use starts it again, fresh and empty.

  Merging appends the rehearsal's events to production with a reference to the event each came
  from and never changes what production already has. It is rejected as a whole when production
  changed an event source after the rehearsal last saw it.

  Options: `:events` — the sequence numbers of the events in the rehearsal's event log to merge;
  omit it to merge every event of every event sequence.
  """
  @spec merge_rehearsal(String.t(), keyword()) :: :ok | {:error, term()}
  def merge_rehearsal(rehearsal, opts \\ []) do
    with {:ok, rehearsal} <- RehearsalName.validate(rehearsal),
         {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(MergeRehearsalRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Rehearsal: rehearsal,
          SequenceNumbers: Keyword.get(opts, :events, [])
        )

      command(
        Branches.Stub.merge_rehearsal(
          channel,
          request,
          Cratis.Chronicle.Connections.CallDeadline.opts(Branches.Stub, :merge_rehearsal)
        )
      )
    end
  end

  @doc """
  Returns the options that work in a rehearsal: `[client: client, namespace: namespace]`, where
  the namespace is the one the kernel keeps the rehearsal as.

  Pass them to any function that takes `:client` and `:namespace`: appends go to the rehearsal
  and read models read the rehearsal over production.
  """
  @spec for_rehearsal(String.t(), keyword()) :: {:ok, keyword()} | {:error, term()}
  def for_rehearsal(rehearsal, opts \\ []) do
    with {:ok, rehearsal} <- RehearsalName.validate(rehearsal) do
      client = client(opts)
      {:ok, [client: client, namespace: rehearsal_namespace(namespace(client, opts), rehearsal)]}
    end
  end

  @doc """
  Returns the options that work in a branch: `[client: client, namespace: namespace]`, where the
  namespace is the one the kernel addresses the branch as.

  Pass them to any function that takes `:client` and `:namespace`: appends go to the branch and
  read models read the branch over its origin.
  """
  @spec for_branch(Branch.t()) :: keyword()
  def for_branch(%Branch{client: client, namespace: namespace}),
    do: [client: client, namespace: namespace]

  @doc """
  Checks whether a reactor runs in branches with a given name: whether it opted in with
  `use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: name`, or the same option on
  `Cratis.Chronicle.ReadModels.Reactor`. Names are compared exactly.
  """
  @spec runs_in?(module(), String.t()) :: boolean()
  def runs_in?(reactor, branch) when is_atom(reactor) and is_binary(branch) do
    branch in runs_in_branches(reactor, :__chronicle_reactor__) or
      branch in runs_in_branches(reactor, :__chronicle_read_model_reactor__)
  end

  @doc """
  The namespace the kernel keeps a rehearsal of a namespace as: `{namespace}~{lowercased name}`.
  """
  @spec rehearsal_namespace(String.t(), String.t()) :: String.t()
  def rehearsal_namespace(namespace, rehearsal),
    do: namespace <> @separator <> String.downcase(rehearsal)

  @doc """
  Checks whether a namespace addresses a branch, of main or of a rehearsal:
  `{namespace}~{main or rehearsal}~{branch}`.
  """
  @spec branch_namespace?(String.t() | nil) :: boolean()
  def branch_namespace?(namespace) when is_binary(namespace),
    do: length(String.split(namespace, @separator)) == 3

  def branch_namespace?(_), do: false

  @doc """
  Checks whether a namespace addresses a rehearsal or a branch rather than a namespace itself.
  """
  @spec scoped_namespace?(String.t() | nil) :: boolean()
  def scoped_namespace?(namespace) when is_binary(namespace),
    do: String.contains?(namespace, @separator)

  def scoped_namespace?(_), do: false

  defp runs_in_branches(reactor, metadata) do
    apply(reactor, metadata, [:runs_in_branch])
  rescue
    _ in [UndefinedFunctionError, FunctionClauseError] -> []
  end

  defp change(%Branch{} = branch, request_module, rpc, fields) do
    opts = [client: branch.client, namespace: branch.parent_namespace]

    with {:ok, channel, config, namespace} <- resolve(opts) do
      request =
        struct(
          request_module,
          [EventStore: config.event_store, Namespace: namespace, Name: branch.name, Id: branch.id] ++
            fields
        )

      with :ok <- command(apply(Branches.Stub, rpc, [channel, request])) do
        get_required(branch.name, branch.id, opts)
      end
    end
  end

  defp get_required(name, id, opts) do
    case get(name, id, opts) do
      {:ok, nil} -> {:error, %BranchNotFound{name: name, id: id}}
      other -> other
    end
  end

  defp origin(nil), do: {:ok, @main_origin}
  defp origin(rehearsal), do: RehearsalName.validate(rehearsal)

  defp command({:ok, envelope}), do: with({:ok, _} <- WireResult.unwrap(envelope), do: :ok)
  defp command({:error, _} = error), do: error

  defp query({:ok, envelope}), do: WireResult.unwrap(envelope)
  defp query({:error, _} = error), do: error

  defp client(opts), do: Keyword.get(opts, :client, Cratis.Chronicle.Client)

  defp namespace(client, opts) do
    case Keyword.get(opts, :namespace) do
      nil -> Cratis.Chronicle.Client.config(client).namespace
      namespace -> namespace
    end
  end

  defp resolve(opts) do
    client = client(opts)

    case Cratis.Chronicle.Client.config(client) do
      config when is_map(config) ->
        with {:ok, channel} <- Connection.channel(config.connection) do
          {:ok, channel, config, Keyword.get(opts, :namespace) || config.namespace}
        end

      _ ->
        {:error, :no_client}
    end
  end
end
