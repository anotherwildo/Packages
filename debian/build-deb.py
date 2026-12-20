#!/usr/bin/env python3
"""Build a Debian package for one of the Python apps (or python3-alsa-midi).

    build-deb.py app <name> <source dir> <version> <out dir>
    build-deb.py pylib <name> <sdist dir> <out dir>

Apps and libraries are built into a wheel, unpacked into /usr/lib/python3/dist-packages,
and given /usr/bin launchers for its entry points, its desktop file and icon.
The packages are "Architecture: all" and work on Debian 13 and Ubuntu 26.04,
except apps with a compiled Rust core (built by maturin into one abi3 wheel,
from the version given as "native_since" in apps.json): those are built for
this machine's architecture.
"""
import configparser
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONF = json.loads((ROOT / "apps.json").read_text())


def build_wheel(src: Path, env=None, native=False) -> Path:
    out = Path(tempfile.mkdtemp(prefix="wheel-"))
    subprocess.run([sys.executable, "-m", "pip", "wheel", "--no-deps", "-w", str(out), str(src)],
                   check=True, env={**os.environ, **(env or {})})
    wheels = list(out.glob("*.whl"))
    if len(wheels) != 1:
        sys.exit(f"expected one wheel, got {wheels}")
    name = wheels[0].name
    if native:
        # one compiled module for every Python 3 (abi3), so it suits any distribution's Python
        if "-abi3-" not in name:
            sys.exit(f"expected an abi3 wheel, got {name}")
    elif not name.endswith("-none-any.whl"):
        sys.exit(f"expected one pure-Python wheel, got {wheels}")
    return wheels[0]


def version_tuple(v: str) -> tuple:
    return tuple(int(x) for x in re.findall(r"\d+", v)[:3])


def is_native(app: dict, version: str) -> bool:
    """Whether this version of the app has a compiled core."""
    since = app.get("native_since")
    return bool(since) and version_tuple(version) >= version_tuple(since)


def deb_arch() -> str:
    return subprocess.run(["dpkg", "--print-architecture"], check=True, capture_output=True, text=True).stdout.strip()


def unpack_wheel(whl: Path, root: Path) -> dict:
    """Unpack into dist-packages and return the entry points."""
    site = root / "usr/lib/python3/dist-packages"
    site.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(whl) as z:
        z.extractall(site)
    eps = {}
    for d in site.glob("*.dist-info"):
        (d / "RECORD").unlink(missing_ok=True)       # paths differ from a pip install
        (d / "INSTALLER").write_text("dpkg\n")
        f = d / "entry_points.txt"
        if f.exists():
            cp = configparser.ConfigParser()
            cp.optionxform = str
            cp.read(f)
            for sec in ("console_scripts", "gui_scripts"):
                if cp.has_section(sec):
                    eps.update(dict(cp.items(sec)))
    for d in list(site.rglob("__pycache__")):
        shutil.rmtree(d)
    return eps


def launchers(root: Path, eps: dict) -> None:
    bindir = root / "usr/bin"
    bindir.mkdir(parents=True, exist_ok=True)
    for name, target in eps.items():
        mod, _, func = target.partition(":")
        f = bindir / name
        f.write_text(f"#!/usr/bin/python3\nimport sys\nfrom {mod} import {func.split('.')[0]}\n"
                     f"sys.exit({func}())\n")
        f.chmod(0o755)


def scripts(root: Path, pkg: str, topdirs: list[str]) -> None:
    """Byte-compile on install and clean up on removal, like dh_python3."""
    deb = root / "DEBIAN"
    paths = " ".join(f"/usr/lib/python3/dist-packages/{d}" for d in topdirs)
    (deb / "postinst").write_text(
        "#!/bin/sh\nset -e\nif command -v python3 >/dev/null; then\n"
        f"  python3 -m compileall -q {paths} >/dev/null 2>&1 || true\nfi\n"
        "if [ \"$1\" = configure ] && command -v update-desktop-database >/dev/null; then\n"
        "  update-desktop-database -q /usr/share/applications || true\nfi\n"
        "if command -v gtk-update-icon-cache >/dev/null; then\n"
        "  gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true\nfi\n")
    (deb / "prerm").write_text(
        "#!/bin/sh\nset -e\n"
        f"for d in {paths}; do\n  [ -d \"$d\" ] && find \"$d\" -name __pycache__ -type d -prune -exec rm -rf {{}} + || true\ndone\n")
    for f in ("postinst", "prerm"):
        (deb / f).chmod(0o755)


def control(root: Path, fields: dict) -> None:
    deb = root / "DEBIAN"
    deb.mkdir(exist_ok=True)
    size = sum(p.stat().st_size for p in root.rglob("*") if p.is_file() and deb not in p.parents) // 1024
    lines = [f"{k}: {v}" for k, v in fields.items() if v]
    lines.insert(-1, f"Installed-Size: {max(1, size)}")
    (deb / "control").write_text("\n".join(lines) + "\n")


def docs(root: Path, pkg: str, src: Path, license_name: str) -> None:
    d = root / f"usr/share/doc/{pkg}"
    d.mkdir(parents=True, exist_ok=True)
    lic = next((src / n for n in ("LICENSE", "LICENSE.txt", "COPYING") if (src / n).exists()), None)
    text = (f"Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\n"
            f"Upstream-Name: {pkg}\n\nFiles: *\nLicense: {license_name}\n")
    if lic:
        text += "\n" + "".join(" " + (l if l.strip() else ".") + "\n" for l in lic.read_text().splitlines())
    (d / "copyright").write_text(text)
    for n in ("README.md", "README.rst"):
        if (src / n).exists():
            shutil.copy(src / n, d / n)


def fix_perms(root: Path) -> None:
    root.chmod(0o755)
    for p in root.rglob("*"):
        if p.is_dir():
            p.chmod(0o755)
        elif not (os.access(p, os.X_OK) and (p.parent.name in ("bin", "DEBIAN"))):
            p.chmod(0o644)


def dpkg_deb(root: Path, out: Path, pkg: str, version: str, arch: str) -> Path:
    out.mkdir(parents=True, exist_ok=True)
    deb = out / f"{pkg}_{version}_{arch}.deb"
    subprocess.run(["dpkg-deb", "--root-owner-group", "-Zxz", "--build", str(root), str(deb)], check=True)
    return deb


def build_app(name: str, src: Path, version: str, out: Path) -> Path:
    app = next(a for a in CONF["apps"] if a["name"] == name)
    root = Path(tempfile.mkdtemp(prefix=f"{name}-root-"))
    native = is_native(app, version)
    eps = unpack_wheel(build_wheel(src, native=native), root)
    launchers(root, eps)
    if app["desktop"]:
        d = root / "usr/share/applications"
        d.mkdir(parents=True, exist_ok=True)
        shutil.copy(src / app["desktop"], d / Path(app["desktop"]).name)
    if app["icon"]:
        d = root / "usr/share/icons/hicolor/scalable/apps"
        d.mkdir(parents=True, exist_ok=True)
        shutil.copy(src / app["icon"], d / f"{Path(app['desktop']).stem}.svg")
    docs(root, name, src, app["license"])
    top = sorted(p.name for p in (root / "usr/lib/python3/dist-packages").iterdir())
    (root / "DEBIAN").mkdir()
    scripts(root, name, top)
    fix_perms(root)
    deb_version = f"{version}-1"
    arch = deb_arch() if native else "all"
    control(root, {
        "Package": name, "Version": deb_version, "Architecture": arch,
        "Maintainer": CONF["maintainer"], "Section": app["section"], "Priority": "optional",
        "Depends": ", ".join(["python3 (>= 3.10)"] + (["libc6"] if native else []) + app["deb_depends"]),
        "Recommends": ", ".join(app["deb_recommends"]),
        # a renamed app takes over its old package on upgrade
        **({"Replaces": ", ".join(f"{o} (<< {version})" for o in app["replaces"]),
            "Breaks": ", ".join(f"{o} (<< {version})" for o in app["replaces"]),
            "Provides": ", ".join(f"{o} (= {deb_version})" for o in app["replaces"])}
           if app.get("replaces") else {}),
        "Homepage": f"https://github.com/anotherwildo/{app['repo']}",
        "Description": f"{app['summary']}\n " + app["description"],
    })
    return dpkg_deb(root, out, name, deb_version, arch)


def build_pylib(name: str, src: Path, out: Path) -> Path:
    """A Python library from PyPI that a distribution lacks. Its version ends in
    "-0wildo1" so the distribution's own package wins whenever it has one."""
    c = next(l for l in CONF["pylibs"] if l["name"] == name)
    root = Path(tempfile.mkdtemp(prefix=f"{name}-root-"))
    unpack_wheel(build_wheel(src, {**c["env"], "SETUPTOOLS_SCM_PRETEND_VERSION": c["version"]}), root)
    docs(root, name, src, c["license"])
    top = sorted(p.name for p in (root / "usr/lib/python3/dist-packages").iterdir())
    (root / "DEBIAN").mkdir()
    scripts(root, name, top)
    fix_perms(root)
    v = f"{c['version']}-0wildo1"
    control(root, {
        "Package": name, "Version": v, "Architecture": "all",
        "Maintainer": CONF["maintainer"], "Section": "python", "Priority": "optional",
        "Depends": ", ".join(["python3 (>= 3.10)"] + c["deb_depends"]),
        "Homepage": c["homepage"],
        "Description": f"{c['summary']}\n " + c["description"],
    })
    return dpkg_deb(root, out, name, v, "all")


if __name__ == "__main__":
    if sys.argv[1] == "app":
        print(build_app(sys.argv[2], Path(sys.argv[3]), sys.argv[4], Path(sys.argv[5])))
    elif sys.argv[1] == "pylib":
        print(build_pylib(sys.argv[2], Path(sys.argv[3]), Path(sys.argv[4])))
    else:
        sys.exit(__doc__)
