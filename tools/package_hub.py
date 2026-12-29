#!/usr/bin/env python3
"""Copies the widget into a clone of beyond-all-reason/BAR-widgets and checks it by the rules of the hub's builder.

Usage: package_hub.py BAR_WIDGETS_CLONE
"""
import json, re, shutil, sys
from datetime import datetime
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent.parent
clone = Path(sys.argv[1]).resolve()
manifest = json.loads((root / "hub/manifest.json").read_text())
name = manifest["id"]
source = root / f"{name}.lua"
target = clone / "Widgets/community" / name
target.mkdir(parents=True, exist_ok=True)
shutil.copy(source, target)
for file in ("manifest.json", "README.md", "cover.png"):
    shutil.copy(root / "hub" / file, target)

rules = json.loads((clone / "builder/schemas/manifests.schema.json").read_text())["definitions"]
widget = rules["widgetManifest"]
errors = [f"missing {k}" for k in widget["required"] if k not in manifest]
errors += [f"unknown {k}" for k in manifest if k not in widget["properties"]]
if not re.search(rules["widgetId"]["pattern"], name):
    errors.append("bad id")
if not re.search(widget["properties"]["version"]["pattern"], manifest["version"]):
    errors.append("bad version")
if not 10 <= len(manifest["description"]) <= 1000:
    errors.append("bad description length")
datetime.fromisoformat(manifest["last_updated"].replace("Z", "+00:00"))
if f'version = "{manifest["version"]}"' not in source.read_text():
    errors.append("version differs from the widget's")
if Image.open(target / "cover.png").size != (400, 400):
    errors.append("cover is not 400x400")
if sum(f.stat().st_size for f in target.iterdir()) > 5 * 1024 * 1024:
    errors.append("over 5 MiB")
twins = [p for p in clone.glob("Widgets/**/manifest.json") if p.parent != target and f'"{name}"' in p.read_text()]
errors += [f"id also used in {p}" for p in twins]
print("\n".join(errors) or f"ok: {target}")
sys.exit(bool(errors))
