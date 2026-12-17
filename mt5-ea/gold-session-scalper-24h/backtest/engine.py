"""Backtester for the Gold Session Scalper 24H EA (XAUUSD, histdata 1-minute BID bars, 2021 - Nov 2026).

Times: histdata is fixed EST (UTC-5, no DST) -> UTC = t + 5h.
Signals are computed on CLOSED M15 / H1 bars only. Orders fill on the next M1 bar:
  buy fills at ask = bid + spread, sell at bid; exits the reverse. Stop is checked before target in the same minute.
Costs per trade: spread (fixed $), commission $ per oz round trip, slippage $ on market entries and stop exits.
Each module holds at most one position. Results are in R (1R = the stop distance) and in % at RiskPct per trade.
"""
import glob, os, numpy as np, pandas as pd
from numba import njit

DATA = os.environ.get("GOLD_M1_DIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", "m1"))


def load_m1():
    """Loads the histdata CSVs (run get_data.sh first). Cached as data/m1.pkl after the first load."""
    cache = os.path.join(os.path.dirname(DATA), "m1.pkl")
    if os.path.exists(cache): return pd.read_pickle(cache)
    fs = sorted(glob.glob(f"{DATA}/DAT_ASCII_XAUUSD_M1_*.csv"))
    d = pd.concat(pd.read_csv(f, sep=";", header=None, names=["t", "open", "high", "low", "close", "v"]) for f in fs)
    d.index = pd.to_datetime(d.t, format="%Y%m%d %H%M%S").dt.tz_localize("UTC") + pd.Timedelta(hours=5)
    d = d.drop(columns=["t", "v"])
    d = d[~d.index.duplicated()].sort_index(); d.to_pickle(cache); return d


def bars(m1, rule):
    """OHLC bars labelled by their START time, plus the M1 row of the bar's last minute (when it is known)."""
    g = m1.assign(i=np.arange(len(m1))).resample(rule, label="left", closed="left")
    b = pd.DataFrame({"open": g.open.first(), "high": g.high.max(), "low": g.low.min(), "close": g.close.last(),
                      "last": g.i.max()}).dropna()
    b["last"] = b["last"].astype(np.int64)
    return b


def ema(s, n): return s.ewm(span=n, adjust=False).mean()
def rma(s, n): return s.ewm(alpha=1 / n, adjust=False).mean()


def atr(d, n=14):
    pc = d.close.shift()
    tr = pd.concat([d.high - d.low, (d.high - pc).abs(), (d.low - pc).abs()], axis=1).max(axis=1)
    return rma(tr, n)


def htf_on(b, H, values, rule_b="15min", rule_h="1h"):
    """Value of a closed H1 series as known at the close of each M15 bar."""
    hv = pd.DataFrame({"t": H.index + pd.Timedelta(rule_h), "v": np.asarray(values, float)})
    lv = pd.DataFrame({"t": b.index + pd.Timedelta(rule_b)})
    return pd.merge_asof(lv, hv, on="t", direction="backward").v.values


@njit(cache=True)
def simulate(o, h, l, c, minute_of_day, gap_next, sig_j, kind, dirn, px, sd, tgt, exit_min, expiry_j,
             spread, comm, slip, be_r):
    """One position at a time. sig_j: M1 row where the signal is known (bar close). kind 1 = market at next open,
    3 = limit at px valid until expiry_j. exit_min: minute of day (UTC) to close at. Returns per-trade rows:
    signal j, entry j, exit j, dir, R, why (1 stop, 2 target, 3 time, 4 weekend gap)."""
    n = len(o); out = np.zeros((len(sig_j), 6)); nt = 0; busy_until = -1
    for k in range(len(sig_j)):
        j0 = sig_j[k]
        if j0 <= busy_until or j0 + 1 >= n:
            continue
        d = dirn[k]; entry = -1.0; je = -1
        if kind[k] == 1:
            je = j0 + 1
            entry = o[je] + spread + slip if d == 1 else o[je] - slip
        else:
            for j in range(j0 + 1, min(expiry_j[k] + 1, n)):
                if minute_of_day[j] >= exit_min[k] and minute_of_day[j] < exit_min[k] + 60:
                    break
                if d == 1 and l[j] + spread <= px[k]:
                    entry = min(o[j] + spread, px[k]); je = j; break
                if d == -1 and h[j] >= px[k]:
                    entry = max(o[j], px[k]); je = j; break
                if gap_next[j]:
                    break
        if je < 0:
            continue
        dist = sd[k]; stop = entry - d * dist; tp = entry + d * tgt[k] * dist if tgt[k] > 0 else 0.0
        xp = -1.0; why = 0; jx = je; moved = False
        for j in range(je, n):
            if j > je and minute_of_day[j] == exit_min[k]:
                xp = o[j] if d == 1 else o[j] + spread; why = 3; jx = j; break
            if d == 1:
                if l[j] <= stop:
                    xp = min(o[j], stop) - slip if j > je else stop - slip; why = 1; jx = j; break
                if tp > 0 and h[j] >= tp:
                    xp = tp; why = 2; jx = j; break
            else:
                if h[j] + spread >= stop:
                    xp = max(o[j] + spread, stop) + slip if j > je else stop + slip; why = 1; jx = j; break
                if tp > 0 and l[j] + spread <= tp:
                    xp = tp; why = 2; jx = j; break
            if be_r > 0 and not moved:
                fav = (h[j] - entry) if d == 1 else (entry - (l[j] + spread))
                if fav >= be_r * dist:
                    stop = entry; moved = True
            if gap_next[j]:
                xp = c[j] if d == 1 else c[j] + spread; why = 4; jx = j; break
        if xp < 0:
            continue
        R = (d * (xp - entry) - comm) / dist
        out[nt, 0] = j0; out[nt, 1] = je; out[nt, 2] = jx; out[nt, 3] = d; out[nt, 4] = R; out[nt, 5] = why; nt += 1
        busy_until = jx
    return out[:nt]


class Ctx:
    def __init__(self, m1, spread=0.15, comm=0.07, slip=0.03):
        self.m1 = m1; idx = m1.index
        self.mod = (idx.hour.values * 60 + idx.minute.values).astype(np.int64)
        ns = idx.asi8; gapmin = np.r_[np.diff(ns), 10**18] // 60_000_000_000
        self.gap = gapmin > 90
        self.spread, self.comm, self.slip = spread, comm, slip
        self.cache = {}

    def b(self, rule):
        if rule not in self.cache: self.cache[rule] = bars(self.m1, rule)
        return self.cache[rule]

    def run(self, sig, be_r=0.0):
        """sig: DataFrame with columns j, kind, dir, px, sd, tgt, exit_min, expiry."""
        sig = sig.dropna(subset=["sd"]).sort_values("j")
        sig = sig[sig.sd > 3 * self.spread]                      # EA rule: stop must be >= 3x spread
        m = self.m1
        out = simulate(m.open.values, m.high.values, m.low.values, m.close.values, self.mod, self.gap,
                       sig.j.values.astype(np.int64), sig.kind.values.astype(np.int64), sig.dir.values.astype(np.int64),
                       sig.px.values.astype(float), sig.sd.values.astype(float), sig.tgt.values.astype(float),
                       sig.exit_min.values.astype(np.int64), sig.expiry.values.astype(np.int64),
                       self.spread, self.comm, self.slip, be_r)
        t = pd.DataFrame(out, columns=["j", "je", "jx", "dir", "R", "why"])
        t["t_in"] = m.index[t.je.astype(int)]; t["t_out"] = m.index[t.jx.astype(int)]
        t["why"] = t.why.map({1: "stop", 2: "target", 3: "time", 4: "gap"})
        return t


def yearly(t, risk=1.0, years=range(2021, 2027)):
    """Compounded % return per calendar year at `risk` % per trade."""
    r = {}
    for y in years:
        x = t[t.t_out.dt.year == y].R.values * risk / 100
        r[y] = 100 * (np.prod(1 + x) - 1) if len(x) else 0.0
    return r


def summary(t, risk=1.0):
    if len(t) == 0: return dict(n=0)
    eq = np.cumprod(1 + t.R.values * risk / 100); dd = 100 * (eq / np.maximum.accumulate(eq) - 1).min()
    yrs = (t.t_out.iloc[-1] - pd.Timestamp("2021-01-04", tz="UTC")).days / 365.25
    dev = t[t.t_out < pd.Timestamp("2024-01-01", tz="UTC")]; tst = t[t.t_out >= pd.Timestamp("2024-01-01", tz="UTC")]
    cg = lambda x, y: 100 * (np.prod(1 + x.R.values * risk / 100) ** (1 / y) - 1) if len(x) else 0.0
    return dict(n=len(t), win=100 * (t.R > 0).mean(), avgR=t.R.mean(), cagr=cg(t, yrs), dev=cg(dev, 3.0), test=cg(tst, yrs - 3.0),
                dd=dd, yrs=yearly(t, risk))
