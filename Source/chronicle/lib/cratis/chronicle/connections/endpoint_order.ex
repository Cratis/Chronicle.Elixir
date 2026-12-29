# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.EndpointOrder do
  @moduledoc false

  # Which kernel endpoint a connection attempt tries next, as the .NET client's `ChronicleConnection` chooses it.
  #
  #   * The endpoint whose session just ended is left for last while others remain. It is the one most likely to be restarting, and a
  #     node that has just come back reports no connections, which the least-connections strategy would prefer.
  #   * An attempt tries every endpoint before it gives up, each failure falling through to the next, so one dead endpoint does not cost
  #     the attempts a live one could have served.
  #   * The endpoint that failed first in an attempt where none answered is left for last in the next attempt. Without that the
  #     endpoint a client last saw drop is also the one tried first for ever while it is down, and the client waits for it
  #     while another endpoint is up.
  #   * After an attempt where no endpoint answered, the endpoints that have not led an attempt yet lead the next one, and once every
  #     one has led the rotation starts over, so a fleet of dead endpoints is probed evenly.
  #   * A connection that is established forgets the failed attempts.
  #
  # Pure: the process that owns it decides when each thing happened.

  defstruct last_dropped: nil, last_attempt_reached_no_server: false, led: []

  @type address :: term()
  @type t :: %__MODULE__{
          last_dropped: address() | nil,
          last_attempt_reached_no_server: boolean(),
          led: [address()]
        }

  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Starts an attempt over `addresses`. Returns the endpoints that may lead it (`nil` when any may) and the order, whose rotation
  starts over when every endpoint has led.
  """
  @spec start_attempt(t(), [address()]) :: {[address()] | nil, t()}
  def start_attempt(%__MODULE__{last_attempt_reached_no_server: false} = order, _addresses),
    do: {nil, order}

  def start_attempt(order, []), do: {nil, order}

  def start_attempt(order, addresses) do
    case Enum.reject(addresses, &(&1 in order.led)) do
      [] -> {addresses, %{order | led: []}}
      not_led -> {not_led, order}
    end
  end

  @doc """
  The endpoints the next pick is made from: `restricted` (the ones that may lead) when any is still untried, else every untried one,
  without the endpoint whose session ended while others remain.
  """
  @spec pool(t(), [address()], [address()] | nil) :: [address()]
  def pool(order, untried, restricted \\ nil) do
    pool =
      case restricted && Enum.filter(restricted, &(&1 in untried)) do
        [_ | _] = leading -> leading
        _ -> untried
      end

    case Enum.reject(pool, &(&1 == order.last_dropped)) do
      others when order.last_dropped != nil and others != [] and length(pool) > 1 -> others
      _ -> pool
    end
  end

  @doc "`address` led an attempt that follows one where no endpoint answered: it has had its turn."
  @spec record_leader(t(), address()) :: t()
  def record_leader(order, nil), do: order
  def record_leader(order, address), do: %{order | led: Enum.uniq([address | order.led])}

  @doc "The session on `address` ended."
  @spec dropped(t(), address() | nil) :: t()
  def dropped(order, nil), do: order
  def dropped(order, address), do: %{order | last_dropped: address}

  @doc "An attempt reached no endpoint; `first_failed` is the one that failed first."
  @spec attempt_failed(t(), address() | nil) :: t()
  def attempt_failed(order, nil), do: %{order | last_attempt_reached_no_server: true}

  def attempt_failed(order, first_failed),
    do: %{order | last_dropped: first_failed, last_attempt_reached_no_server: true}

  @doc "An attempt reached an endpoint: the failed attempts are forgotten."
  @spec attempt_succeeded(t()) :: t()
  def attempt_succeeded(order), do: %{order | last_attempt_reached_no_server: false, led: []}
end
