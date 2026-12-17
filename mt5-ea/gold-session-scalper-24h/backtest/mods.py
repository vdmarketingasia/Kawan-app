"""Signal builders for the three session modules of the Gold Session Scalper 24H EA. Same rules as the EA."""
import numpy as np, pandas as pd
from engine import ema, atr, rma, htf_on


def _frame(b, mask, d, kind, px, sd, tgt, exit_min, expiry_add):
    m = np.asarray(mask)
    return pd.DataFrame({"j": b["last"].values[m], "kind": kind, "dir": np.asarray(d)[m], "px": np.broadcast_to(px, m.shape)[m],
                         "sd": np.asarray(sd, float)[m], "tgt": np.broadcast_to(np.asarray(tgt, float), m.shape)[m],
                         "exit_min": np.broadcast_to(exit_min, m.shape)[m],
                         "expiry": b["last"].values[m] + np.broadcast_to(expiry_add, m.shape)[m]})


def first_per_day(mask, idx, n=1):
    s = pd.Series(np.asarray(mask), idx)
    return (s & (s.groupby(idx.date).cumsum() <= n)).values


def weekdays(idx, days): return np.isin(idx.dayofweek, days)


# ---------------------------------------------------------------- ASIA: stretch fade (01:00-07:00 UTC)
def asia(ctx, k=1.5, stop=3.0, tp=3.0, start=1, last=6, exit_h=7, atr_n=24, days=(0, 1, 2, 3, 4)):
    b = ctx.b("15min"); H = ctx.b("1h")
    a = htf_on(b, H, atr(H, atr_n).values)                       # Wilder ATR(24) of the last CLOSED H1 bar
    hr = b.index.hour
    ref = b.open.where((hr == start) & (b.index.minute == 0)).groupby(b.index.date).transform("first")
    dev = (b.close - ref).values
    win = (hr >= start) & (hr < last) & weekdays(b.index, days)
    L = win & (dev < -k * a); S = win & (dev > k * a)
    f = first_per_day(L | S, b.index); L &= f; S &= f
    return _frame(b, L | S, np.where(L, 1, -1), 1, 0.0, stop * a, tp / stop if tp else 0.0, exit_h * 60, 0)


# ---------------------------------------------------------------- LONDON: Fibonacci pullback of the 07:00-09:00 impulse
def london(ctx, lvl=0.5, stopfib=0.886, tgt=1.0, imp=2.5, order_until=13, exit_h=16, atr_n=20, days=(0, 1, 2, 3, 4)):
    b = ctx.b("15min"); a = atr(b, atr_n); hr = b.index.hour; mi = b.index.minute; day = b.index.date
    w = (hr >= 7) & (hr < 9)
    hi = b.high.where(w).groupby(day).transform("max"); lo = b.low.where(w).groupby(day).transform("min")
    o7 = b.open.where((hr == 7) & (mi == 0)).groupby(day).transform("first")
    at = (hr == 8) & (mi == 45) & weekdays(b.index, days)          # decided at the close of the 08:45 bar = 09:00
    rng = hi - lo; big = rng > imp * a
    up = at & big & (b.close > o7); dn = at & big & (b.close < o7)
    px = np.where(up, hi - lvl * rng, lo + lvl * rng); st = np.where(up, hi - stopfib * rng, lo + stopfib * rng)
    return _frame(b, up | dn, np.where(up, 1, -1), 3, px, np.abs(px - st), tgt, exit_h * 60, (order_until - 9) * 60)


# ---------------------------------------------------------------- NEW YORK: EMA20 pullback with the H1 trend
def ny(ctx, start=13, end=18, stop=1.5, tgt=1.0, exit_h=20, exit_m=45, max_day=2, h1=True, days=(0, 1, 2, 3, 4)):
    b = ctx.b("15min"); H = ctx.b("1h"); e20, e50 = ema(b.close, 20), ema(b.close, 50); a = atr(b, 14)
    up, dn = (e20 > e50).values.copy(), (e20 < e50).values.copy()
    if h1:
        eh = ema(H.close, 50)
        hu = htf_on(b, H, ((H.close > eh) & (eh > eh.shift(3))).astype(float)) == 1
        hd = htf_on(b, H, ((H.close < eh) & (eh < eh.shift(3))).astype(float)) == 1
        up &= hu; dn &= hd
    tl = ((b.low.shift() <= e20.shift()) & (b.close > e20) & (b.close > b.open)).values
    ts = ((b.high.shift() >= e20.shift()) & (b.close < e20) & (b.close < b.open)).values
    hr = b.index.hour; sess = (hr >= start) & (hr < end) & weekdays(b.index, days)
    L = up & tl & sess; S = dn & ts & sess
    f = first_per_day(L | S, b.index, max_day); L &= f; S &= f
    return _frame(b, L | S, np.where(L, 1, -1), 1, 0.0, stop * a.values, tgt, exit_h * 60 + exit_m, 0)
