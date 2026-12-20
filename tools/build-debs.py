#!/usr/bin/env python3
"""Download each package's released source and build all the .deb files.

    build-debs.py <versions.json> <out dir> [--no-plugin]
"""
import json
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONF = json.loads((ROOT / "apps.json").read_text())
versions = json.loads(Path(sys.argv[1]).read_text())
out = Path(sys.argv[2]).resolve()
work = Path(tempfile.mkdtemp(prefix="src-"))


def fetch(url, name):
    f = work / name
    urllib.request.urlretrieve(url, f)
    with tarfile.open(f) as t:
        top = t.getnames()[0].split("/")[0]
        t.extractall(work, filter="data")
    return work / top


def github_src(repo, tag):
    return fetch(f"https://github.com/anotherwildo/{repo}/archive/refs/tags/{tag}.tar.gz", f"{repo}-{tag}.tar.gz")


for a in CONF["apps"]:
    v = versions[a["name"]]
    src = github_src(a["repo"], a["tag_prefix"] + v)
    subprocess.run([sys.executable, str(ROOT / "debian/build-deb.py"), "app", a["name"], str(src), v, str(out)], check=True)

for lib in CONF["pylibs"]:
    sdist = f"{lib['pypi'].replace('-', '_')}-{lib['version']}.tar.gz"
    src = fetch(f"https://files.pythonhosted.org/packages/source/{lib['pypi'][0]}/{lib['pypi']}/{sdist}", sdist)
    subprocess.run([sys.executable, str(ROOT / "debian/build-deb.py"), "pylib", lib["name"], str(src), str(out)], check=True)

if "--no-plugin" not in sys.argv:
    p = CONF["plugin"]
    v = versions[p["name"]]
    src = github_src(p["repo"], p["tag_prefix"] + v)
    subprocess.run([str(ROOT / "debian/build-plugin-deb.sh"), str(src), v, str(out)], check=True)

for r in CONF.get("rust", []):
    v = versions[r["name"]]
    src = github_src(r["repo"], r["tag_prefix"] + v)
    subprocess.run([str(ROOT / "debian/build-rust-deb.sh"), r["name"], str(src), v, str(out)], check=True)

if "suite" in CONF:
    s = CONF["suite"]
    subprocess.run([sys.executable, str(ROOT / "debian/build-meta-deb.py"), str(versions[s["name"]]), str(out)], check=True)
