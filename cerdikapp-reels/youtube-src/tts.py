import json, hashlib, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
B = json.load(open("script.json"))
INS = ("You are Kak Cerdik, a cheerful, energetic Malaysian children's TV presenter. Speak Bahasa Melayu Malaysia with a natural "
       "Malaysian (Kuala Lumpur) accent, never Indonesian. Bright, warm, excited, smiling voice, clear for young kids, lively pace. "
       "English words pronounced in a Malaysian-English way.")
lines = set()
for b in B:
    for k in ("say", "q", "a"):
        if b.get(k): lines.add(b[k])
os.makedirs("tts/lines", exist_ok=True)
def key(t): return hashlib.md5(t.encode()).hexdigest()[:12]
def go(t):
    out = f"tts/lines/{key(t)}.wav"
    if os.path.exists(out) and os.path.getsize(out) > 1000: return
    body = json.dumps(dict(model="gpt-4o-mini-tts", voice="coral", input=t, instructions=INS, response_format="wav"))
    for i in range(3):
        r = subprocess.run(["curl", "-s", "-o", out, "https://api.openai.com/v1/audio/speech", "-H", "Authorization: Bearer x",
                            "-H", "Content-Type: application/json", "-d", body])
        if os.path.getsize(out) > 1000: return
    print("FAIL", t, open(out, 'rb').read()[:200])
with ThreadPoolExecutor(8) as ex: list(ex.map(go, sorted(lines)))
idx = {t: key(t) for t in lines}
json.dump(idx, open("tts/index.json", "w"), ensure_ascii=False)
print(len(lines), "lines")
