#!/usr/bin/env python3
"""Build the ouroboros-suite .deb: no files of its own, it only depends on the apps.

    build-meta-deb.py <version> <out dir>
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
c = json.loads((ROOT / "apps.json").read_text())
s = c["suite"]
ver, out = sys.argv[1], Path(sys.argv[2]).resolve()
out.mkdir(parents=True, exist_ok=True)
root = Path(tempfile.mkdtemp(prefix="meta-"))
root.chmod(0o755)
doc = root / "usr/share/doc" / s["name"]
doc.mkdir(parents=True)
(doc / "copyright").write_text(
    "Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\n"
    f"Upstream-Name: {s['name']}\n\nFiles: *\nLicense: GPL-3.0-or-later\n See /usr/share/common-licenses/GPL-3.\n")
(root / "DEBIAN").mkdir()
# apt installs Recommends by default, so the whole suite comes in; each app can
# still be removed on its own.
(root / "DEBIAN/control").write_text(f"""Package: {s['name']}
Version: {ver}-1
Architecture: all
Maintainer: {c['maintainer']}
Section: sound
Priority: optional
Depends: {', '.join(s['depends'])}
Recommends: {', '.join(s['recommends'])}
Homepage: https://williammaitland.net/apps
Description: {s['summary']}
 {s['description']}
""")
subprocess.run(["dpkg-deb", "--root-owner-group", "--build", str(root),
                str(out / f"{s['name']}_{ver}-1_all.deb")], check=True)
