# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.ProjectionsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Testing.{Projections, UnsupportedProjectionOperation}

  defmodule AccountOpened do
    use Cratis.Chronicle.Events.EventType, id: "projections-account-opened"

    schema do
      field :owner_name, :string, default: nil
      field :initial_balance, :string, default: nil
    end
  end

  defmodule FundsDeposited do
    use Cratis.Chronicle.Events.EventType, id: "projections-funds-deposited"

    schema do
      field :amount, :string, default: nil
    end
  end

  defmodule AccountClosed do
    use Cratis.Chronicle.Events.EventType, id: "projections-account-closed"

    schema do
    end
  end

  defmodule UnrelatedEvent do
    use Cratis.Chronicle.Events.EventType, id: "projections-unrelated"

    schema do
    end
  end

  defmodule Account do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :owner_name, :string, default: nil
      field :balance, :integer
      field :deposit_count, :integer
    end

    @impl true
    def define(projection) do
      projection
      |> from(AccountOpened, set: [owner_name: :owner_name, balance: :initial_balance])
      |> from(FundsDeposited, add: [balance: :amount], count: :deposit_count)
      |> removed_with(AccountClosed, [])
    end
  end

  defmodule Joined do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :value, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection
      |> from(AccountOpened, set: [value: :owner_name])
      |> join(FundsDeposited, on: "accountId", set: [value: :amount])
    end
  end

  test "from/2 :set and :add/:count accumulate across events" do
    {:ok, instance} =
      Projections.apply_event(Account, nil, %AccountOpened{
        owner_name: "Alice",
        initial_balance: 10
      })

    assert %Account{owner_name: "Alice", balance: 10, deposit_count: 0} = instance

    {:ok, instance} = Projections.apply_event(Account, instance, %FundsDeposited{amount: 5})
    assert %Account{balance: 15, deposit_count: 1} = instance
  end

  test "removed_with/2 removes the instance" do
    {:ok, instance} =
      Projections.apply_event(Account, nil, %AccountOpened{owner_name: "Bob", initial_balance: 0})

    assert :removed = Projections.apply_event(Account, instance, %AccountClosed{})
  end

  test "an event the read model does not declare from/2 for leaves the instance unchanged" do
    instance = %Account{owner_name: "Carol", balance: 3}
    assert {:ok, ^instance} = Projections.apply_event(Account, instance, %UnrelatedEvent{})
  end

  test "join/2 raises UnsupportedProjectionOperation" do
    assert_raise UnsupportedProjectionOperation, ~r/declares join/, fn ->
      Projections.apply_event(Joined, nil, %AccountOpened{owner_name: "Dana", initial_balance: 0})
    end
  end
end
