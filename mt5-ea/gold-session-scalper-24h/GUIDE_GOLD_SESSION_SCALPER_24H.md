# Gold Session Scalper 24H: full rules, settings and tweak guide

EA file: `Gold_Session_Scalper_24H.mq5` (version 2.10). Symbol: **XAUUSD only**. Chart timeframe: any; the EA reads M15 and H1 by itself.

> **Demo first.** The EA refuses to run on a real account unless you set `AllowRealAccount = true`. Run it on demo for at least 2–3 months before thinking about real money.

## Your rules (v2.10)

| Your rule | How the EA does it |
|---|---|
| Max loss **1.5%** per trade | Every module risks 1.5% (`AsiaRiskPercent`, `NYRiskPercent`), and `MaxRiskPercentPerTrade = 1.5` caps all of them |
| Max profit **3×** the max loss | `UseFixedRewardRisk = true`, `RewardRiskRatio = 3.0`: take profit = 3 × the stop distance on every trade |
| Different lot sizes | Lot = 1.5% of equity ÷ stop distance, so a wide stop means a small lot and a tight stop a bigger lot |
| Buy and sell | Both modules trade both ways |
| Stop after 3 losses in a row for 24 hours | `PauseAfterLosses = 3`, `PauseHours = 24` |
| Your account leverage is **5×** | `MaxLeverage = 4.5`: a position is never worth more than 4.5 × equity, so the broker never refuses it for lack of margin |
| Hold minutes to hours | Asia: 1 to 6 hours. New York: 15 minutes to about 6 hours. Everything is closed the same day |

---

## 1. The idea in one paragraph

Gold behaves differently in each trading session, so the EA runs **one strategy per session**:

- **Asia (quiet):** gold tends to drift back toward where the session opened, so the EA **fades** big moves away from the 01:00 UTC price.
- **London:** the first two hours often make a strong move. The EA can buy the **pullback** of that move. This module is in the EA but **switched off**, because it lost money in every test.
- **New York:** the US open brings trend days. The EA **follows the trend** and buys a pullback to the 20 EMA in an uptrend, or sells one in a downtrend.

Every trade has a stop loss and take profit from the start, and every trade is closed the same day. **Nothing is held overnight.**

---

## 2. Daily timeline

| UTC | UTC+8 (MY/SG) | What the EA does |
|---|---|---|
| 01:00 | 09:00 | **ASIA** sets its reference price (open of the 01:00 M15 bar) |
| 01:00–06:00 | 09:00–14:00 | **ASIA** checks each closed M15 bar for a stretch; max 1 trade |
| 07:00 | 15:00 | **ASIA** closes any open trade |
| 07:00–09:00 | 15:00–17:00 | **LONDON** (off) measures the opening move |
| 09:00 | 17:00 | **LONDON** (off) places its limit order |
| 13:00 | 21:00 | **LONDON** (off) deletes an unfilled order |
| 14:00–17:00 | 22:00–01:00 | **NEW YORK** checks each closed M15 bar for a trend pullback; max 1 trade |
| 16:00 | 00:00 | **LONDON** (off) closes any open trade |
| 20:45 | 04:45 | **NEW YORK** closes any open trade |
| 20:45–01:00 | 04:45–09:00 | **No trading.** Daily rollover has the widest spreads |

The hours stay fixed in UTC all year. Your local clock time doesn't change unless your country uses daylight saving time.

---

## 3. MODULE 1: ASIA stretch fade (ON, 1.5% risk)

**Rules, step by step**
1. **Reference price** = the **open** of the M15 bar that starts at **01:00 UTC**.
2. **Yardstick** = **ATR(24) on H1** (Wilder's average true range), from H1 bars that have already closed.
3. At the close of every M15 bar that **starts between 01:00 and 05:45 UTC**:
   - close **below** reference − **2.0 × ATR** → **BUY** at market;
   - close **above** reference + **2.0 × ATR** → **SELL** at market.
4. Only the **first** signal of the day counts. If a filter skips it, there is no second chance that day. That's how the backtest works too.
5. **Stop loss** = 3.0 × ATR from entry. **Take profit** = 9.0 × ATR from entry (3 × the stop, your 1:3 rule).
6. **Time exit:** anything still open at **07:00 UTC** is closed. 98% of trades end this way: a 9 × ATR move in a few Asia hours almost never happens, so the take profit is a ceiling, and most trades close with a small win or loss at 07:00.

**Settings**

| Input | Default | Meaning |
|---|---|---|
| `AsiaEnabled` | true | Module on/off |
| `AsiaRiskPercent` | 1.5 | % of equity lost if the stop is hit |
| `AsiaStartHour` | 1 | Hour (UTC) of the reference bar |
| `AsiaLastEntryHour` | 6 | No new signals from bars starting at/after this hour |
| `AsiaExitHour` | 7 | Close time (UTC) |
| `AsiaATRPeriodH1` | 24 | ATR length on H1 |
| `AsiaStretchATR` | **2.0** | How far price must stretch (× ATR) to trade. The earlier EA used 1.5; 2.0 tested better in both periods |
| `AsiaStopATR` | 3.0 | Stop distance (× ATR) |
| `AsiaTargetATR` | 3.0 | Only used if `UseFixedRewardRisk = false` (then 0 = no target) |
| `AsiaTargetAtReference` | false | Only used if `UseFixedRewardRisk = false`: target at the reference price (tested worse) |

**Backtest (1.5% risk, 1:3):** 249 trades in 6 years (about 1 every 6 trading days), 51.8% winners, **+2.0% a year**, worst drop −4.8%.

| 2021 | 2022 | 2023 | 2024 | 2025 | 2026* |
|---|---|---|---|---|---|
| +5.2% | −2.0% | +1.9% | +1.6% | +5.7% | −0.7% |

---

## 4. MODULE 2: LONDON Fibonacci pullback (OFF)

**Rules, step by step**
1. Measure the **high and low from 07:00 to 09:00 UTC** (M15 bars 07:00 … 08:45).
2. At 09:00, the move must be bigger than **4.0 × ATR(20) on M15**. If not, there's no trade that day.
3. **Direction:** up if the 08:45 bar closed above the 07:00 open, down if below.
4. Place a **limit order** at the **61.8% retracement** of the move: a buy limit in an up move, a sell limit in a down move.
5. **Stop** at the **100% retracement** (the start of the move). **Target** = 1.0 × the stop distance.
6. If price is already past the level at 09:00, it enters at market, the same as the backtest.
7. An unfilled order is deleted at **13:00 UTC**. An open trade is closed at **16:00 UTC**.

| Input | Default | Meaning |
|---|---|---|
| `LonEnabled` | **false** | Off because every tested version lost money |
| `LonRiskPercent` | 1.5 | Risk if you switch it on |
| `LonImpulseStartHour` / `LonImpulseEndHour` | 7 / 9 | Window that defines the move |
| `LonATRPeriodM15` | 20 | ATR length on M15 |
| `LonImpulseATR` | 4.0 | Minimum move size (× ATR) |
| `LonFibLevel` | 0.618 | Entry retracement |
| `LonStopFib` | 1.0 | Stop retracement (must be bigger than `LonFibLevel`) |
| `LonTargetR` | 1.0 | Only used if `UseFixedRewardRisk = false` |
| `LonOrderUntilHour` | 13 | Delete the unfilled order at this hour |
| `LonExitHour` | 16 | Close time |

**Backtest at your rules (1.5%, 1:3):** 157 trades, 26.1% winners, **−7.9% a year**, worst drop −49%. At 1% risk and a 1R target it was −1.2% a year. It lost money in both 2021–2023 and 2024–2026 in all 13 versions tested (section 9).

---

## 5. MODULE 3: NEW YORK EMA trend pullback (ON, 1.5% risk)

**Rules, step by step (M15 bars, checked at each bar close)**
1. **Trend on M15:** EMA 20 above EMA 50 for an uptrend, below it for a downtrend.
2. **Trend on H1:** the last closed H1 bar is above EMA 50, and EMA 50 is higher than it was 3 bars ago. Mirror rule for a downtrend. Both timeframes must agree.
3. **Pullback signal (uptrend):** the previous M15 bar's low touched or went below EMA 20, and the bar that just closed is **bullish** (close > open) and **closes above** EMA 20 → **BUY** at market. Mirror rule for sells.
4. Only M15 bars that **start between 14:00 and 16:45 UTC** count. Max **1 signal a day**.
5. **Stop** = 2.5 × ATR(14) on M15. **Target** = 3 × the stop distance (3R, your 1:3 rule).
6. **Time exit** at **20:45 UTC**. 61% of trades end this way, 33% at the stop and 5% at the 3R target.

| Input | Default | Meaning |
|---|---|---|
| `NYEnabled` | true | Module on/off |
| `NYRiskPercent` | **1.5** | Your max loss per trade. Most of its profit came in the 2024–2026 gold rally |
| `NYStartHour` / `NYEndHour` | 14 / 17 | Entry window (UTC) |
| `NYExitHour` / `NYExitMinute` | 20 / 45 | Close time |
| `NYFastEMA` / `NYSlowEMA` | 20 / 50 | M15 trend and pullback EMAs |
| `NYTrendEMAH1` | 50 | H1 trend EMA |
| `NYUseH1Trend` | true | Require H1 agreement |
| `NYATRPeriodM15` | 14 | ATR length on M15 |
| `NYStopATR` | 2.5 | Stop distance (× ATR) |
| `NYTargetR` | 3.0 | Only used if `UseFixedRewardRisk = false` |
| `NYMaxTradesPerDay` | 1 | Signals allowed per day |

**Backtest (1.5% risk, 1:3):** 814 trades, 47.9% winners, **+20.4% a year**, worst drop −19.4%.

| 2021 | 2022 | 2023 | 2024 | 2025 | 2026* |
|---|---|---|---|---|---|
| +16.5% | +26.4% | −4.5% | +34.2% | +26.7% | +23.9% |

**Be careful with this one.** I chose the 14:00–17:00 window after looking at all 6 years, so the backtest flatters it. The 12:00–17:00 window, which is almost the same idea, lost 8% a year in 2021–2023. Treat this module as something to prove on demo.

---

## 6. Rules for the whole EA

| Rule | Input | Default |
|---|---|---|
| Demo only | `AllowRealAccount` | false |
| Magic numbers | `MagicBase` | 26121700 (+1 Asia, +2 London, +3 New York) |
| Lot size mode | `LotMode` | risk % (or `LOT_FIXED` with `FixedLot` 0.01) |
| Max risk per trade | `MaxRiskPercentPerTrade` | 1.5% (caps every module) |
| Take profit rule | `UseFixedRewardRisk` / `RewardRiskRatio` | true / 3.0 (TP = 3 × stop) |
| Max lot per trade | `MaxLot` | 1.00 |
| Max leverage | `MaxLeverage` | 4.5× equity (your account is 5×; 4.5 leaves room for margin) |
| Too small for min lot | `SkipIfBelowMinLot` | skip the trade |
| Max spread | `MaxSpreadUSD` | $0.50 |
| Stop must be ≥ 3 × spread | `MinStopToSpread` | 3.0 |
| Pause after losses in a row | `PauseAfterLosses` / `PauseHours` | **3 losses in a row → 24 hours off** (counted from the last loss) |
| Daily loss limit | `MaxDailyLossPercent` | 3% → no new trades that day, London order deleted |
| Max open trades together | `MaxOpenPositions` | 2 |
| News filter | `UseNewsFilter`, `NewsCurrencies`, `NewsMinutesBefore/After` | on, USD + CNY, 30 min before and after |
| Close before news | `CloseBeforeNews` | off |
| Trading days | `TradeMonday` … `TradeFriday` | all on |
| Safety close | built in | any trade older than 20 hours is closed |

The losing-streak pause, daily loss limit, max open trades and news filter are **your safety rules**. Only the pause was tested: on the backtest trades, 3 losses → 24 hours off skipped 51 trades and gave **+24.5% a year with a worst drop of −15.0%**, against +22.8% and −18.9% with no pause (the old 5 losses → 48 hours gave +24.8% and −17.1%). The other rules are not in the backtest, so on demo they can skip a few trades the backtest took.

**Broker time.** `GMTMode = GMT_AUTO` reads your broker's offset live. In the Strategy Tester it uses `ServerGMTOffsetWinter` (usually 2) and `ServerUsesUSDST` (usually true). Check the panel: it shows "UTC now" and the offset. If the UTC time there is wrong, every session will be at the wrong hour.

**Lot size example.** $10,000 demo account, risk 1.5% = $150. Asia: if ATR(H1) is $8, the stop is $24 per ounce, so 150 / (24 × 100 oz) = 0.06 lot, and the take profit is $72 away. New York: if ATR(M15) is $5, the stop is $12.50, so 150 / (12.5 × 100) = 0.12 lot, take profit $37.50 away. So the lot changes every trade but the loss at the stop is about $150 and the win at the target about $450.

**Leverage (your account is 5×).** With gold near $3,900, 1 lot = 100 oz ≈ $390,000. At 4.5× a $10,000 account can hold at most $45,000 of gold, about **0.11 lot**. A 0.5% move at full 5× is 2.5% of the account, as you said. Turned around: for a 1.5% loss the stop must be at least 0.33% of the price (about **$13** at $3,900). New York's stop is tighter than that on about 13% of trades. On those the EA uses the 4.5× lot, so the loss at the stop is a bit under 1.5%. Asia's stops are wider (median 0.9% of price) and never hit the cap. On a $1,000 account the lot can fall below the 0.01 minimum, and those trades are skipped.

---

## 7. Backtest of the defaults (Asia + New York, 1.5% risk each, 1:3)

Data: 1-minute gold bars from Jan 2021 to Nov 13, 2026, about 2 million bars. Costs: **$0.15 spread + $7/lot commission + $0.03 slippage**. Each trade enters on the minute after its signal, and the stop is checked before the target. The full trade list is in `gss24_backtest_trades.csv`.

| | Trades | Win % | Per year | Worst drop |
|---|---|---|---|---|
| **Both modules** | **1,063** (≈3.5/week) | 48.8% | **+22.8%** | **−18.9%** |
| Same with a $0.30 spread | 1,062 | 47.9% | +18.3% | −22.0% |
| Same with $0.15 spread and no commission | 1,063 | | +25.0% | −17.3% |
| **Default, position capped at 4.5× equity** | 1,063 | | **+22.7%** | **−17.1%** |

| 2021 | 2022 | 2023 | 2024 | 2025 | 2026* |
|---|---|---|---|---|---|
| +22.6% | +23.9% | −2.6% | +36.3% | +33.9% | +23.1% |

\* 2026 runs to Nov 13.

**What to expect, honestly:**
- At 1.5% risk a trade the swings are big. The worst drop was **−19%**, and 5–8 losses in a row (−7.5% to −12%) will happen.
- Almost all the profit is New York, and most of that came in 2024–2026, when gold rallied hard. 2023 lost money.
- I chose the 14:00 New York start after looking at all 6 years, so the backtest flatters it. The real result will be **lower**: real fills, requotes and news spikes cost more.
- The 3R target is rarely reached (5% of New York trades). Most trades close at the session end with a partial win or loss. The 1:3 rule caps the win; it doesn't make 3R wins common.

### How these two were picked: what I tested under your rules

1. **Chart analysis (2021–2026, 1-minute gold).** On 1, 5, 15, 60 and 240-minute bars, the next bar's direction is not predictable from the last one (correlation about 0). Random entries with a 1:3 stop and target hit the target 24–26% of the time, which is exactly chance for 1:3. The first hour of each session continues in the same direction only 48–50% of the time, and breaks of the Asia range hold 49–51%. 13:00–16:00 UTC has twice the range of other hours, but no hour has a reliable up or down drift.
2. **1,236 strategy settings** at 1.5% risk with a 3R target: breakouts (Donchian, pre-New York bracket, previous day high/low), pullbacks on several timeframes, volatility expansion, RSI(2), MACD, Turtle Soup and more, holding from 1 minute to the session end.
3. **Spread decides everything for short holds.** The 1-minute strategies made +84% to +169% a year with zero spread, but lose 96–99% of the account at a $0.15 spread. Their break-even spread is about $0.02, which no broker gives on gold.
4. **Fair test.** Picking the best setting of each family on 2021–2023 gave +16.7% a year there, then **−6.7% a year** on 2024–2026. The pre-New York bracket looked good until I simulated it as a real one-cancels-other order: then it was profitable in only 2 of 6 years.
5. **Result:** the only setups that kept making money with a real spread, under your 1.5% / 1:3 rules, are the two modules already in this EA. So v2.10 keeps their entries and changes only the risk and the take profit.

---

## 8. Install and connect to your MT5 demo

1. In MT5: **File → Open Data Folder → MQL5 → Experts**. Copy `Gold_Session_Scalper_24H.mq5` there.
2. Open **MetaEditor** (F4), open the file and press **F7 (Compile)**. It should say **0 errors**. If not, send me a screenshot.
3. In MT5, log in to your **demo** account. Open an **XAUUSD** chart (any timeframe; M15 is easiest to watch).
4. **Tools → Options → Expert Advisors:** tick **Allow algorithmic trading**. To use the news filter, also make sure the economic calendar is on (Tools → Options → Community/Calendar, depending on version).
5. Drag the EA from **Navigator → Expert Advisors** onto the chart. In **Common**, tick *Allow Algo Trading*. In **Inputs**, keep the defaults the first time.
6. Turn the **Algo Trading** button in the toolbar green. The panel appears top-left and should say **DEMO**.
7. **Leave MT5 running from 09:00 to 05:00 (UTC+8)**, or use a VPS. Asia trades 09:00–15:00 and New York 22:00–04:45 (UTC+8).

**Optional Strategy Tester check:** View → Strategy Tester, choose the EA, XAUUSD, M15, *Every tick based on real ticks*, dates 2024.01.01–2026.11.13, deposit 10000. Run it and send me the **Backtest** and **Graph** tabs. I'll compare the trades with `gss24_backtest_trades.csv` (times there are UTC).

---

## 9. Tweak results: what each change did

Each row changes **one** setting and keeps the others at default. "Both periods up?" asks whether it made money in 2021–2023 **and** 2024–2026. That's the minimum bar for keeping a change. Costs: $0.15 spread + commission + slippage.

> These tables were run on the **v2.00** defaults (Asia target 3 × ATR, New York target 2R) at 1% risk. Percentages grow about 1.5× at your 1.5% risk. The NY row `NYTargetR 3.0` is the setting v2.10 now uses.

### ASIA (1% risk)

| Setting | Trades | Win % | 2021–23 %/yr | 2024–26 %/yr | Worst drop | Both periods up? |
|---|---|---|---|---|---|---|
| **DEFAULT (stretch 2.0)** | 249 | 51.8 | +1.4 | +1.7 | -3.3% | yes |
| AsiaStretchATR 1.5 (old EA) | 528 | 53.0 | +2.2 | -0.9 | -6.4% | no |
| AsiaStretchATR 1.75 | 367 | 51.0 | +1.1 | +0.2 | -4.5% | yes |
| AsiaStretchATR 2.25 | 175 | 53.7 | +1.3 | +0.3 | -2.8% | yes |
| AsiaStretchATR 2.5 | 117 | 54.7 | +0.7 | +0.2 | -3.3% | yes |
| AsiaStopATR 2.0 (target same) | 249 | 51.8 | +2.2 | +1.1 | -5.6% | yes |
| AsiaStopATR 4.0 (target same) | 249 | 52.2 | +1.0 | +1.9 | -2.4% | yes |
| AsiaTargetATR 0 (time exit only) | 249 | 51.8 | +1.1 | +1.5 | -3.3% | yes |
| AsiaTargetATR 1.5 | 249 | 51.8 | +1.1 | +0.6 | -3.4% | yes |
| AsiaExitHour 6 | 248 | 51.6 | +1.8 | +1.7 | -4.5% | yes |
| AsiaExitHour 8 | 249 | 55.4 | +1.3 | +1.9 | -3.0% | yes |
| AsiaExitHour 9 | 249 | 55.8 | +1.8 | +2.6 | -3.5% | yes |
| AsiaLastEntryHour 4 | 140 | 57.9 | +1.8 | +1.6 | -5.0% | yes |
| AsiaLastEntryHour 5 | 181 | 52.5 | +1.7 | +1.2 | -4.4% | yes |
| AsiaStartHour 0 | 291 | 52.6 | +1.2 | -0.3 | -7.3% | no |
| AsiaATRPeriodH1 14 | 257 | 49.0 | +1.2 | -0.5 | -4.2% | no |
| AsiaATRPeriodH1 48 | 248 | 53.6 | +1.5 | +2.6 | -3.2% | yes |
| skip Monday | 188 | 53.2 | +0.8 | +2.0 | -3.4% | yes |
| skip Tuesday | 195 | 51.3 | +1.4 | +1.1 | -2.9% | yes |
| skip Wednesday | 199 | 51.8 | +0.9 | +1.7 | -3.2% | yes |
| skip Thursday | 204 | 50.0 | +1.1 | +1.0 | -2.9% | yes |
| skip Friday | 210 | 52.9 | +1.5 | +0.9 | -3.7% | yes |

Most changes stay positive, which is a good sign the edge isn't one lucky number. It's small, though. Candidates worth a demo test: `AsiaExitHour 9` and `AsiaATRPeriodH1 48`.

### NEW YORK (1% risk, v2.00 defaults)

| Setting | Trades | Win % | 2021–23 %/yr | 2024–26 %/yr | Worst drop | Both periods up? |
|---|---|---|---|---|---|---|
| **DEFAULT (14–17, stop 2.5, 2R)** | 816 | 48.4 | +1.9 | +17.6 | -19.2% | yes |
| NYStopATR 1.5 | 818 | 43.2 | -0.3 | +23.8 | -27.2% | no |
| NYStopATR 2.0 | 816 | 46.7 | +5.5 | +19.5 | -14.2% | yes |
| NYStopATR 3.0 | 815 | 50.4 | +4.7 | +21.5 | -15.2% | yes |
| NYTargetR 1.0 | 817 | 53.7 | -0.4 | +17.0 | -15.2% | no |
| NYTargetR 1.5 | 817 | 49.6 | +0.5 | +16.9 | -19.4% | yes |
| NYTargetR 3.0 | 814 | 47.9 | +8.3 | +19.6 | -13.1% | yes |
| NY hours 12–17 | 1100 | 42.6 | -8.1 | +19.2 | -42.2% | no |
| NY hours 13–17 | 1023 | 43.0 | -10.3 | +17.5 | -38.8% | no |
| NY hours 14–16 | 709 | 48.7 | +2.1 | +17.8 | -17.1% | yes |
| NY hours 14–18 | 891 | 48.3 | +3.6 | +15.5 | -16.9% | yes |
| NY hours 15–17 | 593 | 47.4 | -4.7 | +2.5 | -24.0% | no |
| NYMaxTradesPerDay 2 | 845 | 47.8 | -0.7 | +17.6 | -23.7% | no |
| NYUseH1Trend false | 1026 | 47.6 | +1.5 | +17.0 | -26.1% | yes |
| NY exit 19:00 | 818 | 48.9 | +0.8 | +13.1 | -18.2% | yes |
| NY exit 17:00 | 814 | 49.6 | +2.8 | +14.1 | -11.5% | yes |

Starting at 12:00 or 13:00 UTC turns 2021–2023 into big losses, so the **14:00 start matters**. That's right after the US stock market opens, at 13:30 UTC in summer and 14:30 UTC in winter. `NYTargetR 3.0` is now the default (your 1:3 rule). Next candidate worth a demo test: `NYStopATR 2.0`.

### LONDON (1% risk; the module is OFF)

| Setting | Trades | Win % | 2021–23 %/yr | 2024–26 %/yr | Worst drop | Both periods up? |
|---|---|---|---|---|---|---|
| DEFAULT (0.618, stop 1.0, 1R, 4 ATR) | 158 | 50.0 | -0.6 | -1.8 | -13.1% | no |
| LonFibLevel 0.382 | 239 | 46.4 | -2.3 | -4.6 | -32.2% | no |
| LonFibLevel 0.5 | 195 | 45.6 | -1.9 | -6.4 | -31.1% | no |
| LonFibLevel 0.786 | 112 | 49.1 | -0.7 | -2.3 | -12.2% | no |
| LonStopFib 0.886 | 158 | 48.1 | -3.6 | -1.9 | -20.9% | no |
| LonStopFib 1.272 | 158 | 47.5 | -2.7 | -1.3 | -18.8% | no |
| LonTargetR 0.5 | 158 | 65.8 | -0.8 | -2.1 | -13.9% | no |
| LonTargetR 2.0 | 158 | 29.7 | -2.1 | -8.9 | -33.2% | no |
| LonImpulseATR 2.0 | 920 | 51.2 | -9.7 | +6.3 | -37.4% | no |
| LonImpulseATR 3.0 | 479 | 51.4 | -4.3 | +2.8 | -24.4% | no |
| LonImpulseATR 5.0 | 46 | 47.8 | +0.1 | -1.1 | -8.2% | no |
| LonOrderUntilHour 11 | 101 | 51.5 | +1.5 | -1.7 | -7.2% | no |
| LonOrderUntilHour 15 | 211 | 49.3 | -3.2 | -0.5 | -18.3% | no |

Not one version made money in both periods, so leave it off.

---

### Idea tested: bigger lots when the win chance is higher (not used)

The idea: trade only when the win chance is above 60%, and use a bigger lot above 70% and 80%. Tested with `backtest/win_chance_test.py`. A model was fitted on 2021–2023 using momentum, volatility, the day's range, hour and weekday, then checked on 2024–2026.

| Model said | New York, actual win on 2024–26 | Asia, actual win on 2024–26 |
|---|---|---|
| below 50% | 50% (259 trades) | 51% (73) |
| 60–70% | 65% (23) | 50% (18) |
| 70–80% | 50% (4) | 64% (14) |
| 80%+ | 67% (3) | 61% (46) |

- On new data, "80%" turned out to be about 60%, and "70%" to be 50–64%. Bigger lots on those trades would be bets on a chance that isn't real.
- New York had only about 30 such trades in 3 years. A "60% or nothing" rule would leave almost nothing to trade.
- Win rate and target size trade places. Same New York entries: a 3R target wins 48% (+0.10R a trade), 1R wins 54% (+0.06R), 0.5R wins 65% (+0.03R), 0.3R wins 75% (+0.01R). A higher win rate made **less** money.
- With a 1:3 target, chance alone gives about 25% winners. A 60% win rate at 1:3 would mean +1.4R a trade, far beyond anything found.
- On a $1,000 account with 5× leverage, 0.01 lot is already the largest allowed, so there is no bigger lot to step up to.

### How the "20% a month" accounts do it: grid and martingale (tested, not used)

Most gold EAs and signals that show +20% a month add to a losing trade instead of closing it. A **grid** adds the same lot every $X against you. A **martingale** adds a bigger lot each time. Either way, the whole basket closes at a small profit when price bounces. Tested with `backtest/grid_martingale_test.py`, Jan 2021 – Nov 2026, starting with $1,000 and 0.01 lot per $1,000, broker leverage 1:500, reloading $1,000 after each wipe-out:

| Strategy | Months at +20% or more | Median month | $1,000 accounts wiped out | Money put in |
|---|---|---|---|---|
| Grid: +0.01 lot every $10 against, close at +$5 | 36 of 71 | +20.1% | 46 | $47,000 |
| Martingale: lot ×1.5 every $5 against, close at +$3 | 34 of 71 | +6.9% | 155 | $156,000 |
| Martingale: lot ×2 every $5 against, close at +$3 | 32 of 71 | −7.5% | 223 | $224,000 |

A typical grid account doubled to about $2,400, then one long one-way move wiped it out. At your 5× leverage it is worse: the account can't afford the extra levels, and the plain grid was wiped out 11 times. These are simplified tests, so treat the counts as a rough guide.

**With your limits (each group of trades stopped at −1.5% of equity, 24 hours off after 3 losing groups)** the grid and martingale lost money in every version tested. Their wins are small (a $3–5 target is about 0.3–0.5% of $1,000) and the loss is now 1.5%, so they need about 75–80% winners to break even. They won 48–78%. At 5× leverage, $1,000 fell to about $320–390, worst drop about −70%. At 1:500 every version fell below $10. Script: `backtest/grid_martingale_limits_test.py 5` (or `500`).

## 10. How we tweak it (one change at a time)

1. **Pick one change** from the tables above, or a new idea.
2. **I test it first** on the 6 years of data with `backtest/tweak_tests.py`. It must make money in **both** 2021–2023 and 2024–2026 and must not make the worst drop much bigger.
3. **Change only that input** in MT5 (EA properties → Inputs) and write down the date.
4. **Run it on demo for at least 4 weeks** (≈15 trades), and send me the log file each week.
5. **Keep it** only if the demo result is in line with the backtest. **Undo it** if it's clearly worse.

Don't change several settings at once, and don't change things after one bad week. A 5-loss streak is normal for this EA.

**The log file** is at `MQL5\Files\Common\GSS24_<account>_XAUUSD.csv`. In MT5: File → Open Data Folder, go up one level to the *Common* folder, then *Files*. It records every signal, skipped signal (with the reason), order, open and close, with UTC time, module, price, stop, target, lots, spread and equity.

---

## 11. Known limits

- 1-minute bars can't show what happens inside a minute. Stops are assumed hit before targets in the same minute, which is the cautious choice.
- The backtest uses a fixed $0.15 spread. Real spreads widen around news and the daily rollover. That's why the EA has the spread and news filters, and why the $0.30 test is included.
- The news filter uses MT5's built-in calendar, which isn't available in the Strategy Tester.
- The EA has not been compiled on this side (no MetaTrader here). Report any compile error and it will be fixed.
- Past results don't guarantee future results. This is a demo experiment, not financial advice.

## 12. Files

| File | What it is |
|---|---|
| `Gold_Session_Scalper_24H.mq5` | The EA |
| `GUIDE_GOLD_SESSION_SCALPER_24H.md` | This guide |
| `gss24_backtest_trades.csv` | Every backtest trade (UTC times, module, direction, result in R, exit reason), including the London module's for reference |
| `backtest/` | The test code (`engine.py`, `mods.py`, `defaults_test.py`, `tweak_tests.py`), the tweak results (`tweaks.csv`) and `get_data.sh` to download the gold data |
