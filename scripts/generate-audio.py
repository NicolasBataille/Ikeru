"""
Pre-generate Japanese pronunciation clips and bundle them under
Ikeru/Resources/Audio/ — one .m4a per unique spoken string, named by the first
16 hex chars of SHA-256(text). The app resolves clips with the identical hash
(IkeruCore/Sources/Services/Audio/BundledAudioLocator.swift), so playback is
fully offline with zero user setup; missing clips fall back to on-device synth.

Voice: VOICEVOX (free, redistribution-clean with character credit), speaker 2
(Shikoku Metan, Normal) — clear and neutral. Run the engine locally with no
Docker Desktop, via Apple's native container runtime (macOS 26+):

    brew install container
    container system start                       # accept the kernel install
    container run -d --name voicevox --arch amd64 \\
        docker.io/voicevox/voicevox_engine:cpu-ubuntu20.04-latest
    container ls                                 # note the container IP
    echo <container-ip> > /tmp/voicevox_ip.txt
    python3 scripts/generate-audio.py            # idempotent; skips existing

Run this same command again whenever this file changes (e.g. new kana added
to KanaGroup.swift, or new vocab/sentences in the content bundle) — already
generated clips are skipped, so only the new texts get synthesized.

Texts: all 208 drillable kana (92 base + 50 dakuten + 66 yōon, hiragana +
katakana — see IkeruCore/Sources/Models/Kana/KanaGroup.swift's `characterTable`,
the source of truth this list is matched against) + every N5 vocabulary
reading + every example sentence from Ikeru/Resources/ContentBundles/
n5-content.sqlite, PLUS every "term of the day" reading parsed straight from
IkeruCore's DailyTermCatalog.swift (so the set stays in lock-step with the
catalog) + every example of the grammar points + every line of the
encounters with Sakura.

`--missing` lists the texts that still have no clip, without a voice engine.
"""
import hashlib, json, os, re, sqlite3, subprocess, sys, tempfile, urllib.parse, urllib.request

# `--missing` only lists what has no clip yet: no voice engine needed.
ONLY_MISSING = "--missing" in sys.argv[1:]
IP = "" if ONLY_MISSING else open("/tmp/voicevox_ip.txt").read().strip()
BASE = f"http://{IP}:50021"
SPEAKER = 2  # 四国めたん ノーマル — clear, neutral
OUT = "Ikeru/Resources/Audio"
os.makedirs(OUT, exist_ok=True)

# Base kana (92): unchanged since the pipeline's first version.
HIRAGANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
KATAKANA = "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"

# Dakuten (voiced) kana (50): single code points, safe to iterate char-by-char
# like the base sets above.
HIRAGANA_DAKUTEN = "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽ"
KATAKANA_DAKUTEN = "ガギグゲゴザジズゼゾダヂヅデドバビブベボパピプペポ"

# Yōon (combined digraphs, e.g. きゃ) (66): each entry is TWO code points, so
# these are lists of complete strings, never a string to iterate char-by-char
# — doing so would split each digraph into two orphan kana with no clip.
HIRAGANA_YOON = [
    "きゃ", "きゅ", "きょ", "しゃ", "しゅ", "しょ", "ちゃ", "ちゅ", "ちょ",
    "にゃ", "にゅ", "にょ", "ひゃ", "ひゅ", "ひょ", "みゃ", "みゅ", "みょ",
    "りゃ", "りゅ", "りょ", "ぎゃ", "ぎゅ", "ぎょ", "じゃ", "じゅ", "じょ",
    "びゃ", "びゅ", "びょ", "ぴゃ", "ぴゅ", "ぴょ",
]
KATAKANA_YOON = [
    "キャ", "キュ", "キョ", "シャ", "シュ", "ショ", "チャ", "チュ", "チョ",
    "ニャ", "ニュ", "ニョ", "ヒャ", "ヒュ", "ヒョ", "ミャ", "ミュ", "ミョ",
    "リャ", "リュ", "リョ", "ギャ", "ギュ", "ギョ", "ジャ", "ジュ", "ジョ",
    "ビャ", "ビュ", "ビョ", "ピャ", "ピュ", "ピョ",
]

def key_for(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]

KANA_GROUP_SWIFT = "IkeruCore/Sources/Models/Kana/KanaGroup.swift"

def script_kana_set():
    """Every kana this script knows about (base + dakuten single code points,
    plus yōon digraphs kept as whole strings)."""
    chars = set(HIRAGANA) | set(KATAKANA) | set(HIRAGANA_DAKUTEN) | set(KATAKANA_DAKUTEN)
    chars |= set(HIRAGANA_YOON) | set(KATAKANA_YOON)
    return chars

def swift_kana_set():
    """Best-effort regex parse of KanaGroup.swift's characterTable — matches
    every `character: "X"` literal. Not a Swift parser, just enough to catch
    a drifted or mistyped kana list before it silently ships broken."""
    try:
        src = open(KANA_GROUP_SWIFT, encoding="utf-8").read()
    except FileNotFoundError:
        print(f"WARN: {KANA_GROUP_SWIFT} not found — skipping kana cross-check", flush=True)
        return None
    return set(re.findall(r'character:\s*"([^"]+)"', src))

def verify_kana_against_catalog():
    """Cross-check this script's kana lists against KanaGroup.characterTable,
    the source of truth. This is exactly the guard that would have caught the
    い/じ typo in HIRAGANA_DAKUTEN: the script is idempotent and silent, so a
    missing kana never fails a run — it just never gets a clip, forever.
    Fails loudly (non-zero exit) on any divergence instead of generating a
    partial, silently-broken audio set."""
    swift_set = swift_kana_set()
    if swift_set is None:
        return  # can't verify without the Swift source; don't block on it
    script_set = script_kana_set()
    missing_from_script = swift_set - script_set
    extra_in_script = script_set - swift_set
    if missing_from_script or extra_in_script:
        if missing_from_script:
            print(f"ERROR: kana in {KANA_GROUP_SWIFT} but missing from this script "
                  f"(would never get a bundled clip): {sorted(missing_from_script)}", flush=True)
        if extra_in_script:
            print(f"ERROR: kana in this script but not in {KANA_GROUP_SWIFT} "
                  f"(dead/stale entry): {sorted(extra_in_script)}", flush=True)
        raise SystemExit(1)
    print(f"OK: kana cross-check passed ({len(swift_set)} kana match {KANA_GROUP_SWIFT})", flush=True)

DAILY_TERM_CATALOG = "IkeruCore/Sources/Models/DailyTerm/DailyTermCatalog.swift"

def collect_daily_term_readings():
    """The 🔊 button on the term-of-the-day reveal speaks `term.reading`.
    Parse the readings straight from the Swift catalog so this list never
    drifts from what the app actually pronounces. Matches `reading: "..."`."""
    try:
        src = open(DAILY_TERM_CATALOG, encoding="utf-8").read()
    except FileNotFoundError:
        print(f"WARN: {DAILY_TERM_CATALOG} not found — skipping daily terms", flush=True)
        return []
    return [m.strip() for m in re.findall(r'reading:\s*"([^"]+)"', src) if m.strip()]

def collect_grammar_examples():
    """Every example of a grammar point has a speaker button, not only the
    first one, which the exercise is drawn from."""
    con = sqlite3.connect("Ikeru/Resources/ContentBundles/n5-content.sqlite")
    rows = con.execute("SELECT examples FROM grammar_points WHERE TRIM(COALESCE(examples,'')) != ''").fetchall()
    con.close()
    return [ex.split(" \u2014 ")[0].strip() for (row,) in rows for ex in json.loads(row)]

def collect_encounter_lines():
    """What is said in the encounters with Sakura, by her, by the others and by
    the learner: GuidedTalkView speaks the `ja` of a line, word for word."""
    found = []
    def walk(node):
        if isinstance(node, dict):
            if isinstance(node.get("ja"), str):
                found.append(node["ja"].strip())
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)
    for talk in json.load(open("Ikeru/Resources/ContentBundles/talks.json", encoding="utf-8")):
        walk(talk["turns"])
        walk(talk.get("closing"))
    return found

def collect_texts():
    texts = []
    for ch in HIRAGANA + KATAKANA + HIRAGANA_DAKUTEN + KATAKANA_DAKUTEN:
        texts.append(ch)
    texts.extend(HIRAGANA_YOON)
    texts.extend(KATAKANA_YOON)
    con = sqlite3.connect("Ikeru/Resources/ContentBundles/n5-content.sqlite")
    for (r,) in con.execute("SELECT DISTINCT reading FROM vocabulary WHERE reading IS NOT NULL AND TRIM(reading)!=''"):
        texts.append(r.strip())
    for (s,) in con.execute("SELECT DISTINCT japanese FROM sentences WHERE japanese IS NOT NULL AND TRIM(japanese)!=''"):
        texts.append(s.strip())
    # Phrases d'exemple de grammaire : le PREMIER exemple de chaque point, qui
    # est celui dont l'exercice a trou est tire. Ajoute le 2026-08-19 — 44 des
    # 51 n'avaient aucun clip et retombaient sur la synthese on-device, laquelle
    # peut choisir la mauvaise lecture d'un kanji en contexte (mesure : 日本 ->
    # にっぽん, 何を -> なん). Sur un MOTIF grammatical, une lecture fausse
    # s'imprime plus durablement que sur un mot isole.
    for (ex,) in con.execute(
        "SELECT examples FROM grammar_points WHERE examples IS NOT NULL AND TRIM(examples)!=''"
    ):
        try:
            first = json.loads(ex)[0]
        except (ValueError, IndexError):
            continue
        japanese = first.split(" \u2014 ")[0].strip()
        if japanese:
            texts.append(japanese)
    # Exercice a trou : la phrase completee par CHAQUE option, pas seulement par
    # la bonne. Sans ca l'exercice serait truque — mesure le 2026-08-19, la
    # completion correcte avait un clip 12 fois sur 12 et une completion fausse
    # 1 fois sur 12, donc la bonne reponse s'entendait a la VOIX (clip bundle
    # contre synthese on-device) sans rien connaitre a la grammaire.
    #
    # C'est fini parce que les distracteurs sont figes par point : 51 x 4.
    for cid, ans, dis in con.execute(
        "SELECT cloze_sentence, cloze_answer, cloze_distractors FROM grammar_points "
        "WHERE TRIM(COALESCE(cloze_sentence,'')) != ''"
    ):
        options = [ans] + (json.loads(dis) if dis else [])
        for option in options:
            completed = cid.replace("____", option)
            if completed:
                texts.append(completed)
    con.close()
    # Added at the end, so an interrupted run has done the lessons first.
    texts.extend(collect_daily_term_readings())
    texts.extend(collect_grammar_examples())
    texts.extend(collect_encounter_lines())
    # de-dup, preserve order
    seen, uniq = set(), []
    for t in texts:
        if t not in seen:
            seen.add(t); uniq.append(t)
    return uniq

def synth(text):
    q = urllib.parse.urlencode({"text": text, "speaker": SPEAKER})
    req = urllib.request.Request(f"{BASE}/audio_query?{q}", method="POST")
    with urllib.request.urlopen(req, timeout=60) as r:
        query = r.read()
    req2 = urllib.request.Request(f"{BASE}/synthesis?speaker={SPEAKER}", data=query,
                                  headers={"Content-Type": "application/json"}, method="POST")
    with urllib.request.urlopen(req2, timeout=120) as r:
        return r.read()  # WAV bytes

def main():
    verify_kana_against_catalog()
    texts = collect_texts()
    if ONLY_MISSING:
        missing = [t for t in texts if not os.path.exists(os.path.join(OUT, f"{key_for(t)}.m4a"))]
        print("\n".join(missing))
        print(f"{len(missing)} without a clip, of {len(texts)}", file=sys.stderr)
        return
    print(f"to generate: {len(texts)} unique texts (speaker={SPEAKER})", flush=True)
    done = skipped = failed = 0
    for i, t in enumerate(texts):
        k = key_for(t)
        out_m4a = os.path.join(OUT, f"{k}.m4a")
        if os.path.exists(out_m4a):
            skipped += 1; continue
        try:
            wav = synth(t)
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
                tf.write(wav); wav_path = tf.name
            subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", wav_path, out_m4a],
                           check=True, capture_output=True)
            os.unlink(wav_path)
            done += 1
        except Exception as e:
            failed += 1
            print(f"FAIL [{i}] {t!r}: {e}", flush=True)
        if (i + 1) % 25 == 0:
            print(f"  ...{i+1}/{len(texts)} (new={done} skip={skipped} fail={failed})", flush=True)
    print(f"DONE: generated={done} skipped={skipped} failed={failed} totaltexts={len(texts)}", flush=True)
    # size
    sz = sum(os.path.getsize(os.path.join(OUT,f)) for f in os.listdir(OUT) if f.endswith('.m4a'))
    print(f"audio dir: {len([f for f in os.listdir(OUT) if f.endswith('.m4a')])} files, {sz/1e6:.1f} MB", flush=True)

main()
