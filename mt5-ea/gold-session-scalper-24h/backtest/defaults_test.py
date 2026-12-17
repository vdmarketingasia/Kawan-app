import pandas as pd, numpy as np
from engine import *; from mods import *
m1 = load_m1()
def show(lbl, t, risk=1):
    s = summary(t, risk)
    print(f"{lbl:40s} n={s['n']:4d} win={s['win']:4.1f}% avgR={s['avgR']:+.3f} | {s['cagr']:+5.1f}%/yr 21-23 {s['dev']:+5.1f} 24-26 {s['test']:+5.1f} | dd {s['dd']:5.1f}% | " + " ".join(f"{v:+5.1f}" for v in s['yrs'].values()), flush=True)
for sp in (0.15, 0.30):
    ctx = Ctx(m1, spread=sp, comm=0.07, slip=0.03); print("== spread", sp)
    a = ctx.run(asia(ctx, k=2.0)).assign(module="ASIA", risk_pct=1.0)
    n = ctx.run(ny(ctx, 14, 17, 2.5, 2.0, max_day=1)).assign(module="NEWYORK", risk_pct=0.25)
    l = ctx.run(london(ctx, 0.618, 1.0, 1.0, 4.0)).assign(module="LONDON", risk_pct=0.0)
    show("ASIA 1%", a); show("NY 14-17 at 0.25%", n, 0.25); show("NY 14-17 at 1%", n); show("LONDON at 1% (off)", l)
    P = pd.concat([a, n]).sort_values("t_out"); P = P.assign(R=P.R * P.risk_pct); show("24H DEFAULTS (Asia 1% + NY 0.25%)", P)
    print("trades per week:", round(len(P) / (len(P.t_out.dt.to_period('W').unique())), 2), " NY exits:", n.why.value_counts().to_dict(), " Asia exits:", a.why.value_counts().to_dict())
    if sp == 0.15:
        out = pd.concat([a, n, l]).sort_values("t_in")
        out["entry_utc"] = out.t_in.dt.strftime("%Y-%m-%d %H:%M"); out["exit_utc"] = out.t_out.dt.strftime("%Y-%m-%d %H:%M")
        out["dir"] = out.dir.map({1: "BUY", -1: "SELL"}); out["result_R"] = out.R.round(3)
        out[["module", "entry_utc", "exit_utc", "dir", "result_R", "why"]].rename(columns={"why": "exit_reason"}).to_csv("../gss24_backtest_trades.csv", index=False)
