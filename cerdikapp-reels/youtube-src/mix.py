import json, sys, numpy as np, subprocess, wave
TLF = sys.argv[1] if len(sys.argv) > 1 else "timeline.json"; OUTF = sys.argv[2] if len(sys.argv) > 2 else "mix.wav"; MOFF = float(sys.argv[3]) if len(sys.argv) > 3 else 0
SR = 44100; T = json.load(open(TLF)); D = T["dur"]; N = int((D + 0.5) * SR)
def dec(path, ch=1):
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", str(ch), "-ar", str(SR), "-"])
    a = np.frombuffer(raw, np.float32).copy(); return a.reshape(-1, ch) if ch > 1 else a
voice = np.zeros(N, np.float32); sfx = np.zeros(N, np.float32); clip = np.zeros(N, np.float32)
def put(buf, a, t):
    i = int(t * SR); j = min(N, i + len(a)); buf[i:j] += a[:j - i]
for n in T["narr"]:
    a = dec(f"tts/fast/{n['k']}.wav"); a = a[int(n["s"] * SR):int(n["e"] * SR)]
    f = int(0.01 * SR); a[:f] *= np.linspace(0, 1, f); a[-f:] *= np.linspace(1, 0, f)
    put(voice, a * 1.0, n["at"])
t_ = lambda d: np.arange(int(d * SR)) / SR
def env(d, k): return np.exp(-t_(d) * k)
def tone(fr, d, k, harm=(1,)):
    tt = t_(d); return sum(np.sin(2 * np.pi * fr * h * tt) / (i + 1) for i, h in enumerate(harm)) * env(d, k)
rs = np.random.default_rng(3)
def noise_sweep(d):
    n = rs.standard_normal(int(d * SR)).astype(np.float32); n = np.diff(n, prepend=0)  # highpass-ish
    k = np.ones(8) / 8; n = np.convolve(n, k, "same"); e = np.sin(np.pi * np.linspace(0, 1, len(n))) ** 2; return n * e * 0.5
S = {
 "pop": (lambda: (np.sin(2 * np.pi * np.cumsum(np.linspace(500, 1300, int(.09 * SR))) / SR) * env(.09, 40)) * 0.35)(),
 "tick": tone(1900, .05, 90) * 0.28 + tone(950, .05, 120) * 0.15,
 "ding": (tone(1318.5, .9, 5, (1, 2.01, 3.0)) * 0.3 + np.pad(tone(1760, .8, 5, (1, 2.01)), (int(.09 * SR), SR))[:len(t_(.9))] * 0.3),
 "cheer": np.concatenate([tone(f, .07, 30) for f in (1046, 1318, 1568, 2093, 2637)]) * 0.22,
 "tada": np.concatenate([tone(f, .11, 12, (1, 2, 3)) for f in (523, 659, 784)] + [tone(1046, .6, 4, (1, 2, 3))]) * 0.22,
 "whoosh": noise_sweep(.45) * 0.5, "whoosh2": noise_sweep(.3) * 0.4,
 "boing": (lambda: np.sin(2 * np.pi * np.cumsum(220 + 160 * np.sin(np.linspace(0, 10, int(.3 * SR))) + np.linspace(0, 300, int(.3 * SR))) / SR) * env(.3, 8) * 0.3)(),
}
for name, t in T["sfx"]: put(sfx, S[name].astype(np.float32), t)
for b in T["beats"]:
    if b["type"] == "video" and b["src"] in ("intro", "outro"):
        put(clip, dec(f"media/{b['src']}.mp4") * 1.3, b["t0"])
# music loop with crossfade
m = dec("media/music.mp3", 2).mean(axis=1); m = np.concatenate([m[int(MOFF * SR):], m[:int(MOFF * SR)]]); xf = int(2 * SR); mus = np.zeros(N + len(m), np.float32); pos = 0
while pos < N:
    seg = m.copy(); seg[:xf] *= np.linspace(0, 1, xf) if pos else 1; seg[-xf:] *= np.linspace(1, 0, xf)
    mus[pos:pos + len(seg)] += seg; pos += len(seg) - xf
mus = mus[:N]; mus /= np.abs(mus).max() + 1e-9
# ducking envelope
act = np.zeros(N, np.float32)
for n in T["narr"]:
    i = int((n["at"] - 0.15) * SR); j = int((n["at"] + n["e"] - n["s"] + 0.2) * SR); act[max(0, i):j] = 1
for b in T["beats"]:
    if b["type"] == "video" and b["src"] in ("intro", "outro"): act[int(b["t0"] * SR):int((b["t0"] + 8) * SR)] = 1.4
g = 0.30 - 0.17 * np.minimum(act, 1) - 0.06 * (act > 1.2)
k = int(0.12 * SR); g = np.convolve(g, np.ones(k) / k, "same")
fade = np.ones(N, np.float32); fl = int((2.5 if D > 120 else 0.8) * SR); fade[-fl:] = np.linspace(1, 0, fl)
out = voice * 0.9 + sfx * 0.7 + clip * 0.9 + mus * g * fade
out /= max(1.0, np.abs(out).max() / 0.98)
w = wave.open(OUTF, "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out * 32767).astype(np.int16).tobytes()); w.close()
print("mix ok", round(len(out) / SR, 1))
