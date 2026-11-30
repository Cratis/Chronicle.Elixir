# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.PassiveTest do
  use ExUnit.Case, async: true

  defmodule SomeEvent do
    use Cratis.Chronicle.Events.EventType, id: "passive-projection-test-some-event"

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule SomeReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :id, :string, default: nil
      field :name, :string, default: nil
    end
  end

  defmodule ActiveProjection do
    use Cratis.Chronicle.Projections.Projection, model: SomeReadModel
    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [id: :event_source_id, name: :name])
    end
  end

  defmodule PassiveProjection do
    use Cratis.Chronicle.Projections.Projection, model: SomeReadModel, passive: true
    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [id: :event_source_id, name: :name])
    end
  end

  describe "passive declarative projections" do
    test "default projections are not passive" do
      refute ActiveProjection.__chronicle_projection__(:passive?)
    end

    test "projections declared with passive: true are passive" do
      assert PassiveProjection.__chronicle_projection__(:passive?)
    end
  end
end
