#!/usr/bin/env python3
"""Records what the people in the story say (art/voices.bin) with Kokoro (Apache 2.0), and lets Whisper (MIT) listen to check the words.
Not needed to play or change the game: only when lines are new or different. A line that was changed and not recorded
again is simply read, as before. No actor said these lines, a computer made them, and nobody's real voice is imitated.

    ~/voice-tools/venv/bin/python -I tools/voices_make.py [--check] [--only=mae,hank]

Needs ~/voice-tools: a venv with kokoro-onnx and soundfile, and kokoro/kokoro-v1.0.onnx + voices-v1.0.bin
(https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0), and ffmpeg. What's recorded already
(~/voice-tools/lines/cf_*) isn't made again.

voices.bin: see tools/pack.py. Each recording's name is the first 12 letters of sha1("speaker|the text in story.gd")."""
import concurrent.futures as cf, difflib, hashlib, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from pack import pack

HOME = os.path.expanduser("~/voice-tools/")
LINES = HOME + "lines/"
CHECK = HOME + "check/"

# who -> (Kokoro voice, or several mixed; speed; half tones up or down)
VOICES = {
    "sheriff": ("af_kore+af_sarah", 0.97, -1.5), "mae": ("af_bella+af_heart", 1.0, -0.5), "hank": ("am_onyx+am_fenrir", 0.98, -1.5),
    "silas": ("am_onyx+am_santa", 0.88, -1.0), "nell": ("af_nicole+bf_isabella", 0.92, -1.0), "earl": ("am_fenrir+am_puck", 1.04, -1.0),
    "opal": ("af_alloy+af_kore", 0.97, 0.0), "wade": ("am_eric+am_michael", 1.03, -0.5), "danny": ("af_sky+am_puck", 1.06, 3.5),
    "jo": ("af_nova+af_sarah", 1.05, 0.0), "maya": ("af_heart", 1.06, 0.5), "ben": ("am_liam", 1.05, 0.5), "leo": ("am_puck+am_liam", 1.06, 1.0),
    "ruth": ("af_aoede+af_bella", 0.99, -1.5), "dell": ("am_adam+am_onyx", 0.97, -0.5),
    "trees": ("af_nicole", 0.8, 0.0), "trees2": ("am_onyx+am_santa", 0.8, 0.0), "tail": ("am_santa+af_nicole", 0.72, 2.0),
    "twitch": ("bf_isabella+af_nicole", 1.1, 2.5),
    "wade_phone": ("am_eric+am_michael", 1.03, -0.5),
    "ida": ("af_sarah+af_bella", 1.02, -1.0), "amos": ("am_santa+am_adam", 0.9, -1.5), "cora": ("af_heart+af_nova", 1.0, -0.5), "boone": ("am_michael+am_onyx", 0.94, -2.0),
    "junie": ("af_sky+af_heart", 1.08, 4.0), "clay": ("am_fenrir+am_michael", 1.0, -1.0),
}
PHONE = "highpass=f=420,lowpass=f=2800,acompressor=threshold=-26dB:ratio=8:makeup=4,acrusher=bits=9:mode=log:aa=1:mix=0.3,"
TREES = ("[0]asplit[a][b];[a]asetrate=20600,aresample=24000[a1];[b]asetrate=19200,aresample=24000,volume=0.7[b1];[a1][b1]amix=2:duration=longest,"
    "lowpass=f=3200,aecho=0.8:0.6:180|420|800:0.4|0.28|0.18,loudnorm=I=-20:TP=-2,aresample=24000")

# said by someone (or something) who isn't in a conversation: the key in Voices.extra(), who says it, the words
EXTRA = [
    ("tree_0", "trees", "Hey... Hey... over here..."), ("tree_1", "trees", "Over here... over here..."), ("tree_2", "trees", "Help me... please..."),
    ("tree_3", "trees", "Come out. I won't hurt you."), ("tree_4", "trees2", "I can see you."), ("tree_5", "trees", "Why did you leave me out here?"),
    ("tree_6", "trees2", "Over here, quick!"), ("tail", "tail", "Tailypo... tailypo... all I want's my tailypo..."),
    ("earl_whistle", "earl", "That's the whistle from the Deep Line! Talk to me, quick!"), ("danny_hello", "danny", "Hello? Hello?"),
    ("wade_phone1", "wade_phone", "Hello? Is somebody there? Tell Earl it's Wade! Tell him... it's mud soup. He'll know."),
    ("wade_phone2", "wade_phone", "I'm way down under Cinder Gap, with the little ones. I can't get back up the way I came. Bring the old train!"),
    ("wade_phone3", "wade_phone", "The tunnel up to the main line is caved in, in a side tunnel just south of the lamp room. Blow it open and the train can come down. Tell Earl... mud soup..."),
    ("witch_0", "twitch", "Hee hee hee hee!"), ("witch_1", "twitch", "Hee hee hee hee hee!"),
    ("earl_hank", "earl", "Where's Hank? He went after a little light, out across the gorge!"),
]
# how a name or a word is said, where the voice maker gets it wrong
SAY = [(r"\bMae\b", "May"), (r"(?i)\btailypo", "Taylee poe"), (r"(?i)\bpruitt\b", "Prooit"), (r"\bD\. ", "D "), (r"\bNo\. 3\b", "Number three"), (r"'79\b", "seventy-nine"),
    (r"'64\b", "sixty-four"), (r"\b[A-Z]{2,}\b", lambda m: m.group(0).lower())]


def unquote(s):
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def every():
    """(name of the recording, who, what's said) for every line in scripts/data/story.gd."""
    src = open(os.path.join(ROOT, "scripts", "data", "story.gd")).read()
    src = re.sub(r"(?m)^\s*#.*$", "", src)
    string = r'"((?:[^"\\]|\\.)*)"'
    out, who = [], ""
    at = src.index("const NODES")
    for m in re.finditer(r'"speaker":\s*"(\w+)"|"(?:text|text_easy)":\s*' + string + r'|\{"text"|(?m:^const (\w+))', src[at:]):
        if m.group(3) and m.group(3) != "NODES":
            break
        if m.group(1):
            who = m.group(1)
        elif m.group(2) is not None and not m.group(0).startswith("{"):
            before = src[at + m.start() - 1]
            if before != "{":                        # ("{"text": ..." is an answer the player gives: never spoken)
                out.append((who, unquote(m.group(2))))
    i = src.index("const RUMORS")
    body = src[i:src.index("\n}", i)]
    for m in re.finditer(r'"(\w+)":\s*\[(.*?)\]', body, re.S):
        node = re.search(r'"%s":\s*\{"speaker":\s*"(\w+)"' % m.group(1), src)
        for t in re.finditer(string, m.group(2)):
            out.append((node.group(1), unquote(t.group(1))))
    seen = set()
    for w, t in out:
        if (w, t) not in seen and said(t):
            seen.add((w, t))
            yield hashlib.sha1((w + "|" + t).encode()).hexdigest()[:12], w, t
    yield from EXTRA


def said(t):
    """What's in (brackets) is what they do, not what they say."""
    return re.sub(r"\s+([.,!?])", r"\1", re.sub(r"\s+", " ", re.sub(r"\([^)]*\)", "", t))).strip()


def spoken(t):
    t = said(t)
    for a, b in SAY:
        t = re.sub(a, b, t)
    return t


def path(w, t):
    return LINES + "cf_%s_%s.ogg" % (w, hashlib.sha1(json.dumps([VOICES[w], spoken(t), TREES if w.startswith("t") else PHONE if w == "wade_phone" else 2]).encode()).hexdigest()[:12])


def make(todo):
    import numpy as np, soundfile as sf
    from kokoro_onnx import Kokoro
    k = Kokoro(HOME + "kokoro/kokoro-v1.0.onnx", HOME + "kokoro/voices-v1.0.bin")

    def finish(wav, sr, w, out):
        i = np.flatnonzero(np.abs(wav) > 0.006)
        sf.write(out + ".wav", wav[max(0, i[0] - 1700): i[-1] + 1800], sr)
        r = 2 ** (VOICES[w][2] / 12)
        fx = (PHONE if w == "wade_phone" else "") + "highpass=f=80,asetrate=%d,atempo=%.4f,aresample=24000,loudnorm=I=-18:TP=-1.5:LRA=7,aresample=24000" % (round(sr * r), 1 / r)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", out + ".wav"] + (["-filter_complex", TREES] if w.startswith("t") else ["-af", fx]) + ["-ac", "1", "-ar", "24000", out + ".done.wav"], check=True)
        done, _ = sf.read(out + ".done.wav", dtype="float32")
        sf.write(out + ".part.ogg", done, 24000, format="OGG", subtype="VORBIS", compression_level=0.75)
        os.remove(out + ".done.wav")
        os.remove(out + ".wav")
        os.rename(out + ".part.ogg", out)

    with cf.ThreadPoolExecutor(4) as pool:
        jobs = []
        for n, (w, t) in enumerate(todo):
            names, speed, _ = VOICES[w]
            style = sum(k.get_voice_style(x) for x in names.split("+")) / len(names.split("+"))
            wav, sr = k.create(spoken(t), voice=style, speed=speed, lang="en-us")
            jobs.append(pool.submit(finish, wav, sr, w, path(w, t)))
            if n % 25 == 0:
                print("%d/%d %s: %s" % (n, len(todo), w, spoken(t)[:70]), flush=True)
        for j in jobs:
            j.result()


def letters(s):
    return re.sub(r"[^a-z ]", "", s.lower().replace("-", " ")).split()


def check(lines):
    """Every line on its own through Whisper: does it hear what was meant?"""
    model = os.path.expanduser("~/video-tools/models/ggml-large-v3-turbo.bin")
    os.makedirs(CHECK, exist_ok=True)

    def one(q):
        w = CHECK + os.path.basename(path(q[1], q[2]))[:-4] + ".wav"
        if not os.path.exists(w + ".txt"):
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path(q[1], q[2]), "-af", "apad=pad_dur=0.6", "-ar", "16000", "-ac", "1", w], check=True)
        return w
    with cf.ThreadPoolExecutor(8) as pool:
        wav = list(pool.map(one, lines))
    todo = [w for w in wav if not os.path.exists(w + ".txt")]
    with cf.ThreadPoolExecutor(3) as pool:
        list(pool.map(lambda i: subprocess.run(["whisper-cli", "-m", model, "-l", "en", "-nt", "-np", "-otxt"] + todo[i:i + 20], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL), range(0, len(todo), 20)))
    bad = []
    for q, w in zip(lines, wav):
        heard = re.sub(r"\s+", " ", open(w + ".txt").read()).strip() if os.path.exists(w + ".txt") else ""
        r = difflib.SequenceMatcher(None, " ".join(letters(spoken(q[2]))), " ".join(letters(heard))).ratio()
        if r < 0.93:
            bad.append((r, q[1], spoken(q[2]), heard))
    print("checked %d: %d sound different" % (len(lines), len(bad)))
    for b in sorted(bad):
        print("  %.2f %s: %s  <- %s" % b)


if __name__ == "__main__":
    only = next((a[7:].split(",") for a in sys.argv if a.startswith("--only=")), None)
    lines = list(every())
    if "--list" in sys.argv:
        for q in lines:
            print("%s %s: %s" % (q[0], q[1], spoken(q[2])))
        sys.exit()
    some = [q for q in lines if not only or q[1] in only]
    todo = [(q[1], q[2]) for q in some if not os.path.exists(path(q[1], q[2]))]
    print("%d lines, %d to record" % (len(some), len(todo)), flush=True)
    if todo:
        make(todo)
    if "--check" in sys.argv:
        check(some)
    if not only:
        pack(os.path.join(ROOT, "art", "voices.bin"), [(q[0], path(q[1], q[2])) for q in lines])
