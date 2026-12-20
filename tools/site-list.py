#!/usr/bin/env python3
"""Fill the package table and key fingerprint into the published index.html.
    site-list.py <versions.json> <index.html>"""
import json, os, subprocess, sys
from pathlib import Path
c = json.loads((Path(__file__).resolve().parent.parent / "apps.json").read_text())
v = json.loads(Path(sys.argv[1]).read_text())
rows = [(a["name"], a["summary"]) for a in c["apps"]] + [
    (c["plugin"]["name"], c["plugin"]["summary"])] + [
    (r["name"], r["summary"]) for r in c.get("rust", [])] + [
    (c["suite"]["name"], c["suite"]["summary"])] * ("suite" in c) + [
    (l["name"], l["summary"]) for l in c["pylibs"]]
table = "<table><tr><th>Package</th><th>Version</th><th>What it is</th></tr>\n" + "".join(
    f"<tr><td><code>{n}</code></td><td>{v.get(n, '')}</td><td>{s}</td></tr>\n" for n, s in rows) + "</table>"
fpr = os.environ.get("APT_KEY_ID", "")
p = Path(sys.argv[2])
p.write_text(p.read_text().replace("<!--PACKAGES-->", table).replace("<!--FINGERPRINT-->", fpr))
