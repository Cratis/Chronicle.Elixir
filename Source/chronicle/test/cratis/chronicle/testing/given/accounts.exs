# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.Given.Accounts do
  @moduledoc "Accounts, to specify the scenarios against: events, a projected read model, a reducer and a reactor."

  defmodule AccountOpened do
    use Cratis.Chronicle.Events.EventType, id: "scenario-account-opened"

    # An account is opened once.
    unique_event_type(
      name: "scenario-account-opened-once",
      message: "The account is already open."
    )

    schema do
      field :owner_name, :string, default: nil
      field :initial_balance, :integer
    end
  end

  defmodule FundsDeposited do
    use Cratis.Chronicle.Events.EventType, id: "scenario-funds-deposited"

    schema do
      field :amount, :string, default: nil
    end
  end

  defmodule WelcomeSent do
    use Cratis.Chronicle.Events.EventType, id: "scenario-welcome-sent"

    schema do
    end
  end

  defmodule Account do
    @moduledoc "Built by a projection."
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :owner_name, :string, default: nil
      field :balance, :integer
    end

    @impl true
    def define(projection) do
      projection
      |> from(AccountOpened, set: [owner_name: :owner_name, balance: :initial_balance])
      |> from(FundsDeposited, add: [balance: :amount])
    end
  end

  defmodule Balance do
    @moduledoc "Built by a reducer."
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :balance, :integer
    end
  end

  defmodule BalanceReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: Balance

    @impl true
    def reduce(%AccountOpened{initial_balance: balance}, nil, _context),
      do: %Balance{balance: balance}

    def reduce(%FundsDeposited{amount: amount}, balance, _context),
      do: %{balance | balance: balance.balance + amount}
  end

  defmodule WelcomeReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @impl true
    def handle(%AccountOpened{}, _context), do: {:ok, %WelcomeSent{}}
  end

  defmodule FailingReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @impl true
    def handle(%FundsDeposited{}, _context), do: {:error, :the_ledger_is_closed}
  end

  def event_types, do: [AccountOpened, FundsDeposited, WelcomeSent]
end
