"""How the "20% a month" gold EAs work: simple grid and martingale baskets on a $1,000 account, reloaded with $1,000 after each wipe-out.
Usage: python grid_martingale_test.py 500   (broker leverage). Simplified: M1 bars, $0.15 spread, no swap, stop-out at 50% margin level."""
import pandas as pd, numpy as np
from numba import njit
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from engine import load_m1
LEV = float(sys.argv[1]) if len(sys.argv) > 1 else 500.0   # broker leverage, e.g. 5 or 500
m1 = load_m1()
c = m1.close.values; h = m1.high.values; l = m1.low.values
ema = m1.close.ewm(span=240, adjust=False).mean().values
@njit(cache=True)
def run(c, h, l, ema, step, mult, tp, start, spread, lev, stopout, maxlev_n):
    n = len(c); eq = np.empty(n); bal = start; d = 0; nlev = 0; lots = np.zeros(60); px = np.zeros(60); blow = 0; restarts = np.zeros(1000000, np.int64)
    for i in range(1, n):
        # open first trade of a basket
        if nlev == 0:
            d = 1 if c[i] > ema[i] else -1
            base = max(0.01, np.floor(bal / 1000.0) * 0.01)
            lots[0] = base; px[0] = c[i] + (spread if d == 1 else 0.0); nlev = 1
        # add a level if price moved `step` against the last entry
        adv = (px[nlev - 1] - (l[i] if d == 1 else h[i])) if d == 1 else ((h[i]) - px[nlev - 1])
        if adv >= step and nlev < maxlev_n:
            lots[nlev] = np.round(lots[nlev - 1] * mult, 2); px[nlev] = px[nlev - 1] - d * step + (spread if d == 1 else 0.0); nlev += 1
        tl = 0.0; wp = 0.0
        for k in range(nlev): tl += lots[k]; wp += lots[k] * px[k]
        avg = wp / tl
        bid = c[i]; ask = c[i] + spread
        worst = (l[i] - avg) if d == 1 else (avg - (h[i] + spread))
        floating_worst = worst * tl * 100
        margin = tl * 100 * c[i] / lev
        # stop out (broker closes everything) if equity/margin < stopout at the worst point of the minute
        if bal + floating_worst < stopout * margin:
            bal = bal + floating_worst; nlev = 0
            if bal < 10:   # account gone: reload $1000
                restarts[blow] = i; blow += 1; bal = start
            eq[i] = bal; continue
        # basket take profit: average price + tp in our favour
        best = (h[i] - avg) if d == 1 else (avg - (l[i] + spread))
        if best >= tp:
            bal += tp * tl * 100; nlev = 0
        fl = ((bid - avg) if d == 1 else (avg - ask)) * tl * 100
        eq[i] = bal + (fl if nlev > 0 else 0.0)
    return eq, blow, restarts[:blow]
for step, mult, tp, name in ((5.0, 1.5, 3.0, "martingale: add every $5 against, lot x1.5, TP $3"),
                             (5.0, 2.0, 3.0, "martingale: add every $5 against, lot x2, TP $3"),
                             (10.0, 1.0, 5.0, "grid: add every $10 against, same lot, TP $5")):
    eq, blow, rs = run(c, h, l, ema, step, mult, tp, 1000.0, 0.15, LEV, 0.5, 40)
    s = pd.Series(eq, m1.index).iloc[1:]
    me = s.resample("ME").last(); ms = s.resample("MS").first()
    mr = (me.values / ms.values - 1) * 100
    print(f"\n{name}\n  $1000 accounts wiped out: {blow}  on " + ", ".join(str(m1.index[r].date()) for r in rs[:12]))
    print(f"  last wipe-out: {m1.index[rs[-1]].date()}; peak of each account before its wipe-out, median: ${np.median([s[m1.index[a]:m1.index[b]].max() for a, b in zip(np.r_[1, rs[:-1]], rs)]):,.0f}")
    print(f"  money put in: ${1000*(blow+1):,}; money left at the end: ${s.iloc[-1]:,.0f}")
    print(f"  months: {len(mr)}, months >= +20%: {(mr >= 20).sum()}, median month {np.median(mr):+.1f}%, worst month {mr.min():+.0f}%")
    # longest run before the first wipe-out
    if blow: 
        first = m1.index[rs[0]]; pre = s[:first]; print(f"  first wipe-out after {(first - m1.index[0]).days} days; before it the account peaked at ${pre.max():,.0f}")
