# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Mix.Tasks.Chronicle.IdsTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Chronicle.Ids

  defmodule ModelDefined do
    use Cratis.Chronicle.Events.EventType

    schema do
      field :kind, :string
    end
  end

  defmodule Model do
    use Cratis.Chronicle.ReadModels.ReadModel, id: "Model"

    schema do
      field :kind, :string
    end
  end

  test "marks a pinned id that differs from its derived id as movable" do
    entries = Ids.entries(%{event_types: [ModelDefined], read_models: [Model]})

    assert [
             %{kind: :event_type, id: "model-defined", source: :derived},
             %{kind: :read_model, id: "Model", source: :explicit, derived: "model"}
           ] = entries
  end

  test "requires --otp-app" do
    assert {output, 2} = Ids.execute([])
    assert output =~ "--otp-app is required"
  end
end
