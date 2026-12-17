"""Grid and martingale baskets with YOUR limits: whole basket stopped at -1.5% of equity, 24h pause after 3 losing baskets. Usage: python grid_martingale_limits_test.py 5   (broker leverage)."""
import pandas as pd, numpy as np, sys
from numba import njit
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
from engine import load_m1
m1 = load_m1()
c = m1.close.values; h = m1.high.values; l = m1.low.values
ema = m1.close.ewm(span=240, adjust=False).mean().values
LEV = float(sys.argv[1])
@njit(cache=True)
def run(c, h, l, ema, step, mult, tp, start, spread, lev, maxloss_pct, pause_after, pause_min):
    n = len(c); eq = np.empty(n); bal = start; d = 0; nlev = 0; lots = np.zeros(200); px = np.zeros(200)
    streak = 0; paused_until = -1; nb = 0; nw = 0; nl = 0; npause = 0; margin_skip = 0
    for i in range(1, n):
        eq[i] = bal
        if nlev == 0:
            if i < paused_until: continue
            d = 1 if c[i] > ema[i] else -1
            base = max(0.01, np.floor(bal / 1000.0) * 0.01)
            if base * 100 * c[i] / lev > bal: margin_skip += 1; continue
            lots[0] = base; px[0] = c[i] + (spread if d == 1 else 0.0); nlev = 1; nb += 1; cap = bal * maxloss_pct / 100
        adv = (px[nlev - 1] - l[i]) if d == 1 else (h[i] - px[nlev - 1])
        if adv >= step and nlev < 200:
            nl_ = max(0.01, np.round(lots[nlev - 1] * mult, 2)); tl0 = 0.0
            for k in range(nlev): tl0 += lots[k]
            if (tl0 + nl_) * 100 * c[i] / lev <= bal:           # only add if margin allows
                lots[nlev] = nl_; px[nlev] = px[nlev - 1] - d * step + (spread if d == 1 else 0.0); nlev += 1
        tl = 0.0; wp = 0.0
        for k in range(nlev): tl += lots[k]; wp += lots[k] * px[k]
        avg = wp / tl
        worst = ((l[i] - avg) if d == 1 else (avg - (h[i] + spread))) * tl * 100
        if worst <= -cap:                                         # hard stop: whole basket at -1.5% of equity
            bal -= cap; nlev = 0; nl += 1; streak += 1
            if streak >= pause_after: paused_until = i + pause_min; streak = 0; npause += 1
            eq[i] = bal; continue
        best = (h[i] - avg) if d == 1 else (avg - (l[i] + spread))
        if best >= tp:
            bal += tp * tl * 100; nlev = 0; nw += 1; streak = 0
        eq[i] = bal
    return eq, nb, nw, nl, npause, margin_skip
print(f"== broker leverage 1:{LEV:.0f}, $1,000 start, whole basket stopped at -1.5% of equity, 3 losing baskets in a row -> 24h pause")
for step, mult, tp, name in ((5.0, 1.0, 5.0, "grid: +lot every $5, TP $5"), (10.0, 1.0, 5.0, "grid: +lot every $10, TP $5"),
                             (5.0, 1.5, 3.0, "martingale x1.5 every $5, TP $3"), (5.0, 2.0, 3.0, "martingale x2 every $5, TP $3"),
                             (3.0, 1.0, 3.0, "grid: +lot every $3, TP $3"), (2.0, 1.0, 2.0, "grid: +lot every $2, TP $2")):
    eq, nb, nw, nl, npz, ms = run(c, h, l, ema, step, mult, tp, 1000.0, 0.15, LEV, 1.5, 3, 1440)
    s = pd.Series(eq, m1.index).iloc[1:]
    me = s.resample("ME").last(); ms_ = s.resample("MS").first(); mr = (me.values / ms_.values - 1) * 100
    dd = (s / s.cummax() - 1).min() * 100; yrs = (s.index[-1] - s.index[0]).days / 365.25
    yr = {y: (g.iloc[-1] / g.iloc[0] - 1) * 100 for y, g in s.groupby(s.index.year)}
    print(f"{name:34s} baskets {nb:5d} won {100*nw/max(nb,1):4.1f}% | $1000 -> ${s.iloc[-1]:>9,.0f} ({100*((s.iloc[-1]/1000)**(1/yrs)-1):+6.1f}%/yr) dd {dd:6.1f}% | months>=+20%: {(mr>=20).sum():2d} | pauses {npz} | yrs " + " ".join(f"{v:+.0f}" for v in yr.values()))
