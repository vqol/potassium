#!/usr/bin/env python3
"""checks every entry in store/ and puts them together in store/index.json, which is what the app reads.

  scripts/store.py          check, then write index.json
  scripts/store.py --check  only check
"""
import hashlib, json, pathlib, re, sys
import xml.etree.ElementTree as xml

root = pathlib.Path(__file__).resolve().parent.parent
store = root / "store"
icons = set(re.findall(r'^    case (\w+) = "', (root / "Sources/Potassium/Theme.swift").read_text(), re.M))
wrong = []


def light(c):
    v = [int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def entry(path, name, needs, may=()):
    def bad(why): wrong.append(f"{path.relative_to(root)}: {why}")
    try:
        d = json.loads(path.read_text())
    except (OSError, ValueError) as e:
        bad(f"can't be read. {e}")
        return {}, bad
    for k in needs:
        if k not in d: bad(f'"{k}" is missing')
    for k in d:
        if k not in needs and k not in may: bad(f'"{k}" isn\'t something it can have')
    if d.get("id") != name: bad(f'"id" should be "{name}", like the {"folder" if path.name == "extension.json" else "file"}')
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{1,39}", name): bad("its name should be small letters, numbers and dashes")
    if "github" in d and not re.fullmatch(r"[A-Za-z0-9](-?[A-Za-z0-9]){0,38}", str(d["github"])): bad('"github" should be your github name, without the @')
    for k, most in (("name", 32), ("about", 90), ("by", 40), ("search", 50)):
        if k in d and not (isinstance(d[k], str) and 0 < len(d[k]) <= most): bad(f'"{k}" should be 1 to {most} letters')
    return d, bad


def svg(path, bad):
    """shapes only: nothing that loads, links or runs"""
    raw = path.read_bytes() if path.is_file() else b""
    if not raw or len(raw) > 50_000: return bad("icon.svg should be there, and under 50 KB")
    low = raw.decode("utf-8", "replace").lower()
    if any(w in low for w in ("<!", "<?", "href", "url(", "javascript:", "&")): return bad("icon.svg should only have shapes. no comments, headers or links")
    try: tags = {e.tag.split("}")[-1] for e in xml.fromstring(raw).iter()}
    except xml.ParseError as e: return bad(f"icon.svg can't be read. {e}")
    odd = tags - {"svg", "g", "path", "circle", "ellipse", "rect", "line", "polyline", "polygon", "title"}
    if odd: bad(f"icon.svg has <{sorted(odd)[0]}> in it. shapes only")


extensions, themes = [], []
for folder in sorted(p for p in (store / "extensions").iterdir() if p.is_dir()):
    d, bad = entry(folder / "extension.json", folder.name, ("id", "name", "about", "icon", "by", "sites"), ("github", "search", "settings", "every"))
    icon, script = str(d.get("icon", "")), folder / "main.js"
    if icon == "icon.svg": svg(folder / icon, bad)
    elif icon not in icons: bad(f'"{icon}" isn\'t an icon. use icon.svg, or one of: {", ".join(sorted(icons))}')
    for s in d.get("sites", []):
        if not re.fullmatch(r"([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,24}", str(s)): bad(f"{s} isn't a site name like api.example.com")
    for extra in sorted(p.name for p in folder.iterdir() if p.name not in ("extension.json", "main.js", "icon.svg", ".DS_Store")): bad(f"{extra} doesn't belong here")
    if not script.is_file(): bad("there's no main.js next to it"); continue
    code = script.read_bytes()
    if len(code) > 200_000: bad("main.js is over 200 KB")
    if b"potassium.panel" not in code and b"potassium.search" not in code: bad("main.js never calls potassium.panel or potassium.search")
    if (b"potassium.search" in code) != ("search" in d): bad('potassium.search in main.js and "search" in extension.json go together')
    if max(map(len, code.decode("utf-8", "replace").splitlines() or [""])) > 1000: bad("main.js looks squashed. people should be able to read it")
    extensions.append({"about": d, "sha256": hashlib.sha256(code).hexdigest()})
for f in sorted((store / "themes").glob("*.json")):
    colours = ("window", "setup", "tile", "accent")
    d, bad = entry(f, f.stem, ("id", "name", "by", *colours), ("github",))
    if not all(re.fullmatch(r"#[0-9a-fA-F]{6}", str(d.get(c))) for c in colours): bad("colours look like #0f0f11"); continue
    if max(light(d["window"]), light(d["setup"])) > 0.05 or light(d["tile"]) > 0.12: bad("it's too light for white text")
    if light(d["accent"]) < 0.25: bad("the accent is too dark for black text")
    themes.append(d)

if wrong:
    print("\n".join("✗ " + w for w in wrong))
    sys.exit(1)
if "--check" not in sys.argv:
    (store / "index.json").write_text(json.dumps({"themes": themes, "extensions": extensions}, indent=1, ensure_ascii=False) + "\n")
print(f"✓ {len(extensions)} extensions, {len(themes)} themes")
