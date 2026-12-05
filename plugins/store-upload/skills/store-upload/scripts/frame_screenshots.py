#!/usr/bin/env python3
"""frame_screenshots.py <repo> [--only 01_home] [--keep-html]

Turns raw captures (store/raw/...) into store-ready marketing screenshots: brand background,
a headline per language, the capture inside a device frame — rendered by headless Chrome so
Arabic shaping and RTL are right. Reads <repo>/store/screens.json (see
references/screenshots.md; `--init` writes a starter file). Writes:
  ios-6.9        store/ios/screenshots/<apple-locale>/NN_<raw>_iphone69.png   1320x2868
  ipad-13        store/ios/screenshots/<apple-locale>/NN_<raw>_ipad13.png     2064x2752
  android-phone  store/android/<play-locale>/images/phoneScreenshots/NN_<raw>.png 1080x1920
  android-feature store/android/<play-locale>/images/featureGraphic.png      1024x500
No third-party Python modules. Exit 2 on any failure."""
import glob, html, json, os, shutil, subprocess, sys, tempfile

TARGETS = {
    "ios-6.9":       {"w": 1320, "h": 2868, "store": "ios",     "raw": "iphone",  "tag": "iphone69"},
    "ipad-13":       {"w": 2064, "h": 2752, "store": "ios",     "raw": "ipad",    "tag": "ipad13"},
    "android-phone": {"w": 1080, "h": 1920, "store": "android", "raw": "android", "tag": ""},
}
STARTER = {
    "style": {
        "background": "linear-gradient(165deg, #0F5C4D 0%, #0A3A31 100%)",
        "text_color": "#FFFFFF",
        "subtitle_color": "rgba(255,255,255,0.82)",
        "font": "'SF Arabic', 'Geeza Pro', 'Tajawal', system-ui, sans-serif",
        "font_file": "",
        "frame_color": "#111111"
    },
    "locales": {
        "ar":    {"play": "ar",    "apple": "ar-SA", "dir": "rtl"},
        "en-US": {"play": "en-US", "apple": "en-US", "dir": "ltr"}
    },
    "targets": ["ios-6.9", "android-phone"],
    "feature_graphic": {"title": {"ar": "اسم التطبيق", "en-US": "App name"}},
    "screens": [
        {"raw": "01_home", "title": {"ar": "عنوان قصير يقول الفائدة", "en-US": "Short benefit headline"},
         "subtitle": {"ar": "", "en-US": ""}}
    ]
}

def chrome():
    for c in ["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
              "/Applications/Chromium.app/Contents/MacOS/Chromium",
              shutil.which("google-chrome") or "", shutil.which("chromium") or ""]:
        if c and os.path.exists(c):
            return c
    sys.exit("BLOCK: Chrome/Chromium not found — brew install --cask google-chrome")

def find_raw(repo, kind, locale, name):
    """newest capture for this kind/locale (falls back to the 'default' locale)."""
    plat = "android" if kind == "android" else "ios"
    for loc in (locale, "default"):
        hits = glob.glob(os.path.join(repo, "store", "raw", plat, loc, "*", name + ".png"))
        if kind == "ipad":   hits = [h for h in hits if "ipad" in h.lower()]
        if kind == "iphone": hits = [h for h in hits if "ipad" not in h.lower()]
        if hits:
            return max(hits, key=os.path.getmtime)
    return None

def page(w, h, style, dirn, title, subtitle, img, tablet):
    font_face = ""
    if style.get("font_file"):
        font_face = "@font-face{font-family:'Brand';src:url('file://%s');}" % style["font_file"]
    fam = ("'Brand', " if font_face else "") + style.get("font", "system-ui")
    pad = int(w * 0.07)
    title_px = int(w * (0.062 if not tablet else 0.05))
    sub_px = int(title_px * 0.55)
    frame_w = int(w * (0.80 if not tablet else 0.78))
    radius = int(frame_w * (0.11 if not tablet else 0.05))
    bezel = int(frame_w * (0.025 if not tablet else 0.02))
    sub = f'<div class="s">{html.escape(subtitle)}</div>' if subtitle else ""
    return f"""<!doctype html><html dir="{dirn}"><head><meta charset="utf-8"><style>
{font_face}
*{{margin:0;padding:0;box-sizing:border-box}}
html,body{{width:{w}px;height:{h}px;overflow:hidden}}
body{{background:{style.get('background','#0F5C4D')};font-family:{fam};display:flex;flex-direction:column;align-items:center}}
.cap{{width:100%;padding:{int(h*0.05)}px {pad}px {int(h*0.03)}px;text-align:center}}
.t{{color:{style.get('text_color','#fff')};font-size:{title_px}px;font-weight:800;line-height:1.25}}
.s{{color:{style.get('subtitle_color','rgba(255,255,255,.8)')};font-size:{sub_px}px;margin-top:{int(sub_px*0.6)}px;line-height:1.4}}
.dev{{flex:1;display:flex;align-items:flex-start;justify-content:center;width:100%;overflow:hidden}}
.frame{{width:{frame_w}px;background:{style.get('frame_color','#111')};padding:{bezel}px;border-radius:{radius}px;
  box-shadow:0 {int(w*0.02)}px {int(w*0.06)}px rgba(0,0,0,.35)}}
.frame img{{display:block;width:100%;border-radius:{max(radius-bezel,0)}px}}
</style></head><body><div class="cap"><div class="t">{html.escape(title)}</div>{sub}</div>
<div class="dev"><div class="frame"><img src="file://{img}"></div></div></body></html>"""

def feature_page(style, dirn, title, icon):
    ic = f'<img src="file://{icon}" style="width:220px;height:220px;border-radius:48px">' if icon else ""
    fam = style.get("font", "system-ui")
    return f"""<!doctype html><html dir="{dirn}"><head><meta charset="utf-8"><style>
*{{margin:0;padding:0}} html,body{{width:1024px;height:500px;overflow:hidden}}
body{{background:{style.get('background','#0F5C4D')};font-family:{fam};display:flex;align-items:center;justify-content:center;gap:56px}}
.t{{color:{style.get('text_color','#fff')};font-size:76px;font-weight:800;max-width:640px;line-height:1.2}}
</style></head><body>{ic}<div class="t">{html.escape(title)}</div></body></html>"""

def render(chrome_bin, html_text, w, h, out, keep):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    fd, path = tempfile.mkstemp(suffix=".html"); os.close(fd)
    with open(path, "w", encoding="utf-8") as f:
        f.write(html_text)
    if os.path.exists(out):
        os.remove(out)
    prof = tempfile.mkdtemp(prefix="frame-chrome-")   # a throwaway profile: fast start, no first-run UI
    cmd = [chrome_bin, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
           "--no-first-run", "--no-default-browser-check", f"--user-data-dir={prof}",
           "--allow-file-access-from-files", "--virtual-time-budget=4000",
           f"--window-size={w},{h}", f"--screenshot={out}", "file://" + path]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=120); err = r.stderr
    except subprocess.TimeoutExpired:
        err = "timeout"
    shutil.rmtree(prof, ignore_errors=True)
    if not keep:
        os.remove(path)
    # Chrome sometimes exits non-zero on teardown after writing the file: the file is the result
    if not os.path.exists(out) or os.path.getsize(out) == 0:
        print(f"BLOCK: render failed for {out}: {err[-300:]}"); return False
    return True

def main():
    a = sys.argv[1:]
    if not a or a[0].startswith("-"):
        sys.exit(__doc__)
    repo = os.path.abspath(a[0]); cfgp = os.path.join(repo, "store", "screens.json")
    if "--init" in a:
        if os.path.exists(cfgp): sys.exit(f"BLOCK: {cfgp} exists")
        os.makedirs(os.path.dirname(cfgp), exist_ok=True)
        json.dump(STARTER, open(cfgp, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
        print(f"OK: wrote {cfgp} — set colors, font, headlines and the raw names"); return 0
    if not os.path.exists(cfgp):
        sys.exit(f"BLOCK: no {cfgp} — run with --init first")
    only = a[a.index("--only") + 1] if "--only" in a else None
    keep = "--keep-html" in a
    cfg = json.load(open(cfgp, encoding="utf-8")); style = cfg.get("style", {})
    cb = chrome(); bad = made = 0
    for loc, lm in cfg.get("locales", {}).items():
        dirn = lm.get("dir", "ltr")
        for i, sc in enumerate(cfg.get("screens", []), 1):
            if only and sc["raw"] != only: continue
            title = sc.get("title", {}).get(loc, ""); subtitle = sc.get("subtitle", {}).get(loc, "")
            for tname in cfg.get("targets", []):
                t = TARGETS.get(tname)
                if not t: print(f"BLOCK: unknown target {tname}"); bad += 1; continue
                raw = find_raw(repo, t["raw"], loc, sc["raw"])
                if not raw and t["raw"] == "android":
                    raw = find_raw(repo, "iphone", loc, sc["raw"])
                    if raw: print(f"WARN: {sc['raw']}: no Android capture, using the iPhone one for Play")
                if not raw:
                    print(f"WARN: {sc['raw']}: no {t['raw']} capture for {loc} — skipped {tname}"); continue
                nn = sc["raw"] if sc["raw"][:2].isdigit() else f"{i:02d}_{sc['raw']}"
                if t["store"] == "ios":
                    out = os.path.join(repo, "store", "ios", "screenshots", lm.get("apple", loc),
                                       f"{nn}_{t['tag']}.png")
                else:
                    out = os.path.join(repo, "store", "android", lm.get("play", loc), "images", "phoneScreenshots", nn + ".png")
                ok = render(cb, page(t["w"], t["h"], style, dirn, title, subtitle, raw, t["raw"] == "ipad"),
                            t["w"], t["h"], out, keep)
                made += ok; bad += (not ok)
                if ok: print(f"OK: {os.path.relpath(out, repo)}")
        fg = cfg.get("feature_graphic")
        if fg and not only and "android-phone" in cfg.get("targets", []):
            icons = glob.glob(os.path.join(repo, "store", "android", lm.get("play", loc), "images", "icon.png"))
            out = os.path.join(repo, "store", "android", lm.get("play", loc), "images", "featureGraphic.png")
            ok = render(cb, feature_page(style, dirn, fg.get("title", {}).get(loc, ""), icons[0] if icons else ""), 1024, 500, out, keep)
            made += ok; bad += (not ok)
            if ok: print(f"OK: {os.path.relpath(out, repo)}")
    print(f"INFO: {made} images rendered, {bad} failed — next: check_images.py {repo}/store")
    return 2 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
