# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels.PassiveTest do
  use ExUnit.Case, async: true

  defmodule SomeEvent do
    use Cratis.Chronicle.Events.EventType, id: "passive-test-some-event"

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule ActiveReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :id, :string, default: nil
      field :name, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [id: :event_source_id, name: :name])
    end
  end

  defmodule PassiveReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel, passive: true

    schema do
      field :id, :string, default: nil
      field :name, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection
      |> from(SomeEvent, set: [id: :event_source_id, name: :name])
    end
  end

  describe "passive read models" do
    test "default read models are not passive" do
      refute ActiveReadModel.__chronicle_read_model__(:passive?)
    end

    test "read models declared with passive: true are passive" do
      assert PassiveReadModel.__chronicle_read_model__(:passive?)
    end
  end
end
