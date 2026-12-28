# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Observers.StreamErrors do
  @moduledoc false

  # Classifies why a reactor or reducer observation stream ended, mirroring the
  # .NET client's KernelConnectionErrors:
  #
  #   * `:cancelled` - the client cancelled the stream itself.
  #   * `:connection_lost` - the kernel is stopping or unreachable (gRPC Unavailable).
  #   * `:session_lost` - the kernel no longer knows this client's connection id
  #     (`ClientIsNotConnected`), typically because it restarted. Retrying the same
  #     stream with the same connection id can never work; the whole client must
  #     reconnect with a new connection id.
  #   * `:connection_refused` - the kernel will not let this connection id observe
  #     (PERMISSION_DENIED, "The connection is not available to the caller."). It can still
  #     pass on the same id, so the observer retries; a refusal that lasts resets the session.
  #   * `:store_access_refused` - the kernel enforces store entitlements and this client no
  #     longer holds the access (PERMISSION_DENIED with the entitlement trailer). A new
  #     session cannot change that, so it is a failure that is not retried as a refusal.
  #   * `:failure` - anything else.

  # gRPC status codes.
  @cancelled 1
  @unavailable 14
  @permission_denied 7

  @connection_refused_detail "The connection is not available to the caller."
  @store_access_refused_detail "Access to the System event store requires administrator privileges."

  @session_lost_marker "ClientIsNotConnected"

  @type kind ::
          :cancelled
          | :connection_lost
          | :session_lost
          | :connection_refused
          | :store_access_refused
          | :failure

  @doc "Classifies the reason an observation stream ended."
  @spec classify(term()) :: kind()
  def classify(%GRPC.RPCError{status: @cancelled}), do: :cancelled
  def classify(%GRPC.RPCError{status: @unavailable}), do: :connection_lost

  def classify(%GRPC.RPCError{status: @permission_denied, message: @connection_refused_detail}),
    do: :connection_refused

  def classify(%GRPC.RPCError{status: @permission_denied, message: @store_access_refused_detail}),
    do: :store_access_refused

  def classify(%GRPC.RPCError{message: message}) do
    if session_lost?(message), do: :session_lost, else: :failure
  end

  def classify({:error, reason}), do: classify(reason)
  def classify({:shutdown, reason}), do: classify(reason)
  def classify(_reason), do: :failure

  defp session_lost?(message) when is_binary(message),
    do: String.contains?(message, @session_lost_marker)

  defp session_lost?(_message), do: false
end
