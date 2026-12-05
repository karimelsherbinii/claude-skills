#!/usr/bin/env python3
"""check_images.py <store_dir> — checks every screenshot/graphic under <repo>/store against the
sizes the stores accept, without any third-party module (reads PNG/JPEG headers itself).
Prints OK / BLOCK lines; exit 2 when something would be rejected."""
import os, struct, sys

# App Store Connect accepted screenshot sizes (portrait; landscape = swapped). Keep in sync
# with references/screenshots.md.
IOS = {
    "iPhone 6.9": [(1320, 2868), (1290, 2796), (1260, 2736)],
    "iPhone 6.5": [(1284, 2778), (1242, 2688)],
    "iPhone 6.3": [(1206, 2622), (1179, 2556)],
    "iPhone 6.1": [(1170, 2532), (1125, 2436), (1080, 2340)],
    "iPhone 5.5": [(1242, 2208)],
    "iPad 13":    [(2064, 2752), (2048, 2732)],
    "iPad 11":    [(1668, 2420), (1668, 2388), (1640, 2360), (1488, 2266)],
}

def size(path):
    with open(path, "rb") as f:
        head = f.read(26)
        if head[:8] == b"\x89PNG\r\n\x1a\n":
            return struct.unpack(">II", head[16:24])
        if head[:2] == b"\xff\xd8":
            f.seek(2)
            while True:
                b = f.read(1)
                while b and b != b"\xff":
                    b = f.read(1)
                while b == b"\xff":
                    b = f.read(1)
                if not b:
                    return None
                m = b[0]
                if m in (0xC0, 0xC1, 0xC2):
                    f.read(3)
                    h, w = struct.unpack(">HH", f.read(4))
                    return w, h
                ln = struct.unpack(">H", f.read(2))[0]
                f.seek(ln - 2, 1)
    return None

def ios_class(w, h):
    for name, sizes in IOS.items():
        if (w, h) in sizes or (h, w) in sizes:
            return name
    return None

def main(root):
    bad = 0
    seen = 0
    for dp, _, files in os.walk(root):
        for fn in sorted(files):
            if not fn.lower().endswith((".png", ".jpg", ".jpeg")) or ".bak-" in dp:
                continue
            p = os.path.join(dp, fn); rel = os.path.relpath(p, root); seen += 1
            s = size(p)
            if not s:
                print(f"BLOCK: {rel}: not a readable PNG/JPEG"); bad += 1; continue
            w, h = s; mb = os.path.getsize(p) / 1e6
            if "/ios/" in "/" + rel.replace(os.sep, "/"):
                c = ios_class(w, h)
                if c: print(f"OK: {rel} {w}x{h} ({c})")
                else: print(f"BLOCK: {rel} {w}x{h} is not an App Store size"); bad += 1
                continue
            low = fn.lower()
            if low.startswith("featuregraphic"):
                ok = (w, h) == (1024, 500); what = "feature graphic must be 1024x500"
            elif low.startswith("icon"):
                ok = (w, h) == (512, 512); what = "Play icon must be 512x512"
            elif low.startswith("tvbanner"):
                ok = (w, h) == (1280, 720); what = "TV banner must be 1280x720"
            else:   # Play screenshots: 320..3840 px a side, long side at most 2x the short one
                ok = 320 <= min(w, h) and max(w, h) <= 3840 and max(w, h) <= 2 * min(w, h)
                what = "Play screenshot sides 320-3840 px, ratio at most 2:1"
            if ok and mb > 8:
                ok = False; what = f"file is {mb:.1f} MB (max 8 MB)"
            print(f"{'OK' if ok else 'BLOCK'}: {rel} {w}x{h}" + ("" if ok else f" — {what}"))
            bad += 0 if ok else 1
    print(f"INFO: {seen} images checked, {bad} rejected")
    return 2 if bad else 0

if __name__ == "__main__":
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        sys.exit("usage: check_images.py <repo>/store")
    sys.exit(main(sys.argv[1]))
