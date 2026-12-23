# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.MixProject do
  use Mix.Project

  @version Path.join(__DIR__, "VERSION")
           |> File.read!()
           |> String.trim()
  @source_url "https://github.com/Cratis/Chronicle.Elixir"

  def project do
    default_aware? =
      Mix.env() == :test and System.get_env("CRATIS_DEFAULT_AWARE_CONTRACTS") == "1"

    [
      app: :cratis_chronicle,
      version: @version,
      # googleapis 0.1 requires Elixir 1.18.
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      # Protocol consolidation runs after `lib/` compiles, which would freeze the
      # Jason.Encoder dispatch table before ExUnit loads `test/**/*_test.exs`. Concept
      # specs define their fixture concepts (and therefore new Jason.Encoder
      # implementations) inline inside test modules by house convention, so
      # consolidation must be skipped in :test — otherwise a fixture's implementation
      # is silently ignored and encoding raises Protocol.UndefinedError.
      consolidate_protocols: Mix.env() != :test,
      # Specs are `*_test.exs` (the older ones) or any script in a `for_*` folder (the BDD layout, with no
      # `_test` suffix); `given/` holds shared contexts the specs load themselves.
      test_load_filters: [
        &String.ends_with?(&1, "_test.exs"),
        &(String.contains?(&1, "/for_") and not String.contains?(&1, "/given/"))
      ],
      test_ignore_filters: [&String.contains?(&1, "/given/")],
      deps: deps(default_aware?),
      description:
        "Idiomatic Elixir client for Cratis Chronicle, the open-source event-sourcing database and runtime",
      package: package(),
      source_url: @source_url,
      homepage_url: "https://www.cratis.io/chronicle/clients/elixir/",
      docs: docs()
    ] ++ default_aware_paths(default_aware?)
  end

  # From Source/chronicle, run the focused schema registration specs against the newer Hex contract:
  # MIX_ENV=test CRATIS_DEFAULT_AWARE_CONTRACTS=1 mix deps.get --only test
  # CRATIS_DEFAULT_AWARE_CONTRACTS=1 mix test --exclude integration test/cratis/chronicle/events/event_schema_registration_test.exs
  defp default_aware_paths(true) do
    work = Path.expand("../../.ai-work/default-aware-contracts", __DIR__)

    [
      lockfile: "test/default_aware_contracts.lock",
      deps_path: "#{work}/deps",
      build_path: "#{work}/build"
    ]
  end

  defp default_aware_paths(false), do: []

  def application do
    [
      # :inets (:httpc) and :ssl back the least-connections load-balancer
      # strategy's HTTP probes against the Chronicle kernel.
      extra_applications: [:logger, :inets, :ssl]
    ]
  end

  defp deps(default_aware?) do
    [
      # 19.239 brings the Branches service and the rehearsal and branch on the event context.
      {:cratis_chronicle_contracts, if(default_aware?, do: "19.270.0", else: "~> 19.245")},
      {:grpc, "~> 1.1"},
      {:mint, "~> 1.11"},
      {:telemetry, "~> 1.0"},
      {:opentelemetry_api, "~> 1.4"},
      {:jason, "~> 1.4"},
      # Backs mix chronicle.upgrade, which rewrites source; never needed at runtime.
      {:sourceror, "~> 1.4", runtime: false},
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      name: "cratis_chronicle",
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url,
        "Chronicle" => "https://github.com/Cratis/Chronicle",
        "Documentation" => "https://www.cratis.io/chronicle/",
        "Cratis" => "https://www.cratis.io"
      },
      maintainers: ["Cratis"],
      files: ~w(
        lib
        mix.exs
        README.md
        VERSION
        .formatter.exs
      )
    ]
  end

  defp docs do
    [
      main: "Cratis.Chronicle",
      extras: [
        "README.md"
      ],
      groups_for_modules: [
        Connections: [
          Cratis.Chronicle.Connections.ConnectionString,
          Cratis.Chronicle.Connections.Connection
        ],
        Context: [
          Cratis.Chronicle.Correlation.CorrelationId,
          Cratis.Chronicle.Correlation.CorrelationIdManager,
          Cratis.Chronicle.Identity,
          Cratis.Chronicle.Identity.IdentityProvider,
          Cratis.Chronicle.Auditing.CausationType,
          Cratis.Chronicle.Auditing.CausationEntry,
          Cratis.Chronicle.Auditing.CausationManager
        ],
        "Event Sourcing": [
          Cratis.Chronicle.Events.EventType,
          Cratis.Chronicle.Events.Migration,
          Cratis.Chronicle.Events.MigrationBuilder,
          Cratis.Chronicle.Events.Migrators,
          Cratis.Chronicle.EventSequences.EventLog,
          Cratis.Chronicle.EventSequences.EventSequence,
          Cratis.Chronicle.EventSequences.TransactionalEventSequence,
          Cratis.Chronicle.Events.ConcurrencyScope,
          Cratis.Chronicle.Events.EventTypes,
          Cratis.Chronicle.EventSources,
          Cratis.Chronicle.EventSources.EventSource,
          Cratis.Chronicle.EventSources.EventSourceDefinition,
          Cratis.Chronicle.EventSources.EventStream,
          Cratis.Chronicle.EventSources.ConcurrencyDimensions,
          Cratis.Chronicle.EventStores
        ],
        Transactions: [Cratis.Chronicle.Transactions.UnitOfWork],
        "Rehearsals and Branches": [
          Cratis.Chronicle.Branches,
          Cratis.Chronicle.Branches.Branch,
          Cratis.Chronicle.Branches.BranchLease,
          Cratis.Chronicle.Branches.BranchReference,
          Cratis.Chronicle.Branches.RehearsalName,
          Cratis.Chronicle.Branches.InvalidRehearsalName,
          Cratis.Chronicle.Branches.InvalidBranchLease,
          Cratis.Chronicle.Branches.BranchNotFound
        ],
        Imports: [
          Cratis.Chronicle.Imports,
          Cratis.Chronicle.Imports.Session,
          Cratis.Chronicle.Imports.ImportResult,
          Cratis.Chronicle.Imports.ImportProgress,
          Cratis.Chronicle.Imports.ImportRejection
        ],
        Observers: [
          Cratis.Chronicle.Reactors.Reactor,
          Cratis.Chronicle.Reducers.Reducer,
          Cratis.Chronicle.EventStoreSubscriptions,
          Cratis.Chronicle.EventStoreSubscriptions.Subscription,
          Cratis.Chronicle.EventStoreSubscriptions.Definition,
          Cratis.Chronicle.EventStoreSubscriptions.DefinitionBuilder,
          Cratis.Chronicle.EventStoreSubscriptions.EventType
        ],
        "Read Models": [Cratis.Chronicle.ReadModels.ReadModel, Cratis.Chronicle.ReadModels],
        "Graph Projections": [
          Cratis.Chronicle.Graphs.Graph,
          Cratis.Chronicle.Graphs.Node,
          Cratis.Chronicle.Graphs.Edge,
          Cratis.Chronicle.Graphs.View,
          Cratis.Chronicle.Graphs.ViewDefinition
        ],
        Sinks: [Cratis.Chronicle.Sinks.WellKnownSinkTypes],
        Jobs: [
          Cratis.Chronicle.Jobs,
          Cratis.Chronicle.Jobs.Job,
          Cratis.Chronicle.Jobs.JobProgress,
          Cratis.Chronicle.Jobs.JobStatusChanged,
          Cratis.Chronicle.Jobs.JobStep,
          Cratis.Chronicle.Jobs.JobStepProgress,
          Cratis.Chronicle.Jobs.JobStepStatusChanged
        ],
        WebHooks: [
          Cratis.Chronicle.WebHooks,
          Cratis.Chronicle.WebHooks.Definition,
          Cratis.Chronicle.WebHooks.DefinitionBuilder,
          Cratis.Chronicle.WebHooks.EventType,
          Cratis.Chronicle.WebHooks.Target,
          Cratis.Chronicle.WebHooks.Webhook
        ],
        Constraints: [Cratis.Chronicle.Events.Constraints]
      ]
    ]
  end
end
