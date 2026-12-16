import json, os, subprocess
from concurrent.futures import ThreadPoolExecutor
idx = json.load(open("tts/index.json"))
os.makedirs("tts/words", exist_ok=True)
def go(item):
    t, k = item
    out = f"tts/words/{k}.json"
    if os.path.exists(out) and os.path.getsize(out) > 50: return
    for i in range(3):
        subprocess.run(["curl", "-s", "-o", out, "https://api.openai.com/v1/audio/transcriptions", "-H", "Authorization: Bearer x",
            "-F", "model=whisper-1", "-F", "language=ms", "-F", "response_format=verbose_json", "-F", "timestamp_granularities[]=word",
            "--form-string", "prompt=" + t, "-F", f"file=@tts/lines/{k}.wav"])
        try:
            if "words" in json.load(open(out)): return
        except Exception: pass
    print("FAIL", t)
with ThreadPoolExecutor(8) as ex: list(ex.map(go, idx.items()))
tot = 0
for t, k in idx.items():
    d = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f"tts/lines/{k}.wav"]))
    tot += d
print("total narration", round(tot, 1))
