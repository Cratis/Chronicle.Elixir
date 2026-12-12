# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.RehearsalNameTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Branches.{InvalidRehearsalName, RehearsalName}

  doctest RehearsalName

  for name <- ["Staging", "q", "Load-test-2", String.duplicate("a", 32)] do
    test "accepts #{inspect(name)}" do
      assert {:ok, unquote(name)} = RehearsalName.validate(unquote(name))
    end
  end

  for name <- [
        "",
        "2fast",
        "-staging",
        "staging_1",
        "stå",
        String.duplicate("a", 33),
        "Production",
        "MAIN",
        nil
      ] do
    test "refuses #{inspect(name)}" do
      assert {:error, %InvalidRehearsalName{}} = RehearsalName.validate(unquote(name))
    end
  end
end
