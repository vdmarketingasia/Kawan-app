import json, os, copy
B = json.load(open("script.json"))
chapters = {}
for b in B:
    if b["type"] == "chapter": chapters[b["n"]] = dict(color=b["color"], title=b["title"], emoji=b["emoji"])
PLAN = {  # beat indices from script.json
 1: [3, 7, 8, 9, 10],
 2: [12, 14, 17, 18, 19],
 3: [21, 24, 26, 28],
 4: [31, 32, 35, 36, 37],
 5: [40, 41, 42, 43, 46, 47, 48],
 6: [51, 52, 53, 54, 56, 57, 58],
 7: [60, 61, 62, 63, 64],
 8: [68, 69, 70, 71, 72, 73],
}
HOOK = {
 1: ("KIRA CEPAT!", "Awak boleh kira laju? Jom cuba!"),
 2: ("TAMBAH & TOLAK!", "Adik makan donat... tinggal berapa? Jom kira!"),
 3: ("LOMPAT & DARAB!", "Katak ni lompat dua-dua! Boleh ikut?"),
 4: ("DUIT MALAYSIA!", "Awak kenal duit Malaysia? Jom uji!"),
 5: ("ENGLISH WORDS!", "Kucing dalam English apa? Jom belajar!"),
 6: ("BENTUK APA?", "Jom cari bentuk! Boleh teka semua?"),
 7: ("TERAPUNG ATAU TENGGELAM?", "Terapung atau tenggelam? Teka dulu!"),
 8: ("CABARAN JUARA!", "Cabaran juara! Tiga saat je setiap soalan! Sedia?"),
}
NEXT = {
 1: ("5 + 5 = ?", "Part dua: lima tambah lima, berapa? Tonton video seterusnya!"),
 2: ("2, 4, 6, ?", "Part tiga: dua, empat, enam... lepas tu apa? Tonton video seterusnya!"),
 3: ("Duit merah = RM ?", "Part empat: duit kertas warna merah, berapa ringgit? Tonton video seterusnya!"),
 4: ("🐘 = ?", "Part lima: apa English untuk gajah? Tonton video seterusnya!"),
 5: ("🫓 = ?", "Part enam: roti canai bentuk apa? Tonton video seterusnya!"),
 6: ("🪨 = ?", "Part tujuh: batu, terapung atau tenggelam? Tonton video seterusnya!"),
 7: ("3 SAAT JE!", "Part lapan: cabaran juara! Tiga saat je setiap soalan. Berani cuba?"),
 8: ("🏆 JUARA!", "Awak memang juara! Subscribe untuk kuiz baharu setiap minggu!"),
}
for n, idxs in PLAN.items():
    beats = [dict(type="hook", n=n, title=HOOK[n][0], say=HOOK[n][1])]
    for i in idxs:
        b = copy.deepcopy(B[i]); assert b["type"] in ("teach", "quiz"), (n, i, b["type"])
        if b["type"] == "quiz": b["secs"] = 3
        beats.append(b)
    nx = dict(type="next", say=NEXT[n][1], big=NEXT[n][0])
    if n < 8: nx.update(label=f"PART {n + 1}", ntitle=chapters[n + 1]["title"], nemoji=chapters[n + 1]["emoji"], ncolor=chapters[n + 1]["color"], cta="Tonton seterusnya!")
    else: nx.update(label="TAHNIAH!", ntitle="Kuiz baharu setiap minggu", nemoji="🔔", cta="Subscribe!")
    beats.append(nx)
    os.makedirs(f"shorts/s{n}", exist_ok=True)
    json.dump(dict(part=n, total=8, chapters=chapters, beats=beats), open(f"shorts/s{n}/script.json", "w"), ensure_ascii=False)
print("ok")
