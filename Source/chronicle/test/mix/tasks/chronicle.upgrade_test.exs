# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Mix.Tasks.Chronicle.UpgradeTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Chronicle.Upgrade

  @tag :tmp_dir
  test "rewrites a 3.x module in place and leaves the rest", %{tmp_dir: dir} do
    path = Path.join(dir, "event.ex")
    untouched = Path.join(dir, "other.ex")

    File.write!(path, """
    defmodule MyApp.Events.Opened do
      use Chronicle.Events.EventType, id: "opened"
      defstruct owner: ""
    end
    """)

    File.write!(untouched, "defmodule MyApp.Other do\nend\n")

    assert {[^path], []} = Upgrade.execute([dir, Path.join(dir, "missing")], false)

    assert File.read!(path) =~ "use Cratis.Chronicle.Events.EventType\n"
    assert File.read!(path) =~ "field :owner, :string"
  end

  @tag :tmp_dir
  test "writes nothing on a dry run", %{tmp_dir: dir} do
    path = Path.join(dir, "event.ex")
    source = "defmodule MyApp.R do\n  use Cratis.Chronicle.Reactors.Reactor\nend\n"
    File.write!(path, source)

    assert {[^path], []} = Upgrade.execute([dir], true)
    assert File.read!(path) == source
  end
end
