```elixir
defmodule MyApp.Events.TaggedMoneyWithdrawn do
  use Cratis.Chronicle.Events.EventType, id: "tagged-money-withdrawn"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.TaggedWithdrawalFeeCharged do
  use Cratis.Chronicle.Events.EventType, id: "tagged-withdrawal-fee-charged"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.TaggedWithdrawalService do
  alias MyApp.Events.TaggedMoneyWithdrawn
  alias MyApp.Events.TaggedWithdrawalFeeCharged

  def withdraw(account_id, amount, fee) do
    Cratis.Chronicle.append_many(
      account_id,
      [
        %TaggedMoneyWithdrawn{amount: amount},
        %TaggedWithdrawalFeeCharged{amount: fee}
      ],
      tags: ["withdrawal", "audit"]
    )
  end
end
```
