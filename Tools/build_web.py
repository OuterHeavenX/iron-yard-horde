"""Builds the browser version:  python3 Tools/build_web.py [out folder]

Needs Godot 4.7.2 with its web export templates on the PATH (or in $GODOT). Exports the project, then
gzips the engine and cuts the big files into pieces, so that no file is over 20 MB and a phone
downloads about 62 MB instead of 93. The result works on any plain web host (GitHub Pages, Cloudflare
Pages, itch.io). To try it here: python3 -m http.server -d build/web"""
import gzip, hashlib, json, os, re, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); GAME = os.path.join(ROOT, "Godot"); WEB = os.path.join(GAME, "web")
if len(sys.argv) > 1 and sys.argv[1].startswith("-"): sys.exit(__doc__)
OUT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, "build", "web"); PIECE = 18 * 1024 * 1024; godot = os.environ.get("GODOT", "godot")
with tempfile.TemporaryDirectory() as t:
    r = subprocess.run([godot, "--headless", "--path", GAME, "--export-release", "Web", os.path.join(t, "index.html")], capture_output=True, text=True)
    if not os.path.exists(os.path.join(t, "index.wasm")): sys.exit("Godot could not export:\n" + r.stdout[-3000:] + r.stderr[-3000:])
    os.makedirs(os.path.join(OUT, "data"), exist_ok=True); pieces = {}
    for f in os.listdir(os.path.join(OUT, "data")):                                 # pieces of the last build; anything else in the folder, such as .git, stays
        if re.fullmatch(r"(wasm|pck)-\d+-[0-9a-f]{12}\.bin", f): os.remove(os.path.join(OUT, "data", f))
    for name, kind, zipped in (("index.wasm", "application/wasm", True), ("index.pck", "application/octet-stream", False)):
        d = open(os.path.join(t, name), "rb").read(); d = gzip.compress(d, 9, mtime=0) if zipped else d; files = []
        for i in range(0, len(d), PIECE):
            p = d[i:i + PIECE]; url = f"data/{name.split('.')[1]}-{i // PIECE}-{hashlib.sha256(p).hexdigest()[:12]}.bin"; open(os.path.join(OUT, url), "wb").write(p); files.append({"url": url, "size": len(p)})
        pieces[name] = {"type": kind, "gzip": zipped, "files": files}
    page = open(os.path.join(t, "index.html"), encoding="utf-8").read(); assert "/*PIECES*/{}" in page, "export did not use web/shell.html"
    open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(page.replace("/*PIECES*/{}", json.dumps(pieces)))
    for f in ("index.js", "index.audio.worklet.js", "index.audio.position.worklet.js"): shutil.copy(os.path.join(t, f), OUT)
    js = open(os.path.join(OUT, "index.js"), encoding="utf-8").read()            # web/shell.html may lay the page on its side (window.sideways)
    for a, b in (("const x=(evt.clientX-rect.x)*rw;const y=(evt.clientY-rect.y)*rh;", "if(window.sideways){return[(evt.clientY-rect.y)*canvas.width/rect.height,(rect.x+rect.width-evt.clientX)*canvas.height/rect.width]}const x=(evt.clientX-rect.x)*rw;const y=(evt.clientY-rect.y)*rh;"),
                 ("width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)", "width=Math.floor((window.sideways?window.innerHeight:window.innerWidth)*scale);height=Math.floor((window.sideways?window.innerWidth:window.innerHeight)*scale)")):
        assert js.count(a) == 1, "this Godot version's index.js looks different; see web/shell.html, sideways"; js = js.replace(a, b)
    open(os.path.join(OUT, "index.js"), "w", encoding="utf-8").write(js)
for f in ("cover.jpg", "icon.png", "icon-180.png", "icon-512.png", "manifest.webmanifest"): shutil.copy(os.path.join(WEB, f), OUT)
for f in ("ChakraPetch-Bold.woff2", "BarlowCondensed-SemiBold.woff2", "LICENSE-OFL.txt"): shutil.copy(os.path.join(GAME, "assets", "fonts", f), OUT)
size = {f: os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(OUT) if ".git" not in dp for f in fs}; print(f"{OUT}: {len(size)} files, {sum(size.values()) / 1048576:.1f} MB, biggest {max(size.values()) / 1048576:.1f} MB")
