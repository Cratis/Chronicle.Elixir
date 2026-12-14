# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.ScheduledEvent do
  @moduledoc """
  An event to append when it is due, committed together with the events of an
  `Cratis.Chronicle.EventSequences.EventLog.append_many_with_schedules/3` or not at all.

    * `:key` - the key of the schedule, unique in the event sequence. A pending schedule of the same
      key is replaced; the same content again changes nothing
    * `:due` - when the event is appended (`DateTime`). A time in the past is appended as soon as the
      kernel delivers it
    * `:event` - the `Cratis.Chronicle.EventSequences.EventForEventSourceId` to append, routed as any
      event of an append is. Its idempotency key is not used: the kernel appends it once by the key

  ## Example

      ScheduledEvent.new("trial:vessel-1", ends_at, "vessel-1", %TrialExpired{ends_at: iso})
  """

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId

  @enforce_keys [:key, :due, :event]
  defstruct [:key, :due, :event]

  @type t :: %__MODULE__{key: String.t(), due: DateTime.t(), event: EventForEventSourceId.t()}

  @doc "Builds a scheduled event for an event source from the event and the options of an entry."
  @spec new(String.t(), DateTime.t(), String.t(), struct(), keyword()) :: t()
  def new(key, %DateTime{} = due, event_source_id, event, entry_opts \\ [])
      when is_binary(key) and is_binary(event_source_id) do
    %__MODULE__{
      key: key,
      due: due,
      event:
        struct(
          EventForEventSourceId,
          [event_source_id: event_source_id, event: event] ++ entry_opts
        )
    }
  end
end
