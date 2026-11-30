# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Discovery.ReportTest do
  use ExUnit.Case, async: false

  alias Cratis.Chronicle.Discovery.Report

  defmodule SomeEvent do
    use Cratis.Chronicle.Events.EventType, id: "some-event"

    schema do
      field :value, :string, default: nil
    end
  end

  defmodule SomeEventV2 do
    use Cratis.Chronicle.Events.EventType, id: "some-event", generation: 2

    schema do
      field :value, :string, default: nil
      field :extra, :string, default: nil
    end
  end

  defmodule SomeReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :value, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [value: :value])
    end
  end

  defmodule DefaultedReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @impl true
    def handle(%SomeEvent{}, _context), do: :ok
  end

  defmodule NamedReducer do
    use Cratis.Chronicle.Reducers.Reducer, id: "named-reducer", model: SomeReadModel

    @impl true
    def reduce(%SomeEvent{} = event, _model, _context), do: %SomeReadModel{value: event.value}
  end

  defmodule DeclarativeProjection do
    use Cratis.Chronicle.Projections.Projection, model: SomeReadModel

    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [value: :value])
    end
  end

  defmodule StandaloneConstraint do
    use Cratis.Chronicle.Events.Constraint

    unique name: "UniqueValue" do
      on(SomeEvent, [:value])
    end
  end

  describe "build/1" do
    test "returns not-run-looking empty report when called with no artifacts" do
      report = Report.build()
      assert report.has_run
      assert report.artifacts == []
    end

    test "builds event type artifacts with generation and explicit id_source" do
      report = Report.build(%{event_types: [SomeEvent, SomeEventV2]})

      assert [a, b] = Report.of_kind(report, :event_type)
      assert a.id == "some-event"
      assert a.generation == 1
      assert a.id_source == :explicit
      assert b.generation == 2
    end

    test "builds reactor artifacts, tagging id_source" do
      report = Report.build(%{reactors: [DefaultedReactor]})
      assert [artifact] = Report.of_kind(report, :reactor)
      assert artifact.id == "cratis-chronicle-discovery-report-test-defaulted-reactor"
      assert artifact.id_source == :derived
    end

    test "builds reducer artifacts, tagging an explicit id_source" do
      report = Report.build(%{reducers: [NamedReducer]})
      assert [artifact] = Report.of_kind(report, :reducer)
      assert artifact.id == "named-reducer"
      assert artifact.id_source == :explicit
    end

    test "builds declarative projection artifacts" do
      report = Report.build(%{projections: [DeclarativeProjection]})
      assert [artifact] = Report.of_kind(report, :projection)
      assert artifact.id == "cratis-chronicle-discovery-report-test-declarative-projection"
      assert artifact.id_source == :derived
    end

    test "builds read model artifacts" do
      report = Report.build(%{read_models: [SomeReadModel]})
      assert [artifact] = Report.of_kind(report, :read_model)
      assert artifact.id == "some-read-model"
    end

    test "builds one artifact per constraint definition name" do
      report = Report.build(%{constraints: [StandaloneConstraint]})
      assert [artifact] = Report.of_kind(report, :constraint)
      assert artifact.id == "UniqueValue"
      assert artifact.id_source == :explicit
    end

    test "counts and summary cover every artifact kind" do
      report = Report.build(%{event_types: [SomeEvent], reducers: [NamedReducer]})
      assert Report.count_of(report, :event_type) == 1
      assert Report.count_of(report, :reducer) == 1
      assert Report.count_of(report, :reactor) == 0
      assert Report.summary(report) =~ "1 event types"
      assert Report.summary(report) =~ "1 reducers"
    end

    test "format/1 renders every kind, even when empty" do
      report = Report.build(%{event_types: [SomeEvent]})
      rendered = Report.format(report)
      assert rendered =~ "event types (1): some-event"
      assert rendered =~ "reactors (0)"
    end

    test "not_run/0 reports has_run false and formats distinctly" do
      report = Report.not_run()
      refute report.has_run
      assert report.artifacts == []
      assert Report.format(report) =~ "not run"
      assert Report.summary(report) == "not run"
    end
  end
end
