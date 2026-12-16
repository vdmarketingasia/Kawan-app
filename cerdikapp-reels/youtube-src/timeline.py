import json, re, sys, numpy as np, wave
SRC = sys.argv[1] if len(sys.argv) > 1 else "script.json"; OUT = sys.argv[2] if len(sys.argv) > 2 else "timeline.json"
RAW = json.load(open(SRC)); B = RAW["beats"] if isinstance(RAW, dict) else RAW; META = RAW if isinstance(RAW, dict) else {}
idx = json.load(open("tts/index.json"))
def wav(k):
    w = wave.open(f"tts/fast/{k}.wav"); sr = w.getframerate()
    a = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768
    return a, sr
def bounds(k):
    a, sr = wav(k); env = np.abs(a); thr = 0.02
    nz = np.where(env > thr)[0]
    s = max(0, nz[0] / sr - 0.03); e = min(len(a) / sr, nz[-1] / sr + 0.08)
    return s, e
def words(k):
    return [dict(w, start=w["start"]/1.08, end=w["end"]/1.08) for w in json.load(open(f"tts/words/{k}.json"))["words"]]
def numgroups(ws):
    g = []
    for w in ws:
        t = w["word"].lower().strip(".,!?")
        if t in ("belas", "puluh") and g: g[-1] = (g[-1][0], w["end"])
        else: g.append((w["start"], w["end"]))
    return g
import difflib
FIX = 0
def norm(x): return re.sub(r"[^\w-]", "", x.lower())
def align(text, ws):
    global FIX
    toks = [t for t in text.replace("...", " ").split() if norm(t)]
    A = [norm(w["w"]) for w in ws]; Bn = [norm(t) for t in toks]
    out = []; sm = difflib.SequenceMatcher(None, A, Bn, autojunk=False)
    for op, i1, i2, j1, j2 in sm.get_opcodes():
        if op == "equal" or (op == "replace" and i2 - i1 == j2 - j1):
            for a_, b_ in zip(range(i1, i2), range(j1, j2)):
                if A[a_] != Bn[b_]: FIX += 1
                out.append(dict(ws[a_], w=toks[b_].strip(",.")))
        elif op == "replace" and j2 - j1 >= 1:
            s_, e_ = ws[i1]["s"], ws[i2 - 1]["e"]; n = j2 - j1; FIX += 1
            for q, b_ in enumerate(range(j1, j2)): out.append(dict(w=toks[b_].strip(",."), s=round(s_ + (e_ - s_) * q / n, 3), e=round(s_ + (e_ - s_) * (q + 1) / n, 3)))
        elif op == "insert":
            prev = out[-1]["e"] if out else (ws[i1]["s"] if i1 < len(ws) else ws[-1]["e"]); nxt = ws[i1]["s"] if i1 < len(ws) else prev + 0.3 * (j2 - j1); n = j2 - j1; FIX += 1
            for q, b_ in enumerate(range(j1, j2)): out.append(dict(w=toks[b_].strip(",."), s=round(prev + (nxt - prev) * q / n, 3), e=round(prev + (nxt - prev) * (q + 1) / n, 3)))
        # delete: drop extra whisper words
    return out
T = 0.0; out = []; sfx = []; narr = []; stars = 0; qn = 0
def say(text, at):
    k = idx[text]; s, e = bounds(k)
    ws = [dict(w=w["word"], s=round(at + w["start"] - s, 3), e=round(at + w["end"] - s, 3)) for w in words(k)]
    ws = align(text, ws)
    narr.append(dict(k=k, at=round(at, 3), s=round(s, 3), e=round(e, 3), words=ws))
    return at + (e - s), ws
chap = 0
for b in B:
    b = dict(b); b["t0"] = round(T, 3); t = b["type"]
    if t == "video":
        if b["src"] in ("intro", "outro"):
            sfx.append(("whoosh", T)); end = T + 8.0
        else:
            e, ws = say(b["say"], T + 0.4); end = max(T + 5.4, e + 0.7)
    elif t == "title":
        sfx.append(("tada", T + 0.1)); e, ws = say(b["say"], T + 0.9); end = e + 0.6
    elif t == "hook":
        chap = b["n"]; sfx.append(("whoosh", T)); sfx.append(("tada", T + 0.25)); e, ws = say(b["say"], T + 0.3); end = e + 0.25
    elif t == "next":
        sfx.append(("whoosh", T)); sfx.append(("pop", T + 0.5)); sfx.append(("pop", T + 0.9)); e, ws = say(b["say"], T + 0.3); end = e + 0.9
    elif t == "chapter":
        chap = b["n"]; sfx.append(("whoosh", T)); sfx.append(("tada", T + 0.45)); e, ws = say(b["say"], T + 0.7); end = max(T + 3.0, e + 0.5)
    elif t == "teach":
        st = T + 0.35; e, ws = say(b["say"], st); end = e + 0.9
        pops = []
        if b.get("count"):
            n = len(b["items"]); pops = [w["s"] for w in ws[-n:]]
        elif b.get("hop"):
            n = b["max"] // b["hop"]; g = numgroups([dict(word=w["w"], start=w["s"], end=w["e"]) for w in ws]); pops = [x[0] for x in g[-n:]]
        elif b.get("groups"):
            n = b["groups"]; pops = [st + 0.3 + i * min(0.55, (e - st) * 0.5 / n) for i in range(n)]
        elif b.get("items"):
            n = len(b["items"]); sp = b.get("split")
            if sp: pops = [st + 0.2 + i * 0.12 for i in range(sp)] + [st + (e - st) * 0.38 + i * 0.15 for i in range(n - sp)]
            else: pops = [st + 0.1 + i * 0.1 for i in range(n)]
        elif b.get("money"):
            pops = [st + 0.3 + i * (e - st - 0.6) / max(1, len(b["money"])) for i in range(len(b["money"]))]
        elif b.get("word"):
            en = b["word"][2].lower(); hit = [w["s"] for w in ws if w["w"].lower().strip(".,!") == en]
            pops = [st + 0.1, hit[0] if hit else st + (e - st) * 0.55]
        elif b.get("shape"):
            pops = [st + 0.1] + [st + (e - st) * 0.5 + i * 0.3 for i in range(len(b.get("ex", [])))]
        elif b.get("tank"):
            pops = [st + (e - st) * 0.25, st + (e - st) * 0.65]
        b["pops"] = [round(p, 3) for p in pops]
        for p in pops: sfx.append(("boing" if b.get("hop") else "pop", p))
        if b.get("take"): b["take_t"] = round(st + (e - st) * 0.55, 3); sfx.append(("whoosh2", b["take_t"]))
        if b.get("big"): b["big_t"] = round(st + (e - st) * 0.6 if (b.get("take") or b.get("split") or b.get("groups")) else st + 0.2, 3); sfx.append(("pop", b["big_t"]))
    elif t == "quiz":
        qn += 1; b["qn"] = qn
        sfx.append(("pop", T + 0.05)); qe, ws = say(b["q"], T + 0.3)
        cd0 = qe + 0.25; b["cd0"] = round(cd0, 3); rev = cd0 + b["secs"]; b["rev"] = round(rev, 3)
        for i in range(b["secs"]): sfx.append(("tick", cd0 + i))
        stars += 1; b["stars"] = stars
        sfx.append(("ding", rev)); sfx.append(("cheer", rev + 0.05))
        ae, ws2 = say(b["a"], rev + 0.45); end = ae + 0.6
    elif t == "end":
        sfx.append(("tada", T + 0.1)); e, ws = say(b["say"], T + 0.6); end = e + 0.8
    elif t == "promo":
        sfx.append(("pop", T + 0.1)); e, ws = say(b["say"], T + 0.5); end = e + 1.2
    elif t == "sub":
        sfx.append(("pop", T + 0.3)); e, ws = say(b["say"], T + 0.4); end = e + 1.2
    b["chap"] = chap; b["stars_before"] = stars - (1 if t == "quiz" else 0)
    b["t1"] = round(end, 3); T = end; out.append(b)
json.dump(dict(dur=round(T, 3), beats=out, narr=narr, sfx=[[a, round(x, 3)] for a, x in sfx], stars=stars, chapters=META.get("chapters", {}), part=META.get("part"), total=META.get("total")), open(OUT, "w"), ensure_ascii=False)
print("fixed words", FIX); print("duration", round(T, 1), "s =", int(T // 60), "min", round(T % 60), "s; stars", stars)
for b in out:
    if b["type"] == "chapter": print(f'{int(b["t0"]//60)}:{int(b["t0"]%60):02d}', b["title"])
