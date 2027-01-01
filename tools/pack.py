"""Many small ogg files in one (art/voices.bin, art/sounds.bin): 4 bytes "CFS1", 4 bytes length of the list, the list as JSON
{name: [start, length, seconds], ...}, then the ogg files one after the other. autoload/sound_pack.gd reads it."""
import concurrent.futures as cf, json, os, struct, subprocess


def seconds(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p], capture_output=True, text=True, check=True).stdout)


def pack(out, files):
    index, blob = {}, b""
    with cf.ThreadPoolExecutor(8) as pool:
        long = list(pool.map(lambda q: seconds(q[1]), files))
    for (name, p), s in zip(files, long):
        assert name not in index, name
        d = open(p, "rb").read()
        index[name] = [len(blob), len(d), round(s, 2)]
        blob += d
    head = json.dumps(index, separators=(",", ":")).encode()
    with open(out, "wb") as f:
        f.write(b"CFS1" + struct.pack("<I", len(head)) + head + blob)
    print("%s: %d recordings, %.0f s, %.1f MB" % (os.path.basename(out), len(files), sum(long), (len(blob) + len(head)) / 1e6))
