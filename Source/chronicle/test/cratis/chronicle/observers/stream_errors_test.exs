# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Observers.StreamErrorsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Observers.StreamErrors

  @client_is_not_connected "Exception was thrown by handler. ClientIsNotConnected: Client 'abc' is not connected."

  test "a refused connection id is a lost session" do
    error = %GRPC.RPCError{status: 2, message: @client_is_not_connected}

    assert StreamErrors.classify(error) == :session_lost
  end

  test "a lost session wrapped in an error tuple is still a lost session" do
    error = %GRPC.RPCError{status: 2, message: @client_is_not_connected}

    assert StreamErrors.classify({:error, error}) == :session_lost
  end

  test "an unavailable kernel is a lost connection" do
    assert StreamErrors.classify(%GRPC.RPCError{status: 14, message: "unavailable"}) ==
             :connection_lost
  end

  test "a cancelled stream is cancelled" do
    assert StreamErrors.classify(%GRPC.RPCError{status: 1, message: "cancelled"}) == :cancelled
  end

  test "any other gRPC error is a failure" do
    assert StreamErrors.classify(%GRPC.RPCError{status: 13, message: "internal"}) == :failure
  end

  test "a reason that is not a gRPC error is a failure" do
    assert StreamErrors.classify(:normal) == :failure
    assert StreamErrors.classify(:closed) == :failure
  end

  describe "a permission-denied stream" do
    test "the kernel's refusal of the connection is a refused connection" do
      error = %GRPC.RPCError{status: 7, message: "The connection is not available to the caller."}

      assert StreamErrors.classify(error) == :connection_refused
      assert StreamErrors.classify({:error, error}) == :connection_refused
    end

    test "the kernel's refusal of store access is not a refused connection" do
      error = %GRPC.RPCError{
        status: 7,
        message: "Access to the System event store requires administrator privileges."
      }

      assert StreamErrors.classify(error) == :store_access_refused
    end

    test "any other permission-denied error is a failure" do
      assert StreamErrors.classify(%GRPC.RPCError{status: 7, message: "nope"}) == :failure
    end

    test "the same words with another status are a failure" do
      error = %GRPC.RPCError{
        status: 13,
        message: "The connection is not available to the caller."
      }

      assert StreamErrors.classify(error) == :failure
    end
  end

  describe "the kernel's answers that mean the session is gone" do
    test "ClientIsNotConnected in any status is a lost session" do
      for status <- [2, 9, 13, 14 + 0] do
        kind =
          StreamErrors.classify(%GRPC.RPCError{status: status, message: @client_is_not_connected})

        # Unavailable is a transient loss of the connection, whatever the message says; every other status is a lost session.
        assert kind == if(status == 14, do: :connection_lost, else: :session_lost)
      end
    end

    test "a shutdown wrapping a refusal is still a refusal" do
      error = %GRPC.RPCError{status: 7, message: "The connection is not available to the caller."}

      assert StreamErrors.classify({:shutdown, error}) == :connection_refused
    end
  end
end
