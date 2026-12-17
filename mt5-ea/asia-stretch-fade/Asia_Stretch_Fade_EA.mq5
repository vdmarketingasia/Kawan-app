//+------------------------------------------------------------------+
//|                                       Asia_Stretch_Fade_EA.mq5   |
//|  GOLD (XAUUSD) - Asia session mean reversion, demo-first EA.      |
//|                                                                  |
//|  IDEA      In the quiet Asia session gold often drifts back      |
//|            toward where the session opened. When price is        |
//|            stretched far from the 01:00 UTC open, fade it.       |
//|                                                                  |
//|  REFERENCE Open price of the M15 bar that starts 01:00 UTC.      |
//|  SIGNAL    Checked at every closed M15 bar that starts between   |
//|            01:00 and 05:45 UTC (LastEntryHourUTC = 6):           |
//|              close < reference - StretchATR x ATR  -> BUY        |
//|              close > reference + StretchATR x ATR  -> SELL       |
//|            ATR = Wilder ATR(24) on the last CLOSED H1 bar.       |
//|            Only the FIRST signal of the day is used (max 1/day). |
//|  EXIT      Stop loss   = StopATR   x ATR from the entry price.   |
//|            Take profit = TargetATR x ATR (0 = none).             |
//|            Anything still open at 07:00 UTC is closed.           |
//|  RISK      RiskPercent of equity per trade (or a fixed lot).     |
//|            Spread, losing-streak, daily-loss and news filters.   |
//|            Refuses to run on a REAL account unless allowed.      |
//|                                                                  |
//|  Defaults = the exact rules backtested on 1-minute gold data      |
//|  Jan 2021 - Nov 2026 ($0.15 spread + $7/lot commission):          |
//|  528 trades, win 52.8 %, about +0.7 % a year, max drop -7 %.      |
//|  This is NOT a proven winner. Run it on DEMO and compare.         |
//+------------------------------------------------------------------+
#property copyright "Custom build"
#property version   "1.00"
#property description "Asia Stretch Fade (gold): fade stretched moves from the 01:00 UTC open, close by 07:00 UTC. Demo first."

#include <Trade\Trade.mqh>

enum ENUM_LOT_MODE   { LOT_RISK_PERCENT = 0, LOT_FIXED = 1 };
enum ENUM_GMT_MODE   { GMT_AUTO = 0, GMT_MANUAL = 1 };

input group "1. Safety"
input bool   AllowRealAccount     = false;  // Allow trading on a REAL account (false = demo only)
input long   MagicNumber          = 26011701;
input string TradeComment         = "AsiaFade";

input group "2. Broker time -> UTC"
input ENUM_GMT_MODE GMTMode       = GMT_AUTO; // AUTO = read from the server live (tester always uses MANUAL)
input int    ServerGMTOffsetWinter= 2;      // Server time offset from UTC in winter (most gold brokers: 2)
input bool   ServerUsesUSDST      = true;   // Server adds +1h during US summer time (most brokers: true)

input group "3. Session (UTC hours)"
input int    SessionStartHourUTC  = 1;      // Reference = open of the M15 bar starting at this hour
input int    LastEntryHourUTC     = 6;      // Signals only from M15 bars that START before this hour
input int    ExitHourUTC          = 7;      // Close any open trade at this hour
input bool   TradeMonday          = true;
input bool   TradeTuesday         = true;
input bool   TradeWednesday       = true;
input bool   TradeThursday        = true;
input bool   TradeFriday          = true;

input group "4. Signal"
input int    ATRPeriodH1          = 24;     // Wilder ATR period on H1
input double StretchATR           = 1.5;    // Distance from the reference to trigger (x ATR)
input int    MaxTradesPerDay      = 1;      // Tested with 1 (first signal of the day only)

input group "5. Exits"
input double StopATR              = 3.0;    // Stop loss distance (x ATR)
input double TargetATR            = 3.0;    // Take profit distance (x ATR, 0 = none)
input bool   TargetAtReference    = false;  // Instead: take profit at the 01:00 reference price
input double BreakEvenAtR         = 0.0;    // Move SL to entry after this profit in R (0 = off, not tested)
input double TrailATR             = 0.0;    // Trailing stop distance x ATR (0 = off, not tested)

input group "6. Position size"
input ENUM_LOT_MODE LotMode       = LOT_RISK_PERCENT;
input double RiskPercent          = 1.0;    // % of equity lost if the stop is hit (tested: 1.0)
input double FixedLot             = 0.01;   // Lot size when LotMode = LOT_FIXED
input double MaxLot               = 0.10;   // Never trade more than this
input double MaxLeverage          = 20.0;   // Position value / equity cap (tested: 20)
input bool   SkipIfBelowMinLot    = true;   // Risk mode: skip (true) or use the minimum lot (false) if size < min lot

input group "7. Cost filters"
input double MaxSpreadUSD         = 0.50;   // Skip if spread (price units) is wider than this
input double MinStopToSpread      = 3.0;    // Skip if stop distance < this x spread (tested: 3)
input int    MaxSlippagePoints    = 50;     // Allowed slippage for market orders (points)

input group "8. Protection (your rules)"
input int    PauseAfterLosses     = 5;      // Pause after this many losses in a row (0 = off, not in backtest)
input int    PauseDays            = 2;      // Length of that pause in days
input double MaxDailyLossPercent  = 3.0;    // No new trades today after this equity loss (%)
input bool   UseNewsFilter        = true;   // Skip entries near high-impact news (live/demo only)
input string NewsCurrencies       = "USD,CNY"; // Currencies to watch, comma separated
input int    NewsMinutesBefore    = 30;
input int    NewsMinutesAfter     = 30;
input bool   CloseBeforeNews      = false;  // Also close an open trade just before such news

input group "9. Display and log"
input bool   ShowPanel            = true;
input bool   DrawLevels           = true;
input bool   WriteCSVLog          = true;   // MQL5\Files (Common) \ AsiaFade_<login>_<symbol>.csv

//--- state
CTrade   trade;
datetime g_lastM15        = 0;
int      g_dayKey         = -1;   // UTC yyyymmdd of the current session
int      g_tradesToday    = 0;
double   g_dayStartEquity = 0;
bool     g_dailyStop      = false;
double   g_ref            = 0;
double   g_atr            = 0;
string   g_status         = "starting";
string   g_lastEvent      = "";
int      g_lossStreak     = 0;
datetime g_pauseUntilUTC  = 0;
bool     g_newsWarned     = false;
string   g_logName        = "";
string   g_gvReset        = "";   // terminal global variable: losses before this UTC time no longer count

//+------------------------------------------------------------------+
//| Time helpers                                                     |
//+------------------------------------------------------------------+
datetime NthSunday(int year, int month, int n)      // n-th Sunday of a month, 00:00
{
   MqlDateTime d; ZeroMemory(d); d.year = year; d.mon = month; d.day = 1;
   datetime t = StructToTime(d); MqlDateTime x; TimeToStruct(t, x);
   int add = (7 - x.day_of_week) % 7;               // days to the first Sunday
   return t + (add + 7 * (n - 1)) * 86400;
}
bool IsUSSummer(datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   datetime a = NthSunday(d.year, 3, 2) + 7 * 3600;  // 2nd Sunday March ~02:00 NY
   datetime b = NthSunday(d.year, 11, 1) + 6 * 3600; // 1st Sunday November ~02:00 NY
   return (t >= a && t < b);
}
int ServerOffsetSec(datetime serverTime)
{
   bool tester = (bool)MQLInfoInteger(MQL_TESTER);
   if(GMTMode == GMT_AUTO && !tester)
   {
      long diff = (long)(TimeTradeServer() - TimeGMT());
      return (int)(MathRound(diff / 1800.0) * 1800);   // round to 30 min
   }
   int h = ServerGMTOffsetWinter + ((ServerUsesUSDST && IsUSSummer(serverTime)) ? 1 : 0);
   return h * 3600;
}
datetime ToUTC(datetime serverTime)   { return serverTime - ServerOffsetSec(serverTime); }
datetime ToServer(datetime utcTime)   { return utcTime + ServerOffsetSec(utcTime + ServerGMTOffsetWinter * 3600); }
int      DayKey(datetime utc)         { MqlDateTime d; TimeToStruct(utc, d); return d.year * 10000 + d.mon * 100 + d.day; }
datetime UTCMidnight(datetime utc)    { return utc - (utc % 86400); }

bool DayAllowed(datetime utc)
{
   MqlDateTime d; TimeToStruct(utc, d);
   switch(d.day_of_week)
   {
      case 1: return TradeMonday;    case 2: return TradeTuesday; case 3: return TradeWednesday;
      case 4: return TradeThursday;  case 5: return TradeFriday;  default: return false;
   }
}

//+------------------------------------------------------------------+
//| Logging                                                          |
//+------------------------------------------------------------------+
void Log(string ev, int dir, double price, double sl, double tp, double lots, string note)
{
   g_lastEvent = TimeToString(ToUTC(TimeCurrent()), TIME_DATE | TIME_MINUTES) + " UTC  " + ev + (note != "" ? "  " + note : "");
   PrintFormat("[AsiaFade] %s dir=%d ref=%.2f atr=%.2f price=%.2f sl=%.2f tp=%.2f lots=%.2f %s",
               ev, dir, g_ref, g_atr, price, sl, tp, lots, note);
   if(!WriteCSVLog) return;
   int f = FileOpen(g_logName, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ, ',');
   if(f == INVALID_HANDLE) return;
   if(FileSize(f) == 0)
      FileWrite(f, "utc_time", "server_time", "event", "dir", "reference", "atr_h1", "stretch_atr", "price", "sl", "tp", "lots", "spread", "equity", "note");
   FileSeek(f, 0, SEEK_END);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double st = (g_atr > 0 && g_ref > 0) ? (bid - g_ref) / g_atr : 0;
   FileWrite(f, TimeToString(ToUTC(TimeCurrent()), TIME_DATE | TIME_SECONDS), TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
             ev, dir, DoubleToString(g_ref, _Digits), DoubleToString(g_atr, 3), DoubleToString(st, 2),
             DoubleToString(price, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits), DoubleToString(lots, 2),
             DoubleToString(ask - bid, _Digits), DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2), note);
   FileClose(f);
}

//+------------------------------------------------------------------+
//| Indicators                                                       |
//+------------------------------------------------------------------+
// Wilder ATR on H1, using only H1 bars that closed at or before `untilServer`
double WilderATR_H1(datetime untilServer)
{
   MqlRates r[]; ArraySetAsSeries(r, false);
   int need = MathMax(600, ATRPeriodH1 * 20);
   int n = CopyRates(_Symbol, PERIOD_H1, 0, need, r);
   if(n < ATRPeriodH1 + 2) return 0;
   int last = -1;
   for(int i = n - 1; i >= 0; i--)
      if(r[i].time + 3600 <= untilServer) { last = i; break; }
   if(last < ATRPeriodH1) return 0;
   double alpha = 1.0 / ATRPeriodH1, atr = r[0].high - r[0].low;
   for(int i = 1; i <= last; i++)
   {
      double pc = r[i - 1].close;
      double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc)));
      atr = alpha * tr + (1 - alpha) * atr;
   }
   return atr;
}
// Open of the M15 bar that starts at SessionStartHourUTC on the given UTC day (0 if missing)
double ReferencePrice(datetime utcDay)
{
   datetime refUTC = UTCMidnight(utcDay) + SessionStartHourUTC * 3600;
   datetime refSrv = ToServer(refUTC);
   int sh = iBarShift(_Symbol, PERIOD_M15, refSrv, false);
   if(sh < 0) return 0;
   datetime t = iTime(_Symbol, PERIOD_M15, sh);
   if(t < refSrv) { sh--; if(sh < 0) return 0; t = iTime(_Symbol, PERIOD_M15, sh); }
   if(ToUTC(t) >= refUTC + 3600 || DayKey(ToUTC(t)) != DayKey(refUTC)) return 0;   // no bar in that hour
   return iOpen(_Symbol, PERIOD_M15, sh);
}

//+------------------------------------------------------------------+
//| Positions                                                        |
//+------------------------------------------------------------------+
bool MyPosition(ulong &ticket)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      { ticket = t; return true; }
   }
   return false;
}
void CloseMine(string why)
{
   ulong t;
   while(MyPosition(t))
   {
      double p = PositionGetDouble(POSITION_PRICE_CURRENT);
      if(!trade.PositionClose(t, MaxSlippagePoints)) { Log("CLOSE_FAILED", 0, p, 0, 0, 0, why + " err " + IntegerToString(trade.ResultRetcode())); break; }
      Log("CLOSE_REQUEST", 0, p, 0, 0, 0, why);
   }
}

//+------------------------------------------------------------------+
//| Losing streak from history                                       |
//+------------------------------------------------------------------+
void RefreshStreak()
{
   g_lossStreak = 0; datetime lastLoss = 0;
   datetime resetUTC = GlobalVariableCheck(g_gvReset) ? (datetime)GlobalVariableGet(g_gvReset) : 0;
   if(!HistorySelect(TimeCurrent() - 120 * 86400, TimeCurrent() + 86400)) return;
   int n = HistoryDealsTotal();
   for(int i = n - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(d, DEAL_MAGIC) != MagicNumber) continue;
      long en = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) continue;
      if(ToUTC((datetime)HistoryDealGetInteger(d, DEAL_TIME)) < resetUTC) break;   // losses before the last pause ended
      double pr = HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(pr < 0) { g_lossStreak++; if(lastLoss == 0) lastLoss = (datetime)HistoryDealGetInteger(d, DEAL_TIME); }
      else break;
   }
   g_pauseUntilUTC = 0;
   if(PauseAfterLosses > 0 && g_lossStreak >= PauseAfterLosses && lastLoss > 0)
      g_pauseUntilUTC = UTCMidnight(ToUTC(lastLoss)) + (PauseDays + 1) * 86400;
}
// when a pause has run out, start counting the streak again from zero
void CheckPauseEnd(datetime utcNow)
{
   if(g_pauseUntilUTC > 0 && utcNow >= g_pauseUntilUTC)
   {
      GlobalVariableSet(g_gvReset, (double)g_pauseUntilUTC);
      Log("PAUSE_ENDED", 0, 0, 0, 0, 0, StringFormat("after %d losses in a row", g_lossStreak));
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
      if(!g_newsWarned) { Print("[AsiaFade] News filter is not available in the Strategy Tester - ignored there."); g_newsWarned = true; }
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
double LotsFor(double stopDist, double price, string &why)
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
      double lossPerLot = stopDist / ts * tv;
      lots = eq * RiskPercent / 100.0 / lossPerLot;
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
//| Drawing                                                          |
//+------------------------------------------------------------------+
void Line(string name, datetime t1, datetime t2, double p, color c, ENUM_LINE_STYLE st)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_TREND, 0, t1, p, t2, p);
   ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1); ObjectSetDouble(0, name, OBJPROP_PRICE, 0, p);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2); ObjectSetDouble(0, name, OBJPROP_PRICE, 1, p);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c); ObjectSetInteger(0, name, OBJPROP_STYLE, st);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false); ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}
void DrawDay(datetime utcDay)
{
   if(!DrawLevels || g_ref <= 0 || g_atr <= 0) return;
   string k = "AF_" + IntegerToString(DayKey(utcDay));
   datetime a = ToServer(UTCMidnight(utcDay) + SessionStartHourUTC * 3600), b = ToServer(UTCMidnight(utcDay) + ExitHourUTC * 3600);
   Line(k + "_ref", a, b, g_ref, clrGold, STYLE_SOLID);
   Line(k + "_up", a, b, g_ref + StretchATR * g_atr, clrTomato, STYLE_DASH);
   Line(k + "_dn", a, b, g_ref - StretchATR * g_atr, clrDodgerBlue, STYLE_DASH);
}
void Panel()
{
   if(!ShowPanel) return;
   datetime u = ToUTC(TimeCurrent());
   string s = "ASIA STRETCH FADE v1.00   (" + (AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL ? "REAL" : "DEMO") + ")\n";
   s += "UTC now: " + TimeToString(u, TIME_DATE | TIME_MINUTES) + "   server offset: " + DoubleToString(ServerOffsetSec(TimeCurrent()) / 3600.0, 1) + "h\n";
   s += "Window: " + IntegerToString(SessionStartHourUTC) + ":00-" + IntegerToString(LastEntryHourUTC) + ":00 entries, exit " + IntegerToString(ExitHourUTC) + ":00 UTC\n";
   s += "Reference: " + (g_ref > 0 ? DoubleToString(g_ref, _Digits) : "-") + "   ATR(H1): " + (g_atr > 0 ? DoubleToString(g_atr, 2) : "-");
   if(g_ref > 0 && g_atr > 0)
      s += "   sell above " + DoubleToString(g_ref + StretchATR * g_atr, _Digits) + " / buy below " + DoubleToString(g_ref - StretchATR * g_atr, _Digits);
   s += "\nSpread: " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits);
   s += "   Trades today: " + IntegerToString(g_tradesToday) + "/" + IntegerToString(MaxTradesPerDay);
   s += "   Loss streak: " + IntegerToString(g_lossStreak) + (g_pauseUntilUTC > u ? "  PAUSED until " + TimeToString(g_pauseUntilUTC, TIME_DATE) : "");
   s += "\nStatus: " + g_status + "\nLast: " + g_lastEvent;
   Comment(s);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL && !AllowRealAccount)
   {
      Alert("Asia Stretch Fade: this is a REAL account. The EA is set to demo-only (AllowRealAccount = false).");
      return INIT_FAILED;
   }
   string s = _Symbol; StringToUpper(s);
   if(StringFind(s, "XAU") < 0 && StringFind(s, "GOLD") < 0)
      Print("[AsiaFade] Warning: built and tested for gold (XAUUSD) only. Symbol here: ", _Symbol);
   if(StopATR <= 0 || StretchATR <= 0 || ATRPeriodH1 < 2 || ExitHourUTC <= SessionStartHourUTC || LastEntryHourUTC > ExitHourUTC)
   { Alert("Asia Stretch Fade: invalid inputs."); return INIT_PARAMETERS_INCORRECT; }
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(MaxSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   g_logName = "AsiaFade_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + _Symbol + ".csv";
   g_gvReset = "AsiaFade_reset_" + IntegerToString(MagicNumber) + "_" + _Symbol;
   if(MQLInfoInteger(MQL_TESTER)) GlobalVariableDel(g_gvReset);
   g_lastM15 = iTime(_Symbol, PERIOD_M15, 0);
   RefreshStreak();
   PrintFormat("[AsiaFade] started. Server offset now %.1fh (mode %s). Log: MQL5\\Files (Common)\\%s",
               ServerOffsetSec(TimeCurrent()) / 3600.0, GMTMode == GMT_AUTO ? "AUTO" : "MANUAL", g_logName);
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
   if(HistoryDealGetInteger(tx.deal, DEAL_MAGIC) != MagicNumber || HistoryDealGetString(tx.deal, DEAL_SYMBOL) != _Symbol) return;
   long en = HistoryDealGetInteger(tx.deal, DEAL_ENTRY);
   double px = HistoryDealGetDouble(tx.deal, DEAL_PRICE), vol = HistoryDealGetDouble(tx.deal, DEAL_VOLUME);
   if(en == DEAL_ENTRY_IN) { Log("OPENED", HistoryDealGetInteger(tx.deal, DEAL_TYPE) == DEAL_TYPE_BUY ? 1 : -1, px, 0, 0, vol, ""); return; }
   if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) return;
   double pr = HistoryDealGetDouble(tx.deal, DEAL_PROFIT) + HistoryDealGetDouble(tx.deal, DEAL_SWAP) + HistoryDealGetDouble(tx.deal, DEAL_COMMISSION);
   long rsn = HistoryDealGetInteger(tx.deal, DEAL_REASON);
   string why = rsn == DEAL_REASON_SL ? "stop loss" : rsn == DEAL_REASON_TP ? "take profit" : "EA/manual";
   Log("CLOSED", 0, px, 0, 0, vol, StringFormat("%s profit %.2f", why, pr));
   RefreshStreak();
}

//+------------------------------------------------------------------+
void ManageOpen(datetime utcNow, datetime serverNow)
{
   ulong t; if(!MyPosition(t)) return;
   // time exit
   datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
   datetime exitUTC = UTCMidnight(ToUTC(opened)) + ExitHourUTC * 3600;
   if(utcNow >= exitUTC) { CloseMine("time exit " + IntegerToString(ExitHourUTC) + ":00 UTC"); return; }
   if(utcNow - ToUTC(opened) > 20 * 3600) { CloseMine("safety: older than 20h"); return; }
   string what;
   if(CloseBeforeNews && NewsNear(serverNow, 5, 0, what)) { CloseMine("news: " + what); return; }
   // break-even / trailing (optional, not in the backtest)
   if(BreakEvenAtR <= 0 && TrailATR <= 0) return;
   if(!PositionSelectByTicket(t)) return;
   long type = PositionGetInteger(POSITION_TYPE); int dir = (type == POSITION_TYPE_BUY) ? 1 : -1;
   double open = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   double cur = (dir == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double risk = MathAbs(open - sl); if(risk <= 0) return;
   double nsl = sl;
   if(BreakEvenAtR > 0 && dir * (cur - open) >= BreakEvenAtR * risk && dir * (open - sl) > 0) nsl = open;
   if(TrailATR > 0 && g_atr > 0) { double tsl = cur - dir * TrailATR * g_atr; if(dir * (tsl - nsl) > 0) nsl = tsl; }
   if(dir * (nsl - sl) > _Point)
      if(!trade.PositionModify(t, NormalizeDouble(nsl, _Digits), tp)) Print("[AsiaFade] modify failed ", trade.ResultRetcode());
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime serverNow = TimeCurrent(), utcNow = ToUTC(serverNow);
   int key = DayKey(utcNow);
   if(key != g_dayKey)
   {
      g_dayKey = key; g_tradesToday = 0; g_dailyStop = false; g_ref = 0;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   }
   ManageOpen(utcNow, serverNow);
   CheckPauseEnd(utcNow);
   if(g_dayStartEquity > 0 && MaxDailyLossPercent > 0 && !g_dailyStop &&
      AccountInfoDouble(ACCOUNT_EQUITY) <= g_dayStartEquity * (1 - MaxDailyLossPercent / 100.0))
   { g_dailyStop = true; Log("DAILY_LOSS_STOP", 0, 0, 0, 0, 0, ""); }

   datetime m15 = iTime(_Symbol, PERIOD_M15, 0);
   if(m15 == g_lastM15) return;            // act once per new M15 bar
   g_lastM15 = m15;

   datetime barSrv = iTime(_Symbol, PERIOD_M15, 1);   // the bar that just closed
   datetime barUTC = ToUTC(barSrv);
   MqlDateTime bd; TimeToStruct(barUTC, bd);
   if(g_ref <= 0) g_ref = ReferencePrice(utcNow);
   g_atr = WilderATR_H1(barSrv + 900);
   DrawDay(utcNow);

   if(bd.hour < SessionStartHourUTC || bd.hour >= LastEntryHourUTC || DayKey(barUTC) != key)
   { g_status = "outside the entry window"; Panel(); return; }
   if(serverNow - (barSrv + 900) > 900) { g_status = "stale bar (data gap)"; Panel(); return; }
   if(!DayAllowed(barUTC))              { g_status = "weekday switched off"; Panel(); return; }
   if(g_tradesToday >= MaxTradesPerDay) { g_status = "done for today"; Panel(); return; }
   ulong t; if(MyPosition(t))           { g_status = "in a trade"; Panel(); return; }
   if(g_ref <= 0 || g_atr <= 0)         { g_status = "no reference/ATR yet"; Panel(); return; }

   double close = iClose(_Symbol, PERIOD_M15, 1), dev = close - g_ref;
   int dir = 0;
   if(dev < -StretchATR * g_atr) dir = 1; else if(dev > StretchATR * g_atr) dir = -1;
   if(dir == 0) { g_status = StringFormat("watching: %.2f ATR from reference (need %.2f)", dev / g_atr, StretchATR); Panel(); return; }

   // a signal: it uses up the day's slot even if a filter skips it (same as the backtest)
   g_tradesToday++;
   string skip = "", what = "";
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), spread = ask - bid;
   double sd = StopATR * g_atr;
   if(g_pauseUntilUTC > utcNow)                      skip = StringFormat("losing-streak pause (%d losses)", g_lossStreak);
   else if(g_dailyStop)                              skip = "daily loss limit";
   else if(spread > MaxSpreadUSD)                    skip = StringFormat("spread %.2f > %.2f", spread, MaxSpreadUSD);
   else if(sd < MinStopToSpread * spread)            skip = "stop too small vs spread";
   else if(NewsNear(serverNow, NewsMinutesBefore, NewsMinutesAfter, what)) skip = "news: " + what;
   long stl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(skip == "" && sd < (stl + 5) * _Point) skip = "stop inside broker stop level";
   double price = (dir == 1) ? ask : bid;
   double lots = 0;
   if(skip == "") { lots = LotsFor(sd, price, skip); if(lots <= 0 && skip == "") skip = "lot size 0"; }
   if(skip != "") { Log("SIGNAL_SKIPPED", dir, price, 0, 0, 0, skip); g_status = "signal skipped: " + skip; Panel(); return; }

   double sl = price - dir * sd, tp = 0;
   if(TargetAtReference) tp = g_ref;
   else if(TargetATR > 0) tp = price + dir * TargetATR * g_atr;
   sl = NormalizeDouble(sl, _Digits); tp = NormalizeDouble(tp, _Digits);
   Log("SIGNAL", dir, price, sl, tp, lots, StringFormat("close %.2f is %.2f ATR from reference", close, dev / g_atr));
   bool ok = (dir == 1) ? trade.Buy(lots, _Symbol, 0, sl, tp, TradeComment) : trade.Sell(lots, _Symbol, 0, sl, tp, TradeComment);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_PLACED))
   { Log("ORDER_FAILED", dir, price, sl, tp, lots, "retcode " + IntegerToString(trade.ResultRetcode()) + " " + trade.ResultRetcodeDescription()); g_status = "order failed"; }
   else g_status = (dir == 1 ? "BOUGHT " : "SOLD ") + DoubleToString(lots, 2) + " lots";
   Panel();
}
//+------------------------------------------------------------------+
