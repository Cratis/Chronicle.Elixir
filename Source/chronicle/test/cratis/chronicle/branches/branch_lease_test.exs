# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.BranchLeaseTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Branches.{BranchLease, InvalidBranchLease}

  test "takes milliseconds, durations and keyword lengths alike" do
    expected = %BranchLease{duration: 14_400_000, grace_period: 86_400_000}

    assert BranchLease.new(:timer.hours(4), :timer.hours(24)) == expected
    assert BranchLease.new([hour: 4], day: 1) == expected
    assert BranchLease.new(Duration.new!(hour: 4), Duration.new!(day: 1)) == expected
  end

  test "has no infinite lease" do
    assert_raise ArgumentError, fn -> BranchLease.new(:infinity, 1) end
  end

  test "refuses a duration or a grace period that is not positive" do
    assert {:error, %InvalidBranchLease{}} = BranchLease.validate(BranchLease.new(0, 1))
    assert {:error, %InvalidBranchLease{}} = BranchLease.validate(BranchLease.new(1, -1))
    assert {:error, %InvalidBranchLease{}} = BranchLease.validate(nil)
    assert {:ok, _} = BranchLease.validate(BranchLease.new(1, 1))
  end

  test "reads a time span back from every scale protobuf-net writes" do
    assert BranchLease.from_time_span(BranchLease.to_time_span(1_500)) == 1_500
    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 2, scale: :DAYS}) == 172_800_000
    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 3, scale: :HOURS}) == 10_800_000
    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 5, scale: :MINUTES}) == 300_000
    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 7, scale: :SECONDS}) == 7_000
    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 9, scale: :MILLISECONDS}) == 9

    assert BranchLease.from_time_span(%Bcl.TimeSpan{value: 1, scale: :MINMAX}) ==
             922_337_203_685_477

    assert BranchLease.from_time_span(nil) == 0
  end
end
