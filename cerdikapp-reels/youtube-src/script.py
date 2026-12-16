# Lesson script for the 10-minute kids video. Writes script.json (list of beats).
import json

N = ["kosong", "satu", "dua", "tiga", "empat", "lima", "enam", "tujuh", "lapan", "sembilan", "sepuluh"]
B = []
def ch(n, title, emoji, color, say): B.append(dict(type="chapter", n=n, title=title, emoji=emoji, color=color, say=say))
def teach(say, **k): B.append(dict(type="teach", say=say, **k))
def quiz(q, options, ans, a, secs=4, **k): B.append(dict(type="quiz", q=q, options=options, answer=ans, a=a, secs=secs, **k))

# ---- intro
B.append(dict(type="video", src="intro", frame="full"))
B.append(dict(type="title", title="Jom Belajar<br>Sambil Main!", sub="Nombor · Tambah · Darab · Duit · English · Bentuk · Sains",
              say="Hai kawan-kawan! Saya Kak Cerdik. Hari ni kita belajar banyak benda best! Setiap kali awak jawab betul, kita dapat satu bintang. Sedia? Jom!"))

# ---- 1 counting
ch(1, "Jom Kira!", "🔢", "#FF8A3D", "Bab satu! Jom kira!")
teach("Jom kira buah epal! Satu, dua, tiga!", items=["🍎"]*3, count=True)
teach("Pisang pula! Satu, dua, tiga, empat, lima!", items=["🍌"]*5, count=True)
teach("Wah, banyaknya ikan! Satu, dua, tiga, empat, lima, enam, tujuh!", items=["🐟"]*7, count=True)
teach("Sekarang kira bintang laju-laju sampai sepuluh! Satu, dua, tiga, empat, lima, enam, tujuh, lapan, sembilan, sepuluh!", items=["⭐"]*10, count=True)
quiz("Ada berapa ekor itik? Jawab cepat!", ["3", "4", "5"], 1, "Empat! Betul! Satu bintang untuk awak!", items=["🦆"]*4)
quiz("Berapa biji kek cawan ni?", ["6", "8", "5"], 0, "Enam! Pandainya!", items=["🧁"]*6)
quiz("Kira kereta ni!", ["10", "7", "9"], 2, "Sembilan! Hebat!", items=["🚗"]*9)
quiz("Nombor mana lebih besar? Lapan, atau tiga?", ["8", "3"], 0, "Lapan lebih besar daripada tiga! Betul!", big="8   atau   3")

# ---- 2 add / subtract
ch(2, "Tambah & Tolak", "➕", "#2EC4B6", "Bab dua! Tambah dan tolak!")
teach("Tambah maksudnya kita kumpulkan. Dua oren, tambah satu oren, jadi tiga oren!", items=["🍊"]*3, big="2 + 1 = 3", split=2)
teach("Tiga belon, tambah dua belon. Kira sama-sama... lima belon!", items=["🎈"]*5, big="3 + 2 = 5", split=3)
teach("Tolak pula maksudnya kita ambil keluar. Ada lima donat, Adik makan dua. Tinggal tiga!", items=["🍩"]*5, big="5 − 2 = 3", take=2)
teach("Enam burung atas pokok, dua terbang pergi. Tinggal empat!", items=["🐦"]*6, big="6 − 2 = 4", take=2)
quiz("Empat tambah dua, berapa?", ["5", "6", "7"], 1, "Enam! Betul!", big="4 + 2 = ?")
quiz("Tujuh tolak tiga?", ["4", "3", "5"], 0, "Empat! Bijaknya!", big="7 − 3 = ?")
quiz("Lima tambah lima?", ["10", "9", "11"], 0, "Sepuluh! Sama macam jari tangan kita!", big="5 + 5 = ?")
quiz("Ada lapan gula-gula. Adik bagi kawan tiga. Tinggal berapa?", ["6", "5", "4"], 1, "Lima! Baiknya Adik kongsi!", items=["🍬"]*8, big="8 − 3 = ?")

# ---- 3 skip counting / multiplication
ch(3, "Lompat Kiraan & Darab", "🐸", "#7CB518", "Bab tiga! Jom lompat macam katak!")
teach("Kita lompat dua-dua. Dua, empat, enam, lapan, sepuluh!", hop=2, max=10)
teach("Sekarang lompat lima-lima! Lima, sepuluh, lima belas, dua puluh!", hop=5, max=20)
teach("Lompat sepuluh-sepuluh! Sepuluh, dua puluh, tiga puluh, empat puluh, lima puluh!", hop=10, max=50)
teach("Darab ialah tambah yang berulang. Tiga kumpulan, setiap kumpulan ada dua biji telur. Dua, empat, enam! Tiga darab dua, sama dengan enam!", groups=3, per=2, emoji="🥚", big="3 × 2 = 6")
teach("Dua kumpulan kucing, setiap kumpulan lima ekor. Lima, sepuluh! Dua darab lima, sama dengan sepuluh!", groups=2, per=5, emoji="🐱", big="2 × 5 = 10")
quiz("Empat kumpulan, setiap satu ada dua kasut. Berapa semuanya?", ["6", "8", "10"], 1, "Lapan! Dua, empat, enam, lapan!", groups=4, per=2, emoji="👟", big="4 × 2 = ?")
quiz("Tiga darab lima?", ["15", "10", "12"], 0, "Lima belas! Lima, sepuluh, lima belas!", groups=3, per=5, emoji="🌸", big="3 × 5 = ?")
quiz("Apa nombor seterusnya? Dua, empat, enam...?", ["7", "8", "9"], 1, "Lapan! Kita lompat dua-dua!", big="2, 4, 6, ?")
quiz("Sepuluh, dua puluh, tiga puluh...?", ["31", "40", "50"], 1, "Empat puluh! Hebat!", big="10, 20, 30, ?")

# ---- 4 Malaysian money
ch(4, "Duit Malaysia", "💰", "#F4B400", "Bab empat! Jom kenal duit Malaysia!")
teach("Ini duit syiling Malaysia! Sepuluh sen, dua puluh sen, dan lima puluh sen!", money=["10s", "20s", "50s"])
teach("Ini duit kertas. Satu ringgit warna biru, lima ringgit warna hijau, sepuluh ringgit warna merah!", money=["RM1", "RM5", "RM10"])
teach("Dua syiling lima puluh sen, sama dengan satu ringgit! Sebab seratus sen ialah satu ringgit.", money=["50s", "50s", "=", "RM1"], big="50 sen + 50 sen = RM1")
B.append(dict(type="video", src="kedai", frame="phone", say="Dalam game kedai CerdikApp, kita boleh berlatih kenal duit macam ni. Seronoknya!"))
quiz("Syiling mana dua puluh sen?", ["10s", "20s", "50s"], 1, "Dua puluh sen! Betul!", optmoney=True)
quiz("Duit kertas warna merah ni, berapa?", ["RM1", "RM5", "RM10"], 2, "Sepuluh ringgit! Pandai!", money=["RM10"])
quiz("Dua puluh sen tambah dua puluh sen?", ["30 sen", "40 sen", "50 sen"], 1, "Empat puluh sen! Hebat!", money=["20s", "20s"])
quiz("Aiskrim harga satu ringgit. Adik bagi lima ringgit. Baki berapa?", ["RM3", "RM4", "RM6"], 1, "Empat ringgit! Kira baki pun pandai!", items=["🍦"], big="RM5 − RM1 = ?")

# ---- 5 English words
ch(5, "English Words", "🔤", "#1982C4", "Bab lima! Jom cakap English!")
for e, m, en in [("🐱", "Kucing", "Cat"), ("🐶", "Anjing", "Dog"), ("🐘", "Gajah", "Elephant"), ("🐦", "Burung", "Bird"), ("🍎", "Epal", "Apple"), ("🚗", "Kereta", "Car")]:
    teach(f"{m}, dalam English... {en}! {en}!", word=[e, m, en])
quiz("Apa English untuk ikan?", ["Bird", "Fish", "Cat"], 1, "Fish! Ikan ialah fish!", items=["🐟"])
quiz("Apa English untuk gajah?", ["Elephant", "Lion", "Dog"], 0, "Elephant! Betul!", items=["🐘"])
quiz("Mana satu banana?", ["🍎", "🍌", "🍇"], 1, "Ini banana! Banana ialah pisang. Bagus!", emojiopts=True, big="Banana = ?")
quiz("Apa English untuk bulan?", ["Sun", "Star", "Moon"], 2, "Moon! Bulan ialah moon!", items=["🌙"])

# ---- 6 shapes
ch(6, "Bentuk", "🔺", "#8E44AD", "Bab enam! Jom cari bentuk!")
teach("Ini bulatan! Bulat macam bola dan biskut!", shape="circle", name="Bulatan", ex=["⚽", "🍪"])
teach("Segi tiga ada tiga sisi! Macam kepingan piza!", shape="triangle", name="Segi Tiga", ex=["🍕"])
teach("Segi empat sama, empat sisi sama panjang!", shape="square", name="Segi Empat Sama", ex=["🎁"])
teach("Segi empat tepat, macam pintu dan buku!", shape="rect", name="Segi Empat Tepat", ex=["🚪", "📕"])
teach("Bentuk bintang ada lima hujung!", shape="star", name="Bintang", ex=["⭐"])
quiz("Roti canai bentuk apa?", ["Bulatan", "Segi Tiga", "Segi Empat"], 0, "Bulatan! Sedapnya roti canai!", items=["🫓"])
quiz("Berapa sisi segi tiga?", ["3", "4", "5"], 0, "Tiga sisi! Betul!", shape="triangle")
quiz("Kotak hadiah ni bentuk apa?", ["Bulatan", "Segi Empat Sama", "Segi Tiga"], 1, "Segi empat sama!", items=["🎁"])

# ---- 7 float or sink
ch(7, "Terapung atau Tenggelam?", "🌊", "#0096C7", "Bab tujuh! Sains! Terapung, atau tenggelam?")
teach("Benda ringan macam daun, biasanya terapung. Benda berat macam batu, tenggelam!", tank=[["🍃", 1], ["🪨", 0]])
for e, nm, f, said in [("🦆", "Itik mainan", 1, "Itik mainan terapung!"), ("🪨", "Batu", 0, "Batu tenggelam!"), ("⚽", "Bola", 1, "Bola terapung! Sebab ada udara di dalamnya."),
                        ("🔑", "Kunci", 0, "Kunci tenggelam!"), ("🍃", "Daun", 1, "Daun terapung!"), ("🪙", "Syiling", 0, "Syiling tenggelam!")]:
    quiz(f"{nm}, terapung atau tenggelam?", ["Terapung", "Tenggelam"], 0 if f else 1, said, tank=[[e, f]], secs=3)

# ---- 8 champion round
ch(8, "Cabaran Juara!", "🏆", "#E63946", "Cabaran juara! Soalan laju-laju. Tiga saat je! Sedia?")
quiz("Kira cepat!", ["4", "5", "6"], 1, "Lima!", items=["🐝"]*5, secs=3)
quiz("Tiga tambah empat?", ["6", "7", "8"], 1, "Tujuh!", big="3 + 4 = ?", secs=3)
quiz("Dua darab tiga?", ["5", "6", "8"], 1, "Enam! Betul!", big="2 × 3 = ?", secs=3)
quiz("Apa English untuk kucing?", ["Dog", "Cat", "Cow"], 1, "Cat!", items=["🐱"], secs=3)
quiz("Pintu bentuk apa?", ["Bulatan", "Segi Empat Tepat", "Segi Tiga"], 1, "Segi empat tepat!", items=["🚪"], secs=3)
quiz("Batu, terapung atau tenggelam?", ["Terapung", "Tenggelam"], 1, "Tenggelam! Awak juara!", items=["🪨"], secs=3)


B.append(dict(type="end", say="Wah! Hebatnya kawan-kawan! Hari ni kita belajar nombor, tambah, tolak, darab, duit, English, bentuk dan sains. Awak memang juara!"))
B.append(dict(type="promo", say="Mak ayah, kalau nak anak terus belajar sambil main, cuba CerdikApp. Ada level percuma untuk cuba dulu!"))
B.append(dict(type="video", src="outro", frame="full"))
B.append(dict(type="sub", say="Jangan lupa subscribe dan tekan loceng. Jumpa lagi dalam video seterusnya. Bye bye!"))

json.dump(B, open("script.json", "w"), ensure_ascii=False, indent=0)
print(len(B), "beats,", sum(1 for b in B if b["type"] == "quiz"), "quizzes")
