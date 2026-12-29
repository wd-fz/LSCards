"""Bind the offline shell to this exact Flutter Web release after base href changes."""
import json
from hashlib import sha256
from pathlib import Path

root = Path(__file__).resolve().parents[1]
web = root / "build/web"
entries = {}
for path in sorted(web.rglob("*")):
    if not path.is_file():
        continue
    name = path.relative_to(web).as_posix()
    if name.startswith(("mods/", "assets/mods/")) or (
            name.lower().endswith(".kpack") and name != "assets/assets/harbor.kpack"):
        raise SystemExit("Unexpected optional package in Web output: " + name)
    if name in {"index.html", "version.json", "flutter_bootstrap.js", "pack_storage.js",
                "aim.js", "main.dart.js", "main.dart.mjs", "main.dart.wasm",
                "manifest.json", "favicon.png"} or (
            name.startswith(("assets/", "canvaskit/", "icons/"))
            and not name.endswith((".map", ".symbols"))):
        entries[name] = sha256(path.read_bytes()).hexdigest()
for required in ("assets/assets/harbor.kpack", "main.dart.mjs", "main.dart.wasm",
                 "main.dart.js", "index.html", "pack_storage.js", "flutter_bootstrap.js"):
    if required not in entries:
        raise SystemExit("Missing Web release asset: " + required)
if [p for p in entries if p.endswith(".kpack")] != ["assets/assets/harbor.kpack"]:
    raise SystemExit("Do not preload optional packs")
manifest = json.dumps(entries, separators=(",", ":"), sort_keys=True)
revision = sha256(manifest.encode()).hexdigest()
(web / "lscards-offline.js").write_text(
    f"'use strict';\nconst release = '{revision}';\nconst files = {manifest};\n"
    + (root / "tool/installed_mod_sw.js").read_text()
)
print(f"Offline manifest {revision[:12]}, {len(entries)} eligible assets")
