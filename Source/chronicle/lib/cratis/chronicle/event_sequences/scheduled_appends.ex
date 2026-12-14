# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.ScheduledAppends do
  @moduledoc """
  Results and helpers of scheduled appends. See
  `Cratis.Chronicle.EventSequences.EventLog.schedule_append/4`.
  """

  alias Cratis.Chronicle.Connections.AppendCompatibility

  @capability "scheduled-appends"
  @append_capability "append-with-schedules"

  defmodule ScheduleResult do
    @moduledoc """
    The result of scheduling an append.

      * `:status` - `:scheduled` (a new schedule, or a new revision that replaced a pending one),
        `:already_scheduled` (the same content is already pending; nothing changed),
        `:delivering` (the key is being delivered and cannot be replaced; try again afterwards)
        or `:rejected`
      * `:revision` - the revision now stored for the key; `0` when rejected
      * `:errors` - why the append was rejected, when it was
    """
    @enforce_keys [:status, :revision]
    defstruct [:status, :revision, errors: []]

    @type t :: %__MODULE__{
            status: :scheduled | :already_scheduled | :delivering | :rejected,
            revision: non_neg_integer(),
            errors: [String.t()]
          }

    @doc "Whether the event will be appended when it is due: scheduled now, or already."
    @spec scheduled?(t()) :: boolean()
    def scheduled?(%__MODULE__{status: status}), do: status in [:scheduled, :already_scheduled]
  end

  defmodule CancelResult do
    @moduledoc """
    The result of cancelling a scheduled append.

    `:status` is `:cancelled`, `:not_found`, `:delivered` (the event is in the event sequence),
    `:delivering` (too late to cancel), `:failed` or `:already_cancelled`.
    """
    @enforce_keys [:status]
    defstruct [:status]

    @type t :: %__MODULE__{
            status:
              :cancelled | :not_found | :delivered | :delivering | :failed | :already_cancelled
          }

    @doc "Whether the schedule is guaranteed never to append its event: cancelled now or earlier."
    @spec cancelled?(t()) :: boolean()
    def cancelled?(%__MODULE__{status: status}), do: status in [:cancelled, :already_cancelled]
  end

  @doc false
  def capability, do: @capability

  @doc false
  def append_capability, do: @append_capability

  @doc false
  @spec require_support(GRPC.Channel.t()) :: :ok | {:error, :scheduled_appends_not_supported}
  def require_support(channel), do: check_capability(channel, @capability)

  @doc false
  @spec require_append_support(GRPC.Channel.t()) ::
          :ok | {:error, :scheduled_appends_not_supported}
  def require_append_support(channel), do: check_capability(channel, @append_capability)

  defp check_capability(channel, capability) do
    case AppendCompatibility.capabilities(channel) do
      {:ok, capabilities} ->
        if capability in capabilities, do: :ok, else: {:error, :scheduled_appends_not_supported}

      {:error, _reason} ->
        {:error, :scheduled_appends_not_supported}
    end
  end

  @doc false
  def schedule_status(:Scheduled), do: :scheduled
  def schedule_status(:AlreadyScheduled), do: :already_scheduled
  def schedule_status(:SCHEDULE_APPEND_STATUS_Delivering), do: :delivering
  def schedule_status(:Rejected), do: :rejected

  @doc false
  def cancel_status(:CANCEL_SCHEDULED_APPEND_STATUS_Cancelled), do: :cancelled
  def cancel_status(:NotFound), do: :not_found
  def cancel_status(:CANCEL_SCHEDULED_APPEND_STATUS_Delivered), do: :delivered
  def cancel_status(:CANCEL_SCHEDULED_APPEND_STATUS_Delivering), do: :delivering
  def cancel_status(:CANCEL_SCHEDULED_APPEND_STATUS_Failed), do: :failed
  def cancel_status(:AlreadyCancelled), do: :already_cancelled
end
