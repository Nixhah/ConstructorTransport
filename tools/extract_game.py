#!/usr/bin/env python3
"""Extract files from the installed BAR rapid package, read only.

Usage: extract_game.py OUT_DIR REGEX [PACKAGE.sdp]
"""
import gzip, os, re, struct, sys

bar = os.environ.get("BAR_DATA", os.path.expanduser("~/.var/app/info.beyondallreason.bar/data"))
out, pattern = os.path.realpath(sys.argv[1]), re.compile(sys.argv[2], re.I)
if len(sys.argv) > 3:
    package = sys.argv[3]
else:
    versions = gzip.open(f"{bar}/rapid/repos-cdn.beyondallreason.dev/byar/versions.gz", "rt").read()
    package = re.search(r"^byar:test,(\w+),", versions, re.M)[1] + ".sdp"
data = gzip.open(f"{bar}/packages/{package}").read()
i = n = 0
while i < len(data):
    size = data[i]
    name = data[i + 1:i + 1 + size].decode()
    i += 1 + size
    md5 = data[i:i + 16].hex()
    i += 24
    if not pattern.search(name):
        continue
    path = os.path.realpath(os.path.join(out, name))
    if not path.startswith(out + os.sep):
        sys.exit(f"unsafe path in package: {name}")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with gzip.open(f"{bar}/pool/{md5[:2]}/{md5[2:]}.gz") as src, open(path, "wb") as dst:
        dst.write(src.read())
    n += 1
print(n, "files from", package)
