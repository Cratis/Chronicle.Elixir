# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.ProjectionsChildrenAndContextTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Events.EventContext
  alias Cratis.Chronicle.Identity
  alias Cratis.Chronicle.Testing.{Projections, UnsupportedProjectionOperation}

  defmodule Opened do
    use Cratis.Chronicle.Events.EventType, id: "children-context-opened"

    schema do
      field :name, :string
      field :from, :string
    end
  end

  defmodule Renamed do
    use Cratis.Chronicle.Events.EventType, id: "children-context-renamed"

    schema do
      field :name, :string
    end
  end

  defmodule Tagged do
    use Cratis.Chronicle.Events.EventType, id: "children-context-tagged"

    schema do
      field :tag, :string
    end
  end

  defmodule Untagged do
    use Cratis.Chronicle.Events.EventType, id: "children-context-untagged"

    schema do
      field :tag, :string
    end
  end

  defmodule Tag do
    use Cratis.Chronicle.Schema

    schema do
      field :label, :string
      field :added_by, :string
    end
  end

  defmodule Document do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :name, :string
      field :title, :string
      field :created_at, :datetime
      field :from, :datetime
      field :created_by, :string
      field :kind, :string
      field :sequence, :integer
      field :phase, {:enum, [:draft, :published]}
      field :changes, :integer
      field :tags, {:list, Tag}
    end

    @impl true
    def define(projection) do
      projection
      |> from(Opened,
        set: [
          title: {:value, "Opened"},
          created_at: :occurred,
          created_by: {:caused_by, :name},
          kind: {:event_context, "EventType.Id"},
          sequence: "$eventContext(SequenceNumber)",
          phase: {:value, :draft},
          from: :from
        ]
      )
      |> from(Renamed, set: [title: "$value(Renamed)"])
      |> from_every(add: [changes: 1])
      |> children(:tags, [identified_by: :label], fn tags ->
        tags
        |> from(Tagged, key: :tag, set: [added_by: {:caused_by, :name}])
        |> removed_with(Untagged, key: :tag)
      end)
    end
  end

  defp context(sequence, occurred \\ ~U[2026-03-01 12:00:00Z]) do
    %EventContext{
      sequence_number: sequence,
      occurred: occurred,
      caused_by: Identity.new("sub-1", "Alice"),
      event_type: %{id: "children-context-opened", generation: 1}
    }
  end

  defp project(events) do
    events
    |> Enum.with_index()
    |> Enum.reduce(nil, fn {event, sequence}, instance ->
      {:ok, next} = Projections.apply_event(Document, instance, event, "d-1", context(sequence))
      next
    end)
  end

  test "the context supplies occurred, who caused the event and context properties" do
    document = project([%Opened{name: "A", from: "2026-04-01T00:00:00Z"}])

    assert document.created_at == ~U[2026-03-01 12:00:00Z]
    assert document.created_by == "Alice"
    assert document.kind == "children-context-opened"
    assert document.sequence == 0
  end

  test "a constant is set as text and becomes the type of the field" do
    document = project([%Opened{name: "A"}, %Renamed{name: "B"}])

    assert document.title == "Renamed"
    assert document.phase == :draft
  end

  test "an ISO 8601 string from the event becomes a datetime" do
    assert project([%Opened{from: "2026-04-01T00:00:00Z"}]).from == ~U[2026-04-01 00:00:00Z]
  end

  test "from_every applies to every event" do
    assert project([%Opened{}, %Renamed{name: "B"}, %Tagged{tag: "x"}]).changes == 3
  end

  test "a child is added by its key, with its own mappings" do
    document = project([%Opened{}, %Tagged{tag: "x"}, %Tagged{tag: "y"}])

    assert [%Tag{label: "x", added_by: "Alice"}, %Tag{label: "y"}] = document.tags
  end

  test "an event for a child that is already there updates it instead of adding another" do
    assert [%Tag{label: "x"}] = project([%Opened{}, %Tagged{tag: "x"}, %Tagged{tag: "x"}]).tags
  end

  test "a child is removed with its key" do
    document = project([%Opened{}, %Tagged{tag: "x"}, %Tagged{tag: "y"}, %Untagged{tag: "x"}])

    assert [%Tag{label: "y"}] = document.tags
  end

  test "an event that only has a child mapping does not create the read model" do
    assert {:ok, nil} =
             Projections.apply_event(Document, nil, %Tagged{tag: "x"}, "d-1", context(0))
  end

  test "what comes from the context raises without a context" do
    assert_raise UnsupportedProjectionOperation, ~r/event context/, fn ->
      Projections.apply_event(Document, nil, %Opened{}, "d-1")
    end
  end
end
