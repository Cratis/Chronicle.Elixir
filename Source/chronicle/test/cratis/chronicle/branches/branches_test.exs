# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.BranchesTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Branches

  alias Cratis.Chronicle.Branches.{
    Branch,
    BranchLease,
    BranchNotFound,
    InvalidBranchLease,
    InvalidRehearsalName
  }

  alias Cratis.Chronicle.Contracts.Branches, as: Wire

  defmodule Interceptor do
    # Runs the generated codecs in both directions, so what is asserted is what crosses the wire.
    def call(stream, request, _next, opts) do
      decoded = request.__struct__.decode(request.__struct__.encode(request))
      send(Keyword.fetch!(opts, :owner), {:wire_request, decoded})
      responder = Agent.get(Keyword.fetch!(opts, :agent), & &1)

      response =
        case responder.(decoded) do
          nil -> struct(stream.response_mod, IsAuthorized: true)
          fields -> struct(stream.response_mod, Keyword.put_new(fields, :IsAuthorized, true))
        end

      {:ok, response.__struct__.decode(response.__struct__.encode(response))}
    end
  end

  setup do
    {:ok, agent} = Agent.start_link(fn -> fn _request -> nil end end)

    channel = %GRPC.Channel{
      host: "branches-test",
      port: 0,
      adapter_payload: %{conn_pid: self()},
      interceptors: [{Interceptor, [owner: self(), agent: agent]}]
    }

    connection =
      start_supervised!(
        {Cratis.Chronicle.Connections.Connection,
         connect_fun: fn _, _ -> {:ok, channel} end, disconnect_fun: fn _ -> :ok end}
      )

    :ok = Cratis.Chronicle.Connections.Connection.connect(connection)
    client = make_ref()

    :persistent_term.put({Cratis.Chronicle.Client, client}, %{
      connection: connection,
      event_store: "store",
      namespace: "Default"
    })

    on_exit(fn -> :persistent_term.erase({Cratis.Chronicle.Client, client}) end)

    %{opts: [client: client], agent: agent, client: client}
  end

  defp respond(agent, fun), do: Agent.update(agent, fn _ -> fun end)

  defp lease, do: BranchLease.new(:timer.hours(4), :timer.hours(24))

  defp information(fields) do
    struct(
      Wire.BranchInformationResponse,
      Keyword.merge(
        [
          Name: "Simulation",
          Id: "sim-1",
          Kind: :Branch,
          Origin: "Main",
          ForkPoint: 41,
          Tags: ["pricing"],
          LeaseDuration: %Bcl.TimeSpan{value: 4, scale: :HOURS},
          GracePeriod: %Bcl.TimeSpan{value: 1, scale: :DAYS},
          Status: :Active,
          Started: %Wire.SerializableDateTimeOffset{Value: "2026-12-12T10:00:00.0000000+00:00"},
          LeaseExpires: %Wire.SerializableDateTimeOffset{
            Value: "2026-12-12T14:00:00.0000000+00:00"
          },
          Namespace: "Default~main~abcdefghij"
        ],
        fields
      )
    )
  end

  # Answers the read-back after a command with the branch.
  defp answer_branch(agent, fields \\ []) do
    respond(agent, fn
      %Wire.GetBranchRequest{} -> [Data: information(fields)]
      _ -> nil
    end)
  end

  describe "register_rehearsal/2" do
    test "registers the rehearsal with its merge setting", %{opts: opts} do
      assert :ok = Branches.register_rehearsal("Staging", Keyword.put(opts, :allow_merge, true))

      assert_received {:wire_request,
                       %Wire.RegisterRehearsalRequest{
                         EventStore: "store",
                         Namespace: "Default",
                         Rehearsal: "Staging",
                         AllowMerge: true
                       }}
    end

    test "refuses an invalid name before calling the kernel", %{opts: opts} do
      assert {:error, %InvalidRehearsalName{name: "Production"}} =
               Branches.register_rehearsal("Production", opts)

      refute_received {:wire_request, _}
    end
  end

  describe "start/4" do
    test "starts a branch of main with the lease in ticks and reads it back", %{
      opts: opts,
      agent: agent
    } do
      answer_branch(agent)

      assert {:ok, %Branch{} = branch} =
               Branches.start(
                 "Simulation",
                 "sim-1",
                 lease(),
                 Keyword.put(opts, :tags, ["pricing"])
               )

      assert_received {:wire_request,
                       %Wire.StartBranchRequest{
                         Name: "Simulation",
                         Id: "sim-1",
                         Origin: "Main",
                         Tags: ["pricing"],
                         LeaseDuration: %Bcl.TimeSpan{value: 144_000_000_000, scale: :TICKS},
                         GracePeriod: %Bcl.TimeSpan{value: 864_000_000_000, scale: :TICKS}
                       }}

      assert_received {:wire_request, %Wire.GetBranchRequest{Name: "Simulation", Id: "sim-1"}}

      assert branch.lease == lease()
      assert branch.fork_point == 41
      assert branch.status == :active
      assert branch.started == ~U[2026-12-12 10:00:00.000000Z]
      assert branch.namespace == "Default~main~abcdefghij"
      assert branch.parent_namespace == "Default"
    end

    test "starts a branch of a rehearsal from the rehearsal", %{opts: opts, agent: agent} do
      answer_branch(agent, Origin: "Staging")

      assert {:ok, %Branch{origin: "Staging"}} =
               Branches.start(
                 "Simulation",
                 "sim-1",
                 lease(),
                 Keyword.put(opts, :rehearsal, "Staging")
               )

      assert_received {:wire_request, %Wire.StartBranchRequest{Origin: "Staging"}}
    end

    test "refuses a lease that is not positive before calling the kernel", %{opts: opts} do
      assert {:error, %InvalidBranchLease{}} =
               Branches.start("Simulation", "sim-1", BranchLease.new(0, :timer.hours(1)), opts)

      refute_received {:wire_request, _}
    end

    test "fails when the kernel cannot read the branch back", %{opts: opts} do
      assert {:error, %BranchNotFound{name: "Simulation", id: "sim-1"}} =
               Branches.start("Simulation", "sim-1", lease(), opts)
    end
  end

  describe "get/3 and get_open/2" do
    test "returns nil for a branch the kernel does not know", %{opts: opts} do
      assert {:ok, nil} = Branches.get("Simulation", "unknown", opts)
    end

    test "returns the open branches and leaves rehearsals out", %{opts: opts, agent: agent} do
      respond(agent, fn %Wire.GetOpenBranchesRequest{} ->
        [
          Data: [
            information(Id: "sim-1", Status: :Expiring),
            information(Name: "Staging", Kind: :Rehearsal)
          ]
        ]
      end)

      assert {:ok, [%Branch{id: "sim-1", status: :expiring}]} =
               Branches.get_open("Simulation", opts)
    end
  end

  describe "renew/1, discard/1 and merge/2" do
    setup %{opts: opts, agent: agent} do
      answer_branch(agent)

      {:ok, branch} =
        Branches.get("Simulation", "sim-1", Keyword.put(opts, :namespace, "Default"))

      assert_received {:wire_request, %Wire.GetBranchRequest{}}
      %{branch: branch}
    end

    test "renew addresses the branch from the namespace it belongs to", %{branch: branch} do
      assert {:ok, %Branch{}} = Branches.renew(branch)

      assert_received {:wire_request,
                       %Wire.RenewBranchRequest{
                         EventStore: "store",
                         Namespace: "Default",
                         Name: "Simulation",
                         Id: "sim-1"
                       }}
    end

    test "discard returns the branch as it is afterwards", %{branch: branch, agent: agent} do
      answer_branch(agent, Status: :Discarded)

      assert {:ok, %Branch{status: :discarded}} = Branches.discard(branch)
      assert_received {:wire_request, %Wire.DiscardBranchRequest{Id: "sim-1"}}
    end

    test "merge sends the selected events", %{branch: branch} do
      assert {:ok, %Branch{}} = Branches.merge(branch, events: [3, 4])
      assert_received {:wire_request, %Wire.MergeBranchRequest{SequenceNumbers: [3, 4]}}
    end
  end

  describe "merge_rehearsal/2" do
    test "merges every event when none are selected", %{opts: opts} do
      assert :ok = Branches.merge_rehearsal("Staging", opts)

      assert_received {:wire_request,
                       %Wire.MergeRehearsalRequest{Rehearsal: "Staging", SequenceNumbers: []}}
    end

    test "returns what the kernel refused", %{opts: opts, agent: agent} do
      respond(agent, fn _ -> [ExceptionMessages: ["Merging is not allowed"]] end)

      assert {:error, {:exception, ["Merging is not allowed"]}} =
               Branches.merge_rehearsal("Staging", opts)
    end
  end

  describe "working in a rehearsal or a branch" do
    test "a rehearsal is addressed by its lowercased name under the namespace", %{
      opts: opts,
      client: client
    } do
      assert {:ok, [client: ^client, namespace: "Default~staging"]} =
               Branches.for_rehearsal("Staging", opts)

      assert {:ok, [client: ^client, namespace: "Tenant~staging"]} =
               Branches.for_rehearsal("Staging", Keyword.put(opts, :namespace, "Tenant"))
    end

    test "a branch is addressed by the namespace the kernel reported", %{client: client} do
      branch = %Branch{client: client, namespace: "Default~main~abcdefghij"}

      assert Branches.for_branch(branch) == [client: client, namespace: "Default~main~abcdefghij"]
    end

    test "only a namespace of three parts is a branch" do
      assert Branches.branch_namespace?("Default~main~abcdefghij")
      refute Branches.branch_namespace?("Default~staging")
      refute Branches.branch_namespace?("Default")
      assert Branches.scoped_namespace?("Default~staging")
      refute Branches.scoped_namespace?("Default")
    end
  end
end
