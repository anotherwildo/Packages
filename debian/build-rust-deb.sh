#!/bin/sh
# Build the .deb of a Rust app that is also a CLAP/VST3 plugin (Ouroboros, Orpheus,
# Ouroboros Studio). What it installs comes from apps.json (aur/render.py's rust_layout).
#   build-rust-deb.sh <name> <source dir> <version> <out dir>
# Needs cargo, g++, clang, libclang-dev and: libopus-dev libasound2-dev libjack-jackd2-dev liblilv-dev libxcursor-dev libxkbcommon-x11-dev libx11-dev libx11-xcb-dev libxcb1-dev libgl-dev libwayland-dev pkg-config
set -eu
name=$1; src=$(cd "$2" && pwd); ver=$3; out=$(mkdir -p "$4" && cd "$4" && pwd)
here=$(cd "$(dirname "$0")/.." && pwd)
lay() { python3 - "$here" "$name" "$1" <<'P'
import json, sys
sys.path.insert(0, sys.argv[1] + "/aur")
from render import CONF, rust_layout
r = next(r for r in CONF["rust"] if r["name"] == sys.argv[2]); l = rust_layout(r)
what = sys.argv[3]
if what == "packages": print(" ".join("-p " + p for p in l["packages"]))
elif what == "bins": print("\n".join(f"{s} {d}" for s, d in l["bins"].items()))
elif what == "data": print(" ".join(l["data"]))
elif what == "plugins": print("\n".join(f"{p['lib']}\t{p['title']}" for p in l["plugins"]))
elif what == "features": print(f"--features {l['features']}" if l["features"] else "")
elif what == "icons": print("\n".join(f"{src}\t{size}" for src, size in l["icons"].items()))
elif what == "desktop_entry": print(l["desktop_entry"], end="")
else: print(l[what])
P
}
ws="$src/$(lay dir)"
(cd "$ws" && cargo build --release --locked $(lay packages) $(lay features))
root=$(mktemp -d)
lay bins | while read -r b dest; do install -Dm755 "$ws/target/release/$b" "$root/usr/bin/$dest"; done
lay plugins | while IFS="$(printf '\t')" read -r lib title; do
    [ -n "$lib" ] || continue
    install -Dm644 "$ws/target/release/lib$lib.so" "$root/usr/lib/clap/$title.clap"
    mkdir -p "$root/usr/lib/vst3/$title.vst3/Contents/x86_64-linux"
    ln -s "../../../../clap/$title.clap" "$root/usr/lib/vst3/$title.vst3/Contents/x86_64-linux/$title.so"
done
for d in $(lay data); do
    [ -n "$d" ] || continue
    install -Dm644 "$src/data/$d.desktop" "$root/usr/share/applications/$d.desktop"
    install -Dm644 "$src/data/$d.svg" "$root/usr/share/icons/hicolor/scalable/apps/$d.svg"
done
lay icons | while IFS="$(printf '\t')" read -r icon size; do
    [ -n "$icon" ] || continue
    install -Dm644 "$src/$icon" "$root/usr/share/icons/hicolor/$size/apps/$name.png"
done
if [ -n "$(lay desktop_entry)" ]; then
    mkdir -p "$root/usr/share/applications"
    lay desktop_entry > "$root/usr/share/applications/$name.desktop"
fi
mkdir -p "$root/usr/share/doc/$name" "$root/DEBIAN"
cp "$src/$(lay readme)" "$root/usr/share/doc/$name/README.md"
lic=$(python3 -c "import json; c=json.load(open('$here/apps.json')); r=next(r for r in c['rust'] if r['name']=='$name'); print(r.get('deb_license_text', 'License: GPL-3.0-or-later\n See /usr/share/common-licenses/GPL-3.'))")
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\n\nFiles: *\n%s\n' "$name" "$lic" > "$root/usr/share/doc/$name/copyright"
size=$(du -sk "$root/usr" | cut -f1)
python3 - "$here/apps.json" "$name" "$ver" "$size" > "$root/DEBIAN/control" <<'P'
import json, sys
c = json.load(open(sys.argv[1])); r = next(r for r in c["rust"] if r["name"] == sys.argv[2])
print(f"""Package: {r['name']}
Version: {sys.argv[3]}-1
Architecture: amd64
Maintainer: {c['maintainer']}
Section: {r.get('section', 'sound')}
Priority: optional
Depends: {r['deb_depends']}{chr(10) + 'Recommends: ' + r['deb_recommends'] if r.get('deb_recommends') else ''}
Homepage: https://github.com/anotherwildo/{r['repo']}
Installed-Size: {sys.argv[4]}
Description: {r['summary']}
 {r['description']}""")
P
chmod -R u+rwX,go+rX,go-w "$root"
dpkg-deb --root-owner-group -Zxz --build "$root" "$out/${name}_${ver}-1_amd64.deb"
