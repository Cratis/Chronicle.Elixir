# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.DefinitionTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Projections.Definition

  defmodule ItemAdded do
    use Cratis.Chronicle.Events.EventType
    schema(do: field(:item_id, :string))
  end

  test "refuses a whole-projection setting inside children" do
    assert_raise ArgumentError, ~r/no_auto_map applies to the whole projection/, fn ->
      Definition.new(nil)
      |> Definition.children(:items, [identified_by: :item_id], fn items ->
        items |> Definition.from(ItemAdded) |> Definition.no_auto_map()
      end)
    end
  end

  test "a definition maps something only once something is added" do
    refute Definition.mappings?(Definition.new(SomeModel))
    assert Definition.mappings?(Definition.new(SomeModel) |> Definition.from(ItemAdded))
  end
end
