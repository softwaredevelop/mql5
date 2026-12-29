---
name: mql5-ea-trading-safety
description: Expert Advisor implementation standards, order execution validation, netting/hedging safety, magic number isolation, SL/TP validation, and institutional financial caution rules. Use when designing, writing, modifying, or auditing Expert Advisors or trade execution modules.
---

# Expert Advisor Essentials & Trading Safety

## EA Essentials

- Every EA has a **magic number** unless explicitly excluded. Set it in `CTrade` and filter positions/orders by **symbol, magic, type, ticket, and account mode**.
- Respect **netting vs. hedging**. Do not rely on `PositionSelect(symbol)` when multiple positions may need separate management.
- `OrderSend`: check both the function return **and** `MqlTradeResult.retcode`. `CTrade`: inspect `ResultRetcode()` and `ResultComment()`.
- Before trading or modifying: check volume min/max/step, free margin, tick size/value, stops level, freeze level, spread, trade mode, and terminal/account/program trade permissions.
- Validate SL/TP side, minimum distance, freeze level, Bid/Ask, digits, and tick-size normalization (`SYMBOL_TRADE_TICK_SIZE`).
- **Never close or modify positions that do not belong to the EA.**
- Trailing stop / breakeven: modify only when the new SL is valid **and** improves protection. No per-tick modification spam.

## Trading Safety & Financial Caution

Never create code that:

- hides trading activity, masks losses, or falsifies history;
- disables safeguards without explicit instruction;
- sends account/trade/personal data externally without permission;
- stores secrets, credentials, or tokens in source files;
- presents martingale, grid, averaging, or high leverage as risk-free.

Never create an EA that trades **without Stop Loss** unless the user explicitly requests it. If SL is intentionally absent, warn explicitly about the risk.

Never promise profit or risk-free behavior. State clearly that the code implements the requested logic, requires testing and out-of-sample validation, and that backtests do not guarantee future results.
