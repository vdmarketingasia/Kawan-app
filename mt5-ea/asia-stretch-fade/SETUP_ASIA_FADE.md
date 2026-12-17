# Asia Stretch Fade EA: setup and tweak guide

**Use it on a demo account first.** By default the EA refuses to run on a real account.

## 1. What the EA does
1. **Reference price.** At **01:00 UTC** (Asia session) it notes gold's opening price.
2. **Signal.** Every 15 minutes until 06:00 UTC it checks how far the price has moved from that opening price, measured in ATR. ATR is the average size of a 1-hour candle over the last 24 hours.
   - Price **1.5 ATR or more below** the reference → **BUY**, expecting a bounce back up.
   - Price **1.5 ATR or more above** the reference → **SELL**, expecting a drop back down.
3. **Limit.** It takes **at most 1 trade a day**, the first signal only.
4. **Exit.** The stop loss and take profit are both 3 × ATR away. **Anything still open at 07:00 UTC is closed** before London opens, so it never holds overnight.

On the chart it draws the reference line (gold) and the buy and sell levels (blue and red dashes) for each day. It also shows a status panel.

## 2. Backtest of these exact rules
- **Data:** gold 1-minute bars, Jan 2021 – Nov 2026.
- **Costs:** $0.15 spread + $7/lot commission + slippage.
- **Risk:** 1% per trade.

| Year | 2021 | 2022 | 2023 | 2024 | 2025 | 2026* |
|---|---|---|---|---|---|---|
| Result | +2.3% | +0.6% | +4.0% | +0.9% | +1.2% | −5.3% |

\*2026 is up to Nov 13.

- **Overall:** 528 trades (about 1 every 3 days), 52.8% winners.
- **Return:** about **+0.7% a year**, worst drop −7%.
- **Exits:** 94% of trades close at the 07:00 time exit; few reach the stop or target.
- **5-loss pause:** it would have skipped only 5 trades and changed nothing. The longest losing streak was 8.

**Be honest with yourself:** this is a small edge, not a money machine. 2026 was a losing year. The goal of the demo is to see whether it holds up with your broker's real prices.

## 3. Install (about 5 minutes)
1. In MT5: **File → Open Data Folder → MQL5 → Experts**. Copy `Asia_Stretch_Fade_EA.mq5` into that folder.
2. Open **MetaEditor** (F4), open the file and press **Compile (F7)**. It should say "0 errors". I could not compile it here, so if you see errors, send me a screenshot and I'll fix them.
3. In MT5, open an **XAUUSD chart** (any timeframe; M15 is easiest to watch). Drag the EA from the Navigator onto the chart.
4. Tick **Allow Algo Trading**, then press the **Algo Trading** button on the toolbar so it turns green.
5. Check the panel at the top-left: it should say **DEMO** and show "server offset" as **2.0h or 3.0h** (most gold brokers). If it shows something else, tell me.

## 4. Settings explained
| Setting | Default | What it means |
|---|---|---|
| AllowRealAccount | false | Demo only. Keep it false until the demo shows profit. |
| GMTMode | AUTO | Reads your broker's time offset automatically when live. The Strategy Tester always uses the two settings below. |
| ServerGMTOffsetWinter / ServerUsesUSDST | 2 / true | Your broker's time zone. Most gold brokers are UTC+2 in winter and UTC+3 in summer. |
| SessionStartHourUTC | 1 | The reference price is taken at 01:00 UTC. |
| LastEntryHourUTC | 6 | No new signals after 06:00 UTC. |
| ExitHourUTC | 7 | Closes everything at 07:00 UTC. |
| Trade Monday…Friday | all true | Switches individual weekdays on or off. |
| ATRPeriodH1 | 24 | How many 1-hour candles are used to measure the average move. |
| **StretchATR** | **1.5** | How far price must stretch before trading. Bigger means fewer, more extreme trades. |
| MaxTradesPerDay | 1 | As tested. |
| StopATR / TargetATR | 3.0 / 3.0 | Stop loss and take profit distance in ATR. A TargetATR of 0 means no take profit (time exit only). |
| TargetAtReference | false | Take profit at the 01:00 price instead. |
| BreakEvenAtR / TrailATR | 0 / 0 | "Ride the wave" options. Off because they're untested. |
| LotMode | RISK_PERCENT | Lot size worked out from RiskPercent. Choose LOT_FIXED to use FixedLot instead. |
| RiskPercent | 1.0 | Money lost if the stop is hit, as % of equity. On $10,000 that's $100; the stop is usually $30–60 away, so about 0.02–0.04 lot. |
| FixedLot | 0.01 | Used only in LOT_FIXED mode. |
| MaxLot | 0.10 | A hard cap on size, whatever happens. |
| MaxSpreadUSD | 0.50 | Skips the trade if the spread is wider than this. |
| PauseAfterLosses / PauseDays | 5 / 2 | Your rule: after 5 losses in a row, rest for 2 days. |
| MaxDailyLossPercent | 3 | No new trades for the rest of the day after a 3% loss. |
| UseNewsFilter | true | Skips a trade 30 minutes before or after high-impact USD or CNY news, using the MT5 calendar. Works only live or on demo, not in the Strategy Tester. |
| WriteCSVLog | true | Saves every signal, skip, open and close in `MQL5\Files` (Common folder): `AsiaFade_<login>_XAUUSD.csv`. **Send me this file every week.** |

## 5. First check: the Strategy Tester (optional but useful)
1. **View → Strategy Tester**. Choose Expert `Asia_Stretch_Fade_EA`, symbol **XAUUSD**, any timeframe (M15).
2. **Model:** "Every tick based on real ticks". Choose dates 2024.01.01 – 2026.11.13 and a deposit of 10,000 USD.
3. In **Inputs**, set ServerGMTOffsetWinter and ServerUsesUSDST to match your broker. GMTMode doesn't matter in the tester.
4. Run it, then send me the **Backtest** report tab and the **Graph** tab as screenshots.

I'll compare it with my trade list, `asia_fade_backtest_trades.csv` (UTC times). The trades should match day by day. Small differences come from your broker's prices.

## 6. Demo test plan (2–3 months)
- Let it run on the demo account every weekday. Asia is 01:00–07:00 UTC, which is **09:00–15:00 if your local time is UTC+8** (adjust for your time zone). The PC (or a VPS) must be on during those hours.
- Each week, send me the CSV log. I'll check:
  - entries and exits against what the backtest would have done on the same days;
  - your real spread and slippage;
  - win rate and average result against the backtest (52.8% winners, about +0.01R per trade).
- About 1 trade every 3 days means roughly **20–25 trades in 2–3 months**. That's still a small sample, so we judge carefully.

## 7. How we tweak it, one change at a time
These are the rules, so we don't fool ourselves:
1. You suggest a change. **I test it first on 6 years of data** (2021–2023 and 2024–2026 separately).
2. We keep it **only if it helps in both periods**, not just one.
3. Then it goes into the EA as a new version, and we run it on demo again.

Changes I've already tested (one at a time, all else default; returns per year):

| Change | 2021–23 | 2024–26 | Verdict |
|---|---|---|---|
| **Default** | +2.3% | −0.9% | baseline |
| StretchATR 2.0 (fewer, bigger stretches) | +1.4% | **+1.6%** | **only change that improved 2024–26 without hurting both periods. Best first candidate.** |
| StretchATR 1.75 | +1.0% | +0.3% | small improvement in 2024–26 |
| StretchATR 1.0 / 1.25 | +0.3% / +0.6% | −5.1% / −1.7% | worse |
| Stop 4 × ATR | +1.5% | −0.2% | smaller drops, about the same overall |
| Stop 1.5 or 2 × ATR | | −4.3% / −3.5% | worse |
| No take profit / 1.5 ATR / TP at reference | +1.8 / +1.6 / +2.0% | −1.1 / −1.2 / −1.6% | no help |
| Exit at 08:00 / 09:00 / 10:00 UTC | +3.2 / +4.1 / +4.6% | −1.6 / −2.5 / −1.7% | better before 2024, worse after, so not reliable |
| Exit at 06:00 UTC | +1.7% | −1.1% | no help |
| ATR period 48 | +1.5% | −0.2% | slightly smoother |
| Skip Tuesdays | +1.4% | 0.0% | probably luck |
| Skip any other weekday | | | no help |

My suggestion: run the default on demo first, so we can confirm the EA does exactly what the backtest does. After that, try **StretchATR = 2.0** as the first tweak.

## 8. Safety rules (please keep these)
- **Demo first.** Move to real money only after the demo has made money over at least 2–3 months, and then start at **0.01 lot**.
- **Never risk money you can't afford to lose.** Expected return is small: about +1% a year in the backtest.
- **Don't send your account password** to me or anyone else. The EA runs inside your MT5, so I never need it.
