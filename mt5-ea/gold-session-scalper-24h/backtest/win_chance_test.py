"""Can we tell in advance which trades have a 60%+ win chance? Fits a simple model on 2021-23 and checks it on 2024-26."""
import sys; sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import pandas as pd, numpy as np
from engine import *; from mods import *
m1 = load_m1(); ctx = Ctx(m1, spread=0.15, comm=0.07, slip=0.03)
c = m1.close.values; idx = m1.index
day = idx.normalize(); dstart = pd.Series(np.arange(len(m1)), idx).groupby(day).transform("min").values
hi_d = m1.high.groupby(day).cummax().values; lo_d = m1.low.groupby(day).cummin().values
dclose = m1.close.groupby(day).last(); prevret = (dclose - dclose.shift()).reindex(day).shift(0).values  # same-day close -> shift by a day below
prev_day_ret = pd.Series(dclose.diff().shift().values, dclose.index).reindex(day).values
def feats(sig):
    j = sig.j.values.astype(int); d = sig.dir.values; sd = sig.sd.values
    return pd.DataFrame({"j": j, "vol": sd / c[j], "mom1h": d * (c[j] - c[j - 60]) / sd, "mom4h": d * (c[j] - c[j - 240]) / sd,
        "today": d * (c[j] - c[dstart[j]]) / sd, "prevday": d * prev_day_ret[j] / sd, "range": (hi_d[j] - lo_d[j]) / sd,
        "hour": idx[j].hour + idx[j].minute / 60, "dow": idx[j].dayofweek, "buy": (d == 1).astype(float)})
for name, sig in (("NEW YORK", ny(ctx, 14, 17, 2.5, 3.0, max_day=1)), ("NEW YORK, every signal", ny(ctx, 14, 17, 2.5, 3.0, max_day=20)), ("ASIA", asia(ctx, k=2.0, stop=3.0, tp=9.0))):
    t = ctx.run(sig).merge(feats(sig), on="j").replace([np.inf, -np.inf], np.nan).fillna(0); t["win"] = (t.R > 0).astype(float)
    dev = t[t.t_in < "2024-01-01"]; tst = t[t.t_in >= "2024-01-01"]
    print(f"\n=== {name}: {len(t)} trades, win {100*t.win.mean():.1f}% (2021-23 {100*dev.win.mean():.1f}%, 2024-26 {100*tst.win.mean():.1f}%)")
    F = [k for k in feats(sig).columns if k != "j"]
    # 1) single-feature buckets: quintiles set on 2021-23; show buckets that looked >=58% on 2021-23 and what they did on 2024-26
    for f in F:
        q = np.unique(np.quantile(dev[f], [0, .2, .4, .6, .8, 1]))
        if len(q) < 3: continue
        bd = pd.cut(dev[f], q, include_lowest=True); bt = pd.cut(tst[f].clip(q[0], q[-1]), q, include_lowest=True)
        wd = dev.groupby(bd, observed=True).win.agg(["mean", "size"]); wt = tst.groupby(bt, observed=True).win.agg(["mean", "size"])
        for k in wd.index:
            if wd.loc[k, "mean"] >= .58 and k in wt.index:
                print(f"   {f:8s} {str(k):22s} 2021-23 win {100*wd.loc[k,'mean']:4.1f}% (n={int(wd.loc[k,'size'])}) -> 2024-26 win {100*wt.loc[k,'mean']:4.1f}% (n={int(wt.loc[k,'size'])})")
    # 2) combined score: linear probability model fit on 2021-23 only, then buckets of predicted chance on 2024-26
    X = lambda x: np.c_[np.ones(len(x)), ((x[F] - dev[F].mean()) / dev[F].std()).values]
    w = np.linalg.lstsq(X(dev), dev.win.values, rcond=None)[0]
    for lbl, x in (("2021-23 (fitted)", dev), ("2024-26 (unseen)", tst)):
        p = X(x) @ w; g = pd.cut(p, [-9, .5, .6, .7, .8, 9], labels=["<50%", "50-60%", "60-70%", "70-80%", "80%+"])
        r = x.assign(g=g).groupby("g", observed=False).agg(n=("win", "size"), actual_win=("win", "mean"), avgR=("R", "mean"))
        print(f"   model says -> actually, {lbl}: " + " | ".join(f"{k}: n={int(v.n)} win {100*v.actual_win:.0f}% avgR {v.avgR:+.2f}" for k, v in r.iterrows() if v.n > 0))
# 3) what win rate does the NY entry give with smaller targets?
for tgt in (3.0, 2.0, 1.0, 0.5, 0.3):
    t = ctx.run(ny(ctx, 14, 17, 2.5, tgt, max_day=1)); print(f"NY target {tgt}R: win {100*(t.R>0).mean():.1f}%, avg {t.R.mean():+.3f}R per trade")
