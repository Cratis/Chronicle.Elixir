# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.ScheduledAppend do
  @moduledoc """
  The state of a scheduled append: an event Chronicle appends when it is due.

  See `Cratis.Chronicle.EventSequences.EventLog.schedule_append/4`.

    * `:key` - the key of the schedule, unique in the event sequence
    * `:revision` - the revision of the key; it increases each time the key is scheduled again
    * `:event_source_id` - the event source the event is appended to
    * `:event_type` - the event type, as its identifier and generation
    * `:due` - when the event is due to be appended
    * `:state` - `:pending`, `:delivering`, `:delivered`, `:cancelled` or `:failed`
    * `:scheduled_at` - when this revision was scheduled
    * `:attempts` - the deliveries that were refused
    * `:next_attempt` - when delivery is tried next, while it is pending
    * `:ended_at` - when it was delivered, cancelled or failed
    * `:sequence_number` - the sequence number the event got, once delivered
    * `:last_error` - the most recent refusal
  """

  alias Cratis.Chronicle.Contracts.Sequences.ScheduledAppendSnapshotResponse

  @enforce_keys [:key, :revision, :event_source_id, :event_type, :due, :state]
  defstruct [
    :key,
    :revision,
    :event_source_id,
    :event_type,
    :due,
    :state,
    :scheduled_at,
    :attempts,
    :next_attempt,
    :ended_at,
    :sequence_number,
    :last_error
  ]

  @type state :: :pending | :delivering | :delivered | :cancelled | :failed

  @type t :: %__MODULE__{
          key: String.t(),
          revision: non_neg_integer(),
          event_source_id: String.t(),
          event_type: String.t(),
          due: DateTime.t() | nil,
          state: state(),
          scheduled_at: DateTime.t() | nil,
          attempts: non_neg_integer() | nil,
          next_attempt: DateTime.t() | nil,
          ended_at: DateTime.t() | nil,
          sequence_number: non_neg_integer() | nil,
          last_error: String.t() | nil
        }

  @doc false
  @spec from_wire(ScheduledAppendSnapshotResponse.t()) :: t()
  def from_wire(%ScheduledAppendSnapshotResponse{
        Key: key,
        Revision: revision,
        EventSourceId: event_source_id,
        EventType: event_type,
        Due: due,
        State: state,
        ScheduledAt: scheduled_at,
        Attempts: attempts,
        NextAttempt: next_attempt,
        EndedAt: ended_at,
        SequenceNumber: sequence_number,
        LastError: last_error
      }) do
    %__MODULE__{
      key: key,
      revision: revision,
      event_source_id: event_source_id,
      event_type: event_type,
      due: instant(due),
      state: state(state),
      scheduled_at: instant(scheduled_at),
      attempts: attempts,
      next_attempt: instant(next_attempt),
      ended_at: instant(ended_at),
      sequence_number: sequence_number(state, sequence_number),
      last_error: blank_to_nil(last_error)
    }
  end

  @doc false
  @spec state_to_wire(state() | nil) :: atom()
  def state_to_wire(nil), do: :Any
  def state_to_wire(:pending), do: :SCHEDULED_APPEND_STATE_FILTER_Pending
  def state_to_wire(:delivering), do: :SCHEDULED_APPEND_STATE_FILTER_Delivering
  def state_to_wire(:delivered), do: :SCHEDULED_APPEND_STATE_FILTER_Delivered
  def state_to_wire(:cancelled), do: :SCHEDULED_APPEND_STATE_FILTER_Cancelled
  def state_to_wire(:failed), do: :SCHEDULED_APPEND_STATE_FILTER_Failed

  defp state(:SCHEDULED_APPEND_STATE_Pending), do: :pending
  defp state(:SCHEDULED_APPEND_STATE_Delivering), do: :delivering
  defp state(:SCHEDULED_APPEND_STATE_Delivered), do: :delivered
  defp state(:SCHEDULED_APPEND_STATE_Cancelled), do: :cancelled
  defp state(:SCHEDULED_APPEND_STATE_Failed), do: :failed

  defp instant(nil), do: nil
  defp instant(%{Value: ""}), do: nil

  defp instant(%{Value: value}) do
    case DateTime.from_iso8601(value) do
      {:ok, instant, _offset} -> instant
      {:error, _reason} -> nil
    end
  end

  # The wire carries an absent sequence number as zero before delivery; only a delivered schedule has one.
  defp sequence_number(:SCHEDULED_APPEND_STATE_Delivered, number), do: number
  defp sequence_number(_state, _number), do: nil

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value
end
