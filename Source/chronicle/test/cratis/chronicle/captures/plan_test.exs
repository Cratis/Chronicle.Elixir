# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Captures.PlanTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Captures
  alias Cratis.Chronicle.Captures.CaptureDetails

  @declaration "capture Rates\n  source api"

  defp held(status, declaration \\ @declaration),
    do: %CaptureDetails{id: "x", name: "Rates", declaration: declaration, status: status}

  test "a capture the kernel does not hold is saved, and started when it should run" do
    assert Captures.plan(nil, @declaration, false) == [:save]
    assert Captures.plan(nil, @declaration, true) == [:save, :start]
  end

  test "a running capture with the same declaration is left alone" do
    assert Captures.plan(held(:started), @declaration, true) == []
  end

  test "a stopped capture with the same declaration is only started when it should run" do
    assert Captures.plan(held(:stopped), @declaration, true) == [:start]
    assert Captures.plan(held(:stopped), @declaration, false) == []
  end

  test "a running capture whose declaration changed is stopped before it is saved" do
    changed = held(:started, "capture Rates\n  source events")
    assert Captures.plan(changed, @declaration, true) == [:stop, :save, :start]
    assert Captures.plan(changed, @declaration, false) == [:stop, :save]
  end

  test "a stopped capture whose declaration changed is saved without stopping it" do
    changed = held(:stopped, "capture Rates\n  source events")
    assert Captures.plan(changed, @declaration, true) == [:save, :start]
  end
end
