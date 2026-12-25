#!/usr/bin/env python3
"""Give a built app its own ID (the Mach-O LC_UUID), one per processor type.

    own_id.py "builds/Cryptid Forest.app/Contents/MacOS/Cryptid Forest" io.github.example.game

Every game exported from Godot's ready-made template carries the template's ID. macOS files its Local Network
permission under that ID, so with two such games on one Mac the "no" (or "not asked yet") of one can block the
other, even when it's switched on in System Settings: joining over Wi-Fi then fails with nothing to see.
(Apple, TN3179: an ID shared with other programs makes local network privacy "behave weirdly".)
The new ID comes from the app's name, so it's the same in every version. Sign the app again afterwards.
"""
import struct
import sys
import uuid

FAT_MAGIC, FAT_MAGIC_64, MACHO_64, LC_UUID = 0xCAFEBABE, 0xCAFEBABF, 0xFEEDFACF, 0x1B


def slices(data):
    magic, count = struct.unpack_from(">II", data, 0)
    if magic not in (FAT_MAGIC, FAT_MAGIC_64):
        return [0]
    size, fmt = (20, ">iiIII") if magic == FAT_MAGIC else (32, ">iiQQII")
    return [struct.unpack_from(fmt, data, 8 + i * size)[2] for i in range(count)]


def main():
    path, app_id = sys.argv[1:3]
    with open(path, "r+b") as f:
        data = f.read()
        done = 0
        for start in slices(data):
            magic, cpu, _sub, _type, commands = struct.unpack_from("<IIIII", data, start)
            if magic != MACHO_64:
                sys.exit("own_id: not a 64-bit Mac program at %d" % start)
            at = start + 32
            for _ in range(commands):
                cmd, size = struct.unpack_from("<II", data, at)
                if cmd == LC_UUID:
                    new = uuid.uuid5(uuid.NAMESPACE_DNS, "%s.%x" % (app_id, cpu))
                    f.seek(at + 8)
                    f.write(new.bytes)
                    print("own_id: %s %x -> %s" % (app_id, cpu, str(new).upper()))
                    done += 1
                    break
                at += size
            else:
                sys.exit("own_id: no ID found at %d" % start)
        if done == 0:
            sys.exit("own_id: nothing changed")


if __name__ == "__main__":
    main()
