//+------------------------------------------------------------------+
//|                                   Gold_Session_Scalper_24H.mq5   |
//|  GOLD (XAUUSD) intraday EA that covers the whole trading day     |
//|  with one module per session. Demo-first. Nothing held overnight.|
//|                                                                  |
//|  All times are UTC. The EA converts your broker's server time.   |
//|                                                                  |
//|  MODULE 1  ASIA  (01:00-07:00)  Stretch fade                      |
//|     Reference = open of the 01:00 M15 bar. When a closed M15 bar  |
//|     ends more than AsiaStretchATR x ATR(H1) away from it, trade   |
//|     back toward it. Market order, 1 trade a day, close at 07:00.  |
//|  MODULE 2  LONDON (07:00-16:00) Fibonacci pullback               |
//|     Measure the 07:00-09:00 move. If it is bigger than            |
//|     LonImpulseATR x ATR(M15), place a limit order at the          |
//|     LonFibLevel retracement, stop past LonStopFib, target in R.   |
//|     Order expires LonOrderUntilHour, trade closes LonExitHour.    |
//|  MODULE 3  NEW YORK (14:00-20:45) EMA trend pullback              |
//|     M15 EMA20 above EMA50 and the H1 trend up (H1 close above a   |
//|     rising EMA50): buy the first bullish M15 bar that closes back |
//|     above EMA20 after touching it. Mirror for sells. Market       |
//|     order, stop NYStopATR x ATR(M15), target NYTargetR x stop.    |
//|  20:45-01:00 UTC: no trading (rollover, widest spreads).          |
//|                                                                  |
//|  YOUR RULES (v2.1): max loss 1.5% per trade, take profit = 3x the |
//|  stop distance (1:3) on every module. Lot size changes per trade  |
//|  so the stop always costs 1.5% of equity.                         |
//|  Backtest of these defaults on 1-minute gold, Jan 2021-Nov 2026,  |
//|  $0.15 spread + $7/lot commission + $0.03 slippage:               |
//|    Asia                   249 trades  +2.0%/yr  worst drop -4.8%  |
//|    New York               814 trades +20.4%/yr  worst drop -19%   |
//|    Both together         1063 trades +22.8%/yr  worst drop -19%   |
//|    Both, position capped at 4.5x equity: +22.7%/yr, drop -17%     |
//|    Both, with the 3-losses -> 24h pause: +24.5%/yr, drop -15%     |
//|    London (OFF)           lost money in every version tested      |
//|  This is NOT a proven winner. Run it on DEMO and compare.         |
//+------------------------------------------------------------------+
#property copyright "Custom build"
#property version   "2.10"
#property description "Gold Session Scalper 24H: Asia stretch fade + London Fibonacci pullback + New York EMA pullback. Demo first."

#include <Trade\Trade.mqh>

enum ENUM_LOT_MODE { LOT_RISK_PERCENT = 0, LOT_FIXED = 1 };
enum ENUM_GMT_MODE { GMT_AUTO = 0, GMT_MANUAL = 1 };

input group "1. Safety"
input bool   AllowRealAccount      = false;   // Allow a REAL account (false = demo only)
input long   MagicBase             = 26121700;// Magic numbers: base+1 Asia, base+2 London, base+3 New York
input string TradeComment          = "GSS24";

input group "2. Broker time -> UTC"
input ENUM_GMT_MODE GMTMode        = GMT_AUTO; // AUTO = read from the server live (tester always uses MANUAL)
input int    ServerGMTOffsetWinter = 2;       // Server offset from UTC in winter (most gold brokers: 2)
input bool   ServerUsesUSDST       = true;    // Server adds +1h in US summer time (most brokers: true)

input group "3. Days"
input bool   TradeMonday           = true;
input bool   TradeTuesday          = true;
input bool   TradeWednesday        = true;
input bool   TradeThursday         = true;
input bool   TradeFriday           = true;

input group "3b. Your rules: risk and reward"
input double MaxRiskPercentPerTrade = 1.5;    // Hard cap: no trade ever risks more than this % of equity
input bool   UseFixedRewardRisk    = true;    // true = every take profit is RewardRiskRatio x the stop distance
input double RewardRiskRatio       = 3.0;     // Take profit = this x stop (3.0 = profit 3x the max loss)

input group "4. ASIA module: stretch fade (tested)"
input bool   AsiaEnabled           = true;
input double AsiaRiskPercent       = 1.5;     // % of equity lost if the stop is hit (capped by MaxRiskPercentPerTrade)
input int    AsiaStartHour         = 1;       // Reference = open of the M15 bar starting at this hour (UTC)
input int    AsiaLastEntryHour     = 6;       // Signals only from M15 bars that start before this hour
input int    AsiaExitHour          = 7;       // Close any Asia trade at this hour
input int    AsiaATRPeriodH1       = 24;      // Wilder ATR period on H1
input double AsiaStretchATR        = 2.0;     // Distance from the reference that triggers a trade (x ATR)
input double AsiaStopATR           = 3.0;     // Stop loss (x ATR)
input double AsiaTargetATR         = 3.0;     // Take profit (x ATR, 0 = none) - only used when UseFixedRewardRisk = false
input bool   AsiaTargetAtReference = false;   // Instead: take profit at the reference price (tested: worse)

input group "5. LONDON module: Fibonacci pullback (lost in tests - OFF)"
input bool   LonEnabled            = false;
input double LonRiskPercent        = 1.5;
input int    LonImpulseStartHour   = 7;       // Impulse is measured from this hour...
input int    LonImpulseEndHour     = 9;       // ...to this hour (order placed at this time)
input int    LonATRPeriodM15       = 20;      // Wilder ATR period on M15
input double LonImpulseATR         = 4.0;     // Impulse must be bigger than this x ATR(M15)
input double LonFibLevel           = 0.618;   // Limit order at this retracement (0.5 / 0.618)
input double LonStopFib            = 1.0;     // Stop at this retracement (0.886 / 1.0 = start of the move)
input double LonTargetR            = 1.0;     // Take profit = this x stop distance - only used when UseFixedRewardRisk = false
input int    LonOrderUntilHour     = 13;      // Delete the unfilled limit order at this hour
input int    LonExitHour           = 16;      // Close a London trade at this hour

input group "6. NEW YORK module: EMA trend pullback"
input bool   NYEnabled             = true;
input double NYRiskPercent         = 1.5;
input int    NYStartHour           = 14;      // Signals from M15 bars that start at/after this hour...
input int    NYEndHour             = 17;      // ...and before this hour
input int    NYExitHour            = 20;      // Close a New York trade at NYExitHour:NYExitMinute
input int    NYExitMinute          = 45;
input int    NYFastEMA             = 20;      // M15 fast EMA (pullback line)
input int    NYSlowEMA             = 50;      // M15 slow EMA
input int    NYTrendEMAH1          = 50;      // H1 trend EMA (must agree and be rising/falling over 3 bars)
input bool   NYUseH1Trend          = true;
input int    NYATRPeriodM15        = 14;
input double NYStopATR             = 2.5;     // Stop loss (x ATR M15)
input double NYTargetR             = 3.0;     // Take profit = this x stop distance - only used when UseFixedRewardRisk = false
input int    NYMaxTradesPerDay     = 1;

input group "7. Position size"
input ENUM_LOT_MODE LotMode        = LOT_RISK_PERCENT;
input double FixedLot              = 0.01;    // Lot size for every module when LotMode = LOT_FIXED
input double MaxLot                = 1.00;    // Never trade more than this (at 1.5% risk a $10k account needs up to ~0.3 lot)
input double MaxLeverage           = 4.5;     // Position value / equity cap. Your account is 5x: 4.5 leaves margin room
input bool   SkipIfBelowMinLot     = true;    // Risk mode: skip (true) or trade the minimum lot (false) if size < min lot

input group "8. Cost filters"
input double MaxSpreadUSD          = 0.50;    // Skip if spread is wider than this (price units)
input double MinStopToSpread       = 3.0;     // Skip if stop distance < this x spread
input int    MaxSlippagePoints     = 50;

input group "9. Protection (whole EA)"
input int    PauseAfterLosses      = 3;       // Pause all modules after this many losses in a row (0 = off)
input int    PauseHours            = 24;      // Pause length, counted from the close of the last loss
input double MaxDailyLossPercent   = 3.0;     // No new trades today after this equity loss (%)
input int    MaxOpenPositions      = 2;       // All modules together
input bool   UseNewsFilter         = true;    // Skip entries near high-impact news (live/demo only)
input string NewsCurrencies        = "USD,CNY";
input int    NewsMinutesBefore     = 30;
input int    NewsMinutesAfter      = 30;
input bool   CloseBeforeNews       = false;   // Also close open trades just before such news

input group "10. Display and log"
input bool   ShowPanel             = true;
input bool   DrawLevels            = true;
input bool   WriteCSVLog           = true;    // MQL5\Files (Common) \ GSS24_<login>_<symbol>.csv

#define M_ASIA 0
#define M_LON  1
#define M_NY   2
string MOD_NAME[3] = {"ASIA", "LONDON", "NEWYORK"};

//--- state
CTrade   trade;
datetime g_lastM15        = 0;
int      g_dayKey         = -1;
double   g_dayStartEquity = 0;
bool     g_dailyStop      = false;
int      g_signals[3];                 // signals used today per module
string   g_status[3];
string   g_lastEvent      = "";
int      g_lossStreak     = 0;
datetime g_pauseUntilUTC  = 0;
bool     g_newsWarned     = false;
string   g_logName        = "";
string   g_gvReset        = "";
double   g_asiaRef        = 0, g_asiaATR = 0;
double   g_lonHi = 0, g_lonLo = 0, g_lonPx = 0;
double   g_nyE20 = 0, g_nyE50 = 0, g_nyATR = 0;
string   g_nyTrend        = "-";

long Magic(int m) { return MagicBase + 1 + m; }
int  ModOfMagic(long mg) { long k = mg - MagicBase - 1; return (k >= 0 && k <= 2) ? (int)k : -1; }
bool Enabled(int m) { return m == M_ASIA ? AsiaEnabled : m == M_LON ? LonEnabled : NYEnabled; }
double RiskPct(int m) { double r = m == M_ASIA ? AsiaRiskPercent : m == M_LON ? LonRiskPercent : NYRiskPercent; return MathMin(r, MaxRiskPercentPerTrade); }
// take-profit distance for a module, given its stop distance and its own target setting
double TargetDist(double sd, double ownTarget) { return UseFixedRewardRisk ? RewardRiskRatio * sd : ownTarget; }

//+------------------------------------------------------------------+
//| Time helpers                                                     |
//+------------------------------------------------------------------+
datetime NthSunday(int year, int month, int n)
{
   MqlDateTime d; ZeroMemory(d); d.year = year; d.mon = month; d.day = 1;
   datetime t = StructToTime(d); MqlDateTime x; TimeToStruct(t, x);
   int add = (7 - x.day_of_week) % 7;
   return t + (add + 7 * (n - 1)) * 86400;
}
bool IsUSSummer(datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   datetime a = NthSunday(d.year, 3, 2) + 7 * 3600, b = NthSunday(d.year, 11, 1) + 6 * 3600;
   return (t >= a && t < b);
}
int ServerOffsetSec(datetime serverTime)
{
   if(GMTMode == GMT_AUTO && !MQLInfoInteger(MQL_TESTER))
   {
      long diff = (long)(TimeTradeServer() - TimeGMT());
      return (int)(MathRound(diff / 1800.0) * 1800);
   }
   return (ServerGMTOffsetWinter + ((ServerUsesUSDST && IsUSSummer(serverTime)) ? 1 : 0)) * 3600;
}
datetime ToUTC(datetime s)     { return s - ServerOffsetSec(s); }
datetime ToServer(datetime u)  { return u + ServerOffsetSec(u + ServerGMTOffsetWinter * 3600); }
int      DayKey(datetime utc)  { MqlDateTime d; TimeToStruct(utc, d); return d.year * 10000 + d.mon * 100 + d.day; }
datetime UTCMidnight(datetime u) { return u - (u % 86400); }
bool DayAllowed(datetime utc)
{
   MqlDateTime d; TimeToStruct(utc, d);
   switch(d.day_of_week)
   {
      case 1: return TradeMonday;   case 2: return TradeTuesday; case 3: return TradeWednesday;
      case 4: return TradeThursday; case 5: return TradeFriday;  default: return false;
   }
}

//+------------------------------------------------------------------+
//| Logging                                                          |
//+------------------------------------------------------------------+
void Log(int m, string ev, int dir, double price, double sl, double tp, double lots, string note)
{
   string mod = (m >= 0 ? MOD_NAME[m] : "ALL");
   g_lastEvent = TimeToString(ToUTC(TimeCurrent()), TIME_DATE | TIME_MINUTES) + " UTC  " + mod + " " + ev + (note != "" ? "  " + note : "");
   PrintFormat("[GSS24] %s %s dir=%d price=%.2f sl=%.2f tp=%.2f lots=%.2f %s", mod, ev, dir, price, sl, tp, lots, note);
   if(!WriteCSVLog) return;
   int f = FileOpen(g_logName, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ, ',');
   if(f == INVALID_HANDLE) return;
   if(FileSize(f) == 0)
      FileWrite(f, "utc_time", "server_time", "module", "event", "dir", "price", "sl", "tp", "lots", "spread", "equity", "note");
   FileSeek(f, 0, SEEK_END);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   FileWrite(f, TimeToString(ToUTC(TimeCurrent()), TIME_DATE | TIME_SECONDS), TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
             mod, ev, dir, DoubleToString(price, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits),
             DoubleToString(lots, 2), DoubleToString(ask - bid, _Digits), DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2), note);
   FileClose(f);
}

//+------------------------------------------------------------------+
//| Indicators (computed by hand so they match the backtest exactly) |
//+------------------------------------------------------------------+
// Copy closed bars of a timeframe whose close time is <= untilServer. Oldest first. Returns count.
int ClosedBars(ENUM_TIMEFRAMES tf, int need, datetime untilServer, MqlRates &out[])
{
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, tf, 0, need + 5, r);
   if(n <= 0) return 0;
   int sec = PeriodSeconds(tf), last = -1;
   for(int i = n - 1; i >= 0; i--) if(r[i].time + sec <= untilServer) { last = i; break; }
   if(last < 0) return 0;
   ArrayResize(out, last + 1);
   for(int i = 0; i <= last; i++) out[i] = r[i];
   return last + 1;
}
double WilderATR(const MqlRates &r[], int n, int period)
{
   if(n < period + 2) return 0;
   double alpha = 1.0 / period, atr = r[0].high - r[0].low;
   for(int i = 1; i < n; i++)
   {
      double pc = r[i - 1].close;
      double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc)));
      atr = alpha * tr + (1 - alpha) * atr;
   }
   return atr;
}
// EMA of closes; out[i] for every bar (seeded with the first close)
void EMAArr(const MqlRates &r[], int n, int period, double &out[])
{
   ArrayResize(out, n); if(n == 0) return;
   double a = 2.0 / (period + 1); out[0] = r[0].close;
   for(int i = 1; i < n; i++) out[i] = a * r[i].close + (1 - a) * out[i - 1];
}

//+------------------------------------------------------------------+
//| Positions and orders                                             |
//+------------------------------------------------------------------+
bool ModPosition(int m, ulong &ticket)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == Magic(m))
      { ticket = t; return true; }
   }
   return false;
}
int OpenCount()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && ModOfMagic(PositionGetInteger(POSITION_MAGIC)) >= 0) c++;
   }
   return c;
}
bool ModPending(int m, ulong &ticket)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == Magic(m)) { ticket = t; return true; }
   }
   return false;
}
void CloseModule(int m, string why)
{
   ulong t; int guard = 0;
   while(ModPosition(m, t) && guard++ < 5)
   {
      trade.SetExpertMagicNumber(Magic(m));
      double p = PositionGetDouble(POSITION_PRICE_CURRENT);
      if(!trade.PositionClose(t, MaxSlippagePoints)) { Log(m, "CLOSE_FAILED", 0, p, 0, 0, 0, why + " err " + IntegerToString(trade.ResultRetcode())); break; }
      Log(m, "CLOSE_REQUEST", 0, p, 0, 0, 0, why);
   }
}
void DeletePending(int m, string why)
{
   ulong t; int guard = 0;
   while(ModPending(m, t) && guard++ < 5)
   {
      if(!trade.OrderDelete(t)) { Log(m, "DELETE_FAILED", 0, 0, 0, 0, 0, why); break; }
      Log(m, "ORDER_DELETED", 0, 0, 0, 0, 0, why);
   }
}

//+------------------------------------------------------------------+
//| Losing streak across all modules                                 |
//+------------------------------------------------------------------+
void RefreshStreak()
{
   g_lossStreak = 0; datetime lastLoss = 0;
   datetime resetUTC = GlobalVariableCheck(g_gvReset) ? (datetime)GlobalVariableGet(g_gvReset) : 0;
   if(!HistorySelect(TimeCurrent() - 120 * 86400, TimeCurrent() + 86400)) return;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol || ModOfMagic(HistoryDealGetInteger(d, DEAL_MAGIC)) < 0) continue;
      long en = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) continue;
      if(ToUTC((datetime)HistoryDealGetInteger(d, DEAL_TIME)) < resetUTC) break;
      double pr = HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(pr < 0) { g_lossStreak++; if(lastLoss == 0) lastLoss = (datetime)HistoryDealGetInteger(d, DEAL_TIME); }
      else break;
   }
   g_pauseUntilUTC = 0;
   if(PauseAfterLosses > 0 && g_lossStreak >= PauseAfterLosses && lastLoss > 0)
      g_pauseUntilUTC = ToUTC(lastLoss) + PauseHours * 3600;
}
void CheckPauseEnd(datetime utcNow)
{
   if(g_pauseUntilUTC > 0 && utcNow >= g_pauseUntilUTC)
   {
      GlobalVariableSet(g_gvReset, (double)g_pauseUntilUTC);
      Log(-1, "PAUSE_ENDED", 0, 0, 0, 0, 0, StringFormat("after %d losses in a row", g_lossStreak));
      RefreshStreak();
   }
}

//+------------------------------------------------------------------+
//| News (MT5 economic calendar - not available in the tester)       |
//+------------------------------------------------------------------+
bool NewsNear(datetime serverNow, int before, int after, string &what)
{
   if(!UseNewsFilter) return false;
   if(MQLInfoInteger(MQL_TESTER))
   {
      if(!g_newsWarned) { Print("[GSS24] News filter is not available in the Strategy Tester - ignored there."); g_newsWarned = true; }
      return false;
   }
   string cur[]; int nc = StringSplit(NewsCurrencies, ',', cur);
   for(int c = 0; c < nc; c++)
   {
      string cc = cur[c]; StringTrimLeft(cc); StringTrimRight(cc); if(cc == "") continue;
      MqlCalendarValue v[];
      if(CalendarValueHistory(v, serverNow - after * 60, serverNow + before * 60, NULL, cc) <= 0) continue;
      for(int i = 0; i < ArraySize(v); i++)
      {
         MqlCalendarEvent e;
         if(CalendarEventById(v[i].event_id, e) && e.importance == CALENDAR_IMPORTANCE_HIGH)
         { what = cc + " " + e.name + " @" + TimeToString(v[i].time, TIME_MINUTES); return true; }
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Lot size                                                         |
//+------------------------------------------------------------------+
double LotsFor(int m, double stopDist, double price, string &why)
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS), ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double csize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(tv <= 0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double lots;
   if(LotMode == LOT_FIXED) lots = FixedLot;
   else
   {
      if(tv <= 0 || ts <= 0) { why = "no tick value"; return 0; }
      lots = eq * RiskPct(m) / 100.0 / (stopDist / ts * tv);
   }
   if(csize > 0 && price > 0 && MaxLeverage > 0) lots = MathMin(lots, eq * MaxLeverage / (csize * price));
   lots = MathMin(lots, MathMin(MaxLot, vmax));
   lots = MathFloor(lots / step + 1e-9) * step;
   if(lots < vmin)
   {
      if(LotMode == LOT_RISK_PERCENT && SkipIfBelowMinLot) { why = StringFormat("size %.3f < min lot %.2f", lots, vmin); return 0; }
      lots = vmin;
   }
   double margin;
   if(OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, lots, price, margin) && margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.9)
   { why = "not enough free margin"; return 0; }
   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Common pre-trade checks. Returns "" if OK, else the reason.      |
//+------------------------------------------------------------------+
string PreChecks(int m, double sd, datetime serverNow, datetime utcNow)
{
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   string what;
   if(g_pauseUntilUTC > utcNow)               return StringFormat("losing-streak pause (%d losses)", g_lossStreak);
   if(g_dailyStop)                            return "daily loss limit";
   if(OpenCount() >= MaxOpenPositions)        return "max open positions";
   if(spread > MaxSpreadUSD)                  return StringFormat("spread %.2f > %.2f", spread, MaxSpreadUSD);
   if(sd < MinStopToSpread * spread)          return "stop too small vs spread";
   long stl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(sd < (stl + 5) * _Point)                return "stop inside broker stop level";
   if(NewsNear(serverNow, NewsMinutesBefore, NewsMinutesAfter, what)) return "news: " + what;
   return "";
}
bool MarketOrder(int m, int dir, double sd, double tgtDist, double fixedTP, string note, datetime serverNow, datetime utcNow)
{
   string skip = PreChecks(m, sd, serverNow, utcNow);
   double price = (dir == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double lots = 0;
   if(skip == "") { lots = LotsFor(m, sd, price, skip); if(lots <= 0 && skip == "") skip = "lot size 0"; }
   if(skip != "") { Log(m, "SIGNAL_SKIPPED", dir, price, 0, 0, 0, skip); g_status[m] = "signal skipped: " + skip; return false; }
   double sl = NormalizeDouble(price - dir * sd, _Digits);
   double tp = fixedTP > 0 ? fixedTP : (tgtDist > 0 ? price + dir * tgtDist : 0);
   tp = NormalizeDouble(tp, _Digits);
   trade.SetExpertMagicNumber(Magic(m));
   Log(m, "SIGNAL", dir, price, sl, tp, lots, note);
   bool ok = (dir == 1) ? trade.Buy(lots, _Symbol, 0, sl, tp, TradeComment + " " + MOD_NAME[m])
                        : trade.Sell(lots, _Symbol, 0, sl, tp, TradeComment + " " + MOD_NAME[m]);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_PLACED))
   { Log(m, "ORDER_FAILED", dir, price, sl, tp, lots, "retcode " + IntegerToString(trade.ResultRetcode()) + " " + trade.ResultRetcodeDescription()); g_status[m] = "order failed"; return false; }
   g_status[m] = (dir == 1 ? "BOUGHT " : "SOLD ") + DoubleToString(lots, 2) + " lots";
   return true;
}

//+------------------------------------------------------------------+
//| Drawing and panel                                                |
//+------------------------------------------------------------------+
void Line(string name, datetime t1, datetime t2, double p, color c, ENUM_LINE_STYLE st)
{
   if(!DrawLevels || p <= 0) return;
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_TREND, 0, t1, p, t2, p);
   ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1); ObjectSetDouble(0, name, OBJPROP_PRICE, 0, p);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2); ObjectSetDouble(0, name, OBJPROP_PRICE, 1, p);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c); ObjectSetInteger(0, name, OBJPROP_STYLE, st);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false); ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}
string OnOff(bool b) { return b ? "ON " : "off"; }
void Panel()
{
   if(!ShowPanel) return;
   datetime u = ToUTC(TimeCurrent());
   string s = "GOLD SESSION SCALPER 24H v2.10   (" + (AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL ? "REAL" : "DEMO") + ")\n";
   s += "UTC now: " + TimeToString(u, TIME_DATE | TIME_MINUTES) + "   server offset: " + DoubleToString(ServerOffsetSec(TimeCurrent()) / 3600.0, 1) + "h";
   s += "   spread: " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits) + "\n";
   s += StringFormat("ASIA    %s %02d-%02d UTC  ref %s  ATR(H1) %s  signals %d/1  | %s\n", OnOff(AsiaEnabled), AsiaStartHour, AsiaExitHour,
                     g_asiaRef > 0 ? DoubleToString(g_asiaRef, _Digits) : "-", g_asiaATR > 0 ? DoubleToString(g_asiaATR, 2) : "-", g_signals[M_ASIA], g_status[M_ASIA]);
   s += StringFormat("LONDON  %s %02d-%02d UTC  impulse %s-%s  limit %s  | %s\n", OnOff(LonEnabled), LonImpulseStartHour, LonExitHour,
                     g_lonLo > 0 ? DoubleToString(g_lonLo, _Digits) : "-", g_lonHi > 0 ? DoubleToString(g_lonHi, _Digits) : "-",
                     g_lonPx > 0 ? DoubleToString(g_lonPx, _Digits) : "-", g_status[M_LON]);
   s += StringFormat("NEWYORK %s %02d-%02d:%02d UTC  H1 trend %s  signals %d/%d  | %s\n", OnOff(NYEnabled), NYStartHour, NYExitHour, NYExitMinute,
                     g_nyTrend, g_signals[M_NY], NYMaxTradesPerDay, g_status[M_NY]);
   s += StringFormat("Risk %.1f%% max per trade, take profit %s\n", MaxRiskPercentPerTrade, UseFixedRewardRisk ? DoubleToString(RewardRiskRatio, 1) + "x the stop" : "per module");
   s += "Open: " + IntegerToString(OpenCount()) + "/" + IntegerToString(MaxOpenPositions) + "   Loss streak: " + IntegerToString(g_lossStreak);
   s += (g_pauseUntilUTC > u ? "  PAUSED until " + TimeToString(g_pauseUntilUTC, TIME_DATE | TIME_MINUTES) + " UTC" : "") + (g_dailyStop ? "   DAILY LOSS STOP" : "");
   s += "\nLast: " + g_lastEvent;
   Comment(s);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL && !AllowRealAccount)
   { Alert("Gold Session Scalper 24H: this is a REAL account. The EA is set to demo-only (AllowRealAccount = false)."); return INIT_FAILED; }
   string s = _Symbol; StringToUpper(s);
   if(StringFind(s, "XAU") < 0 && StringFind(s, "GOLD") < 0)
      Print("[GSS24] Warning: built and tested for gold (XAUUSD) only. Symbol here: ", _Symbol);
   if(MaxRiskPercentPerTrade <= 0 || (UseFixedRewardRisk && RewardRiskRatio <= 0) || AsiaStopATR <= 0 || AsiaStretchATR <= 0 || AsiaExitHour <= AsiaStartHour || AsiaLastEntryHour > AsiaExitHour ||
      LonImpulseEndHour <= LonImpulseStartHour || LonOrderUntilHour < LonImpulseEndHour || LonExitHour <= LonImpulseEndHour ||
      LonFibLevel <= 0 || LonStopFib <= LonFibLevel || NYStopATR <= 0 || NYEndHour <= NYStartHour || NYFastEMA >= NYSlowEMA)
   { Alert("Gold Session Scalper 24H: invalid inputs."); return INIT_PARAMETERS_INCORRECT; }
   trade.SetDeviationInPoints(MaxSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   g_logName = "GSS24_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + _Symbol + ".csv";
   g_gvReset = "GSS24_reset_" + IntegerToString(MagicBase) + "_" + _Symbol;
   if(MQLInfoInteger(MQL_TESTER)) GlobalVariableDel(g_gvReset);
   for(int m = 0; m < 3; m++) { g_signals[m] = 0; g_status[m] = Enabled(m) ? "waiting" : "switched off"; }
   g_lastM15 = iTime(_Symbol, PERIOD_M15, 0);
   RefreshStreak();
   PrintFormat("[GSS24] started. Server offset %.1fh (%s). Log: MQL5\\Files (Common)\\%s", ServerOffsetSec(TimeCurrent()) / 3600.0,
               GMTMode == GMT_AUTO ? "AUTO" : "MANUAL", g_logName);
   EventSetTimer(30);
   Panel();
   return INIT_SUCCEEDED;
}
void OnDeinit(const int reason) { EventKillTimer(); Comment(""); }
void OnTimer() { Panel(); }

//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &tx, const MqlTradeRequest &rq, const MqlTradeResult &rs)
{
   if(tx.type != TRADE_TRANSACTION_DEAL_ADD || tx.deal == 0) return;
   if(!HistoryDealSelect(tx.deal)) return;
   int m = ModOfMagic(HistoryDealGetInteger(tx.deal, DEAL_MAGIC));
   if(m < 0 || HistoryDealGetString(tx.deal, DEAL_SYMBOL) != _Symbol) return;
   long en = HistoryDealGetInteger(tx.deal, DEAL_ENTRY);
   double px = HistoryDealGetDouble(tx.deal, DEAL_PRICE), vol = HistoryDealGetDouble(tx.deal, DEAL_VOLUME);
   if(en == DEAL_ENTRY_IN) { Log(m, "OPENED", HistoryDealGetInteger(tx.deal, DEAL_TYPE) == DEAL_TYPE_BUY ? 1 : -1, px, 0, 0, vol, ""); return; }
   if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) return;
   double pr = HistoryDealGetDouble(tx.deal, DEAL_PROFIT) + HistoryDealGetDouble(tx.deal, DEAL_SWAP) + HistoryDealGetDouble(tx.deal, DEAL_COMMISSION);
   long rsn = HistoryDealGetInteger(tx.deal, DEAL_REASON);
   string why = rsn == DEAL_REASON_SL ? "stop loss" : rsn == DEAL_REASON_TP ? "take profit" : "time exit / EA";
   Log(m, "CLOSED", 0, px, 0, 0, vol, StringFormat("%s profit %.2f", why, pr));
   RefreshStreak();
}

//+------------------------------------------------------------------+
//| Time exits for open trades, expiry for pending orders            |
//+------------------------------------------------------------------+
int ExitMinuteOfDay(int m)
{
   if(m == M_ASIA) return AsiaExitHour * 60;
   if(m == M_LON)  return LonExitHour * 60;
   return NYExitHour * 60 + NYExitMinute;
}
void ManageOpen(datetime utcNow, datetime serverNow)
{
   string what; bool newsClose = CloseBeforeNews && NewsNear(serverNow, 5, 0, what);
   for(int m = 0; m < 3; m++)
   {
      ulong t;
      if(ModPosition(m, t))
      {
         datetime opened = ToUTC((datetime)PositionGetInteger(POSITION_TIME));
         datetime exitUTC = UTCMidnight(opened) + ExitMinuteOfDay(m) * 60;
         if(utcNow >= exitUTC)                 CloseModule(m, "time exit");
         else if(utcNow - opened > 20 * 3600)  CloseModule(m, "safety: older than 20h");
         else if(newsClose)                    CloseModule(m, "news: " + what);
      }
      if(m == M_LON && ModPending(m, t))
      {
         datetime placed = ToUTC((datetime)OrderGetInteger(ORDER_TIME_SETUP));
         if(utcNow >= UTCMidnight(placed) + LonOrderUntilHour * 3600) DeletePending(m, "order expired");
      }
   }
}

//+------------------------------------------------------------------+
//| MODULE 1: ASIA stretch fade                                      |
//+------------------------------------------------------------------+
void RunAsia(datetime barSrv, datetime barUTC, datetime serverNow, datetime utcNow)
{
   MqlDateTime bd; TimeToStruct(barUTC, bd);
   MqlRates h1[]; int n = ClosedBars(PERIOD_H1, MathMax(600, AsiaATRPeriodH1 * 20), barSrv + 900, h1);
   g_asiaATR = WilderATR(h1, n, AsiaATRPeriodH1);
   if(g_asiaRef <= 0)
   {
      datetime refUTC = UTCMidnight(barUTC) + AsiaStartHour * 3600, refSrv = ToServer(refUTC);
      int sh = iBarShift(_Symbol, PERIOD_M15, refSrv, false);
      if(sh >= 0)
      {
         datetime t = iTime(_Symbol, PERIOD_M15, sh);
         if(t < refSrv && sh > 0) { sh--; t = iTime(_Symbol, PERIOD_M15, sh); }
         if(t >= refSrv && ToUTC(t) < refUTC + 3600 && DayKey(ToUTC(t)) == DayKey(refUTC)) g_asiaRef = iOpen(_Symbol, PERIOD_M15, sh);
      }
   }
   if(g_asiaRef > 0 && g_asiaATR > 0)
   {
      datetime a = ToServer(UTCMidnight(barUTC) + AsiaStartHour * 3600), b = ToServer(UTCMidnight(barUTC) + AsiaExitHour * 3600);
      string k = "GSS_A" + IntegerToString(DayKey(barUTC));
      Line(k + "r", a, b, g_asiaRef, clrGold, STYLE_SOLID);
      Line(k + "u", a, b, g_asiaRef + AsiaStretchATR * g_asiaATR, clrTomato, STYLE_DASH);
      Line(k + "d", a, b, g_asiaRef - AsiaStretchATR * g_asiaATR, clrDodgerBlue, STYLE_DASH);
   }
   if(bd.hour < AsiaStartHour || bd.hour >= AsiaLastEntryHour) { g_status[M_ASIA] = "outside entry window"; return; }
   if(g_signals[M_ASIA] >= 1)                  { g_status[M_ASIA] = "done for today"; return; }
   ulong t; if(ModPosition(M_ASIA, t))        { g_status[M_ASIA] = "in a trade"; return; }
   if(g_asiaRef <= 0 || g_asiaATR <= 0)        { g_status[M_ASIA] = "no reference/ATR yet"; return; }
   double close = iClose(_Symbol, PERIOD_M15, 1), dev = close - g_asiaRef;
   int dir = dev < -AsiaStretchATR * g_asiaATR ? 1 : dev > AsiaStretchATR * g_asiaATR ? -1 : 0;
   if(dir == 0) { g_status[M_ASIA] = StringFormat("watching: %.2f ATR from ref (need %.2f)", dev / g_asiaATR, AsiaStretchATR); return; }
   g_signals[M_ASIA]++;                         // a signal uses the day's slot even if a filter skips it (as in the backtest)
   MarketOrder(M_ASIA, dir, AsiaStopATR * g_asiaATR, TargetDist(AsiaStopATR * g_asiaATR, AsiaTargetATR * g_asiaATR),
               (AsiaTargetAtReference && !UseFixedRewardRisk) ? g_asiaRef : 0,
               StringFormat("close %.2f is %.2f ATR from ref %.2f", close, dev / g_asiaATR, g_asiaRef), serverNow, utcNow);
}

//+------------------------------------------------------------------+
//| MODULE 2: LONDON Fibonacci pullback                              |
//+------------------------------------------------------------------+
void RunLondon(datetime barSrv, datetime barUTC, datetime serverNow, datetime utcNow)
{
   MqlDateTime bd; TimeToStruct(barUTC, bd);
   // decide once, at the close of the last impulse bar (e.g. the 08:45 bar, known at 09:00)
   if(!(bd.hour == LonImpulseEndHour - 1 && bd.min == 45)) { if(g_signals[M_LON] == 0) g_status[M_LON] = "waiting for the impulse"; return; }
   if(g_signals[M_LON] >= 1) return;
   MqlRates r[]; int n = ClosedBars(PERIOD_M15, MathMax(800, LonATRPeriodM15 * 30), barSrv + 900, r);
   if(n < LonATRPeriodM15 + 10) { g_status[M_LON] = "not enough M15 history"; return; }
   double atr = WilderATR(r, n, LonATRPeriodM15);
   datetime fromUTC = UTCMidnight(barUTC) + LonImpulseStartHour * 3600, toUTC = UTCMidnight(barUTC) + LonImpulseEndHour * 3600;
   double hi = 0, lo = 0, o7 = 0; datetime firstT = 0;
   for(int i = 0; i < n; i++)
   {
      datetime tu = ToUTC(r[i].time);
      if(tu < fromUTC || tu >= toUTC) continue;
      if(firstT == 0 || tu < firstT) { firstT = tu; if(tu == fromUTC) o7 = r[i].open; }
      hi = (hi == 0) ? r[i].high : MathMax(hi, r[i].high);
      lo = (lo == 0) ? r[i].low  : MathMin(lo, r[i].low);
   }
   g_signals[M_LON] = 1;
   if(o7 <= 0 || hi <= 0) { g_status[M_LON] = "no impulse bars today"; return; }
   g_lonHi = hi; g_lonLo = lo;
   double rng = hi - lo, close = r[n - 1].close;
   if(rng <= LonImpulseATR * atr) { g_status[M_LON] = StringFormat("impulse %.2f < %.1f x ATR %.2f: no trade", rng, LonImpulseATR, atr); return; }
   if(close == o7) { g_status[M_LON] = "no direction"; return; }
   int dir = close > o7 ? 1 : -1;
   double px = dir == 1 ? hi - LonFibLevel * rng : lo + LonFibLevel * rng;
   double st = dir == 1 ? hi - LonStopFib * rng : lo + LonStopFib * rng;
   double sd = MathAbs(px - st);
   g_lonPx = px;
   datetime a = ToServer(fromUTC), b = ToServer(UTCMidnight(barUTC) + LonExitHour * 3600); string k = "GSS_L" + IntegerToString(DayKey(barUTC));
   Line(k + "h", a, b, hi, clrSilver, STYLE_DOT); Line(k + "l", a, b, lo, clrSilver, STYLE_DOT); Line(k + "p", a, b, px, clrLime, STYLE_DASH);
   string skip = PreChecks(M_LON, sd, serverNow, utcNow);
   double lots = 0;
   if(skip == "") { lots = LotsFor(M_LON, sd, px, skip); if(lots <= 0 && skip == "") skip = "lot size 0"; }
   if(skip != "") { Log(M_LON, "SIGNAL_SKIPPED", dir, px, 0, 0, 0, skip); g_status[M_LON] = "signal skipped: " + skip; return; }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool already = (dir == 1) ? ask <= px : bid >= px;   // price is already past the level: take it now (as in the backtest)
   string note = StringFormat("impulse %.2f-%.2f (%.1f ATR), fib %.3f", lo, hi, rng / atr, LonFibLevel);
   if(already) { MarketOrder(M_LON, dir, sd, TargetDist(sd, LonTargetR * sd), 0, note + " already reached", serverNow, utcNow); return; }
   double sl = NormalizeDouble(px - dir * sd, _Digits), tp = NormalizeDouble(px + dir * TargetDist(sd, LonTargetR * sd), _Digits);
   datetime exp = ToServer(UTCMidnight(barUTC) + LonOrderUntilHour * 3600);
   trade.SetExpertMagicNumber(Magic(M_LON));
   Log(M_LON, "LIMIT_PLACED", dir, px, sl, tp, lots, note);
   bool ok = (dir == 1) ? trade.BuyLimit(lots, NormalizeDouble(px, _Digits), _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, TradeComment + " LONDON")
                        : trade.SellLimit(lots, NormalizeDouble(px, _Digits), _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, TradeComment + " LONDON");
   if(!ok) ok = (dir == 1) ? trade.BuyLimit(lots, NormalizeDouble(px, _Digits), _Symbol, sl, tp, ORDER_TIME_GTC, 0, TradeComment + " LONDON")
                           : trade.SellLimit(lots, NormalizeDouble(px, _Digits), _Symbol, sl, tp, ORDER_TIME_GTC, 0, TradeComment + " LONDON");
   if(!ok) { Log(M_LON, "ORDER_FAILED", dir, px, sl, tp, lots, "retcode " + IntegerToString(trade.ResultRetcode())); g_status[M_LON] = "order failed"; return; }
   g_status[M_LON] = StringFormat("%s limit %.2f until %02d:00 UTC", dir == 1 ? "BUY" : "SELL", px, LonOrderUntilHour);
}

//+------------------------------------------------------------------+
//| MODULE 3: NEW YORK EMA trend pullback                            |
//+------------------------------------------------------------------+
void RunNY(datetime barSrv, datetime barUTC, datetime serverNow, datetime utcNow)
{
   MqlDateTime bd; TimeToStruct(barUTC, bd);
   MqlRates r[]; int n = ClosedBars(PERIOD_M15, 1500, barSrv + 900, r);
   if(n < NYSlowEMA * 5) { g_status[M_NY] = "not enough M15 history"; return; }
   double ef[], es[]; EMAArr(r, n, NYFastEMA, ef); EMAArr(r, n, NYSlowEMA, es);
   g_nyE20 = ef[n - 1]; g_nyE50 = es[n - 1]; g_nyATR = WilderATR(r, n, NYATRPeriodM15);
   bool hUp = true, hDn = true;
   if(NYUseH1Trend)
   {
      MqlRates h[]; int nh = ClosedBars(PERIOD_H1, 1000, barSrv + 900, h);
      if(nh < NYTrendEMAH1 * 4) { g_status[M_NY] = "not enough H1 history"; return; }
      double eh[]; EMAArr(h, nh, NYTrendEMAH1, eh);
      hUp = h[nh - 1].close > eh[nh - 1] && eh[nh - 1] > eh[nh - 4];
      hDn = h[nh - 1].close < eh[nh - 1] && eh[nh - 1] < eh[nh - 4];
      g_nyTrend = hUp ? "UP" : hDn ? "DOWN" : "none";
   }
   if(bd.hour < NYStartHour || bd.hour >= NYEndHour) { g_status[M_NY] = "outside entry window"; return; }
   if(g_signals[M_NY] >= NYMaxTradesPerDay)  { g_status[M_NY] = "done for today"; return; }
   int i = n - 1;
   bool up = g_nyE20 > g_nyE50 && hUp, dn = g_nyE20 < g_nyE50 && hDn;
   bool tl = r[i - 1].low <= ef[i - 1] && r[i].close > ef[i] && r[i].close > r[i].open;
   bool ts = r[i - 1].high >= ef[i - 1] && r[i].close < ef[i] && r[i].close < r[i].open;
   int dir = (up && tl) ? 1 : (dn && ts) ? -1 : 0;
   if(dir == 0) { g_status[M_NY] = StringFormat("watching: EMA%d %s EMA%d, H1 %s", NYFastEMA, g_nyE20 > g_nyE50 ? ">" : "<", NYSlowEMA, g_nyTrend); return; }
   g_signals[M_NY]++;
   ulong t; if(ModPosition(M_NY, t)) { Log(M_NY, "SIGNAL_SKIPPED", dir, r[i].close, 0, 0, 0, "already in a trade"); g_status[M_NY] = "signal while in a trade"; return; }
   double sd = NYStopATR * g_nyATR;
   MarketOrder(M_NY, dir, sd, TargetDist(sd, NYTargetR * sd), 0, StringFormat("pullback to EMA%d %.2f, ATR %.2f, H1 %s", NYFastEMA, g_nyE20, g_nyATR, g_nyTrend), serverNow, utcNow);
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime serverNow = TimeCurrent(), utcNow = ToUTC(serverNow);
   int key = DayKey(utcNow);
   if(key != g_dayKey)
   {
      g_dayKey = key; g_dailyStop = false; g_asiaRef = 0; g_lonHi = g_lonLo = g_lonPx = 0;
      for(int m = 0; m < 3; m++) { g_signals[m] = 0; g_status[m] = Enabled(m) ? "waiting" : "switched off"; }
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   }
   ManageOpen(utcNow, serverNow);
   CheckPauseEnd(utcNow);
   if(g_dayStartEquity > 0 && MaxDailyLossPercent > 0 && !g_dailyStop &&
      AccountInfoDouble(ACCOUNT_EQUITY) <= g_dayStartEquity * (1 - MaxDailyLossPercent / 100.0))
   {
      g_dailyStop = true; Log(-1, "DAILY_LOSS_STOP", 0, 0, 0, 0, 0, "");
      DeletePending(M_LON, "daily loss limit");
   }

   datetime m15 = iTime(_Symbol, PERIOD_M15, 0);
   if(m15 == g_lastM15) return;                 // act once per new M15 bar
   g_lastM15 = m15;
   datetime barSrv = iTime(_Symbol, PERIOD_M15, 1), barUTC = ToUTC(barSrv);
   if(DayKey(barUTC) != key)                    { Panel(); return; }
   if(serverNow - (barSrv + 900) > 900)         { for(int m = 0; m < 3; m++) if(Enabled(m)) g_status[m] = "stale bar (data gap)"; Panel(); return; }
   if(!DayAllowed(barUTC))                      { for(int m = 0; m < 3; m++) if(Enabled(m)) g_status[m] = "weekday switched off"; Panel(); return; }

   if(AsiaEnabled) RunAsia(barSrv, barUTC, serverNow, utcNow);
   if(LonEnabled)  RunLondon(barSrv, barUTC, serverNow, utcNow);
   if(NYEnabled)   RunNY(barSrv, barUTC, serverNow, utcNow);
   Panel();
}
//+------------------------------------------------------------------+
