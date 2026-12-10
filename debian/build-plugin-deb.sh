#!/bin/sh
# Build the beatpad-plugin .deb (CLAP + VST3) from a BeatPad source tree.
#   build-plugin-deb.sh <beatpad source dir> <version> <out dir>
# Needs cargo and: libx11-dev libx11-xcb-dev libxcb1-dev libgl-dev libwayland-dev pkg-config
set -eu
src=$(cd "$1" && pwd); ver=$2; out=$(mkdir -p "$3" && cd "$3" && pwd)
here=$(cd "$(dirname "$0")/.." && pwd)
(cd "$src/plugin" && cargo build --release --locked --lib)
root=$(mktemp -d)
install -Dm644 "$src/plugin/target/release/libbeatpad_plugin.so" "$root/usr/lib/clap/BeatPad.clap"
mkdir -p "$root/usr/lib/vst3/BeatPad.vst3/Contents/x86_64-linux"
ln -s ../../../../clap/BeatPad.clap "$root/usr/lib/vst3/BeatPad.vst3/Contents/x86_64-linux/BeatPad.so"
mkdir -p "$root/usr/share/doc/beatpad-plugin" "$root/DEBIAN"
cp "$src/plugin/README.md" "$root/usr/share/doc/beatpad-plugin/"
{ printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: beatpad-plugin\n\nFiles: *\nLicense: GPL-3.0-or-later\n See /usr/share/common-licenses/GPL-3.\n'; } > "$root/usr/share/doc/beatpad-plugin/copyright"
size=$(du -sk "$root/usr" | cut -f1)
python3 - "$here/apps.json" "$ver" "$size" > "$root/DEBIAN/control" <<'P'
import json, sys
c = json.load(open(sys.argv[1])); p = c["plugin"]
print(f"""Package: beatpad-plugin
Version: {sys.argv[2]}-1
Architecture: amd64
Maintainer: {c['maintainer']}
Section: sound
Priority: optional
Depends: libc6 (>= 2.34), libgcc-s1, libgl1, libx11-6, libx11-xcb1, libxcb1, libwayland-client0
Homepage: https://github.com/anotherwildo/beatpad
Installed-Size: {sys.argv[3]}
Description: {p['summary']}
 {p['description']}""")
P
chmod -R u+rwX,go+rX,go-w "$root"
dpkg-deb --root-owner-group -Zxz --build "$root" "$out/beatpad-plugin_${ver}-1_amd64.deb"
