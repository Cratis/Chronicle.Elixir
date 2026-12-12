# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.BranchLease do
  @moduledoc """
  The lease a branch is held by, in milliseconds.

    * `:duration` — how long the branch lives after it was started or last renewed
    * `:grace_period` — how long an expired branch stays, read-only, before it is purged

  Both are required: there is no default and no upper limit, because only the application knows
  how long its work needs. A branch is warned about during the last fifth of its lease, is
  read-only once the lease ran out, and can still be renewed or merged until the grace period
  ends; then it is purged.

      BranchLease.new(:timer.hours(4), :timer.hours(24))
      BranchLease.new([hour: 4], [day: 1])
      BranchLease.new(Duration.new!(hour: 4), Duration.new!(day: 1))
  """

  alias Cratis.Chronicle.Branches.InvalidBranchLease

  @type t :: %__MODULE__{duration: integer(), grace_period: integer()}

  @enforce_keys [:duration, :grace_period]
  defstruct [:duration, :grace_period]

  # .NET ticks are 100 nanoseconds.
  @ticks_per_millisecond 10_000
  # TimeSpan.MaxValue / MinValue, in milliseconds.
  @max_milliseconds div(9_223_372_036_854_775_807, @ticks_per_millisecond)
  @min_milliseconds -@max_milliseconds

  @doc """
  Creates a lease.

  Each length is milliseconds, or anything `Kernel.to_timeout/1` takes except `:infinity`: a
  `Duration` or a keyword list such as `[hour: 4]`.
  """
  @spec new(timeout_like, timeout_like) :: t()
        when timeout_like: integer() | Duration.t() | keyword()
  def new(duration, grace_period),
    do: %__MODULE__{
      duration: to_milliseconds(duration),
      grace_period: to_milliseconds(grace_period)
    }

  @doc """
  Returns `{:ok, lease}` when both the duration and the grace period are positive, or
  `{:error, %InvalidBranchLease{}}`.
  """
  @spec validate(t() | term()) :: {:ok, t()} | {:error, InvalidBranchLease.t()}
  def validate(%__MODULE__{duration: duration, grace_period: grace_period} = lease)
      when is_integer(duration) and duration > 0 and is_integer(grace_period) and
             grace_period > 0,
      do: {:ok, lease}

  def validate(%__MODULE__{duration: duration, grace_period: grace_period}),
    do: {:error, %InvalidBranchLease{duration: duration, grace_period: grace_period}}

  def validate(_), do: {:error, %InvalidBranchLease{duration: nil, grace_period: nil}}

  @doc false
  @spec to_time_span(integer()) :: struct()
  def to_time_span(milliseconds) when is_integer(milliseconds),
    do: %Bcl.TimeSpan{value: milliseconds * @ticks_per_millisecond, scale: :TICKS}

  @doc false
  # protobuf-net writes a TimeSpan in the coarsest scale that holds it exactly.
  @spec from_time_span(map() | nil) :: integer()
  def from_time_span(nil), do: 0

  def from_time_span(%{value: value, scale: scale}) when is_integer(value) do
    case scale do
      scale when scale in [:DAYS, 0] -> value * 86_400_000
      scale when scale in [:HOURS, 1] -> value * 3_600_000
      scale when scale in [:MINUTES, 2] -> value * 60_000
      scale when scale in [:SECONDS, 3] -> value * 1_000
      scale when scale in [:MILLISECONDS, 4] -> value
      scale when scale in [:TICKS, 5] -> div(value, @ticks_per_millisecond)
      scale when scale in [:MINMAX, 15] -> min_max(value)
      _ -> 0
    end
  end

  def from_time_span(_), do: 0

  defp min_max(1), do: @max_milliseconds
  defp min_max(-1), do: @min_milliseconds
  defp min_max(_), do: 0

  defp to_milliseconds(value) when is_integer(value), do: value

  defp to_milliseconds(:infinity),
    do: raise(ArgumentError, "a branch lease cannot be infinite; give it a length")

  defp to_milliseconds(value), do: to_timeout(value)
end
