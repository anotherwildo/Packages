#!/bin/sh
# Build the .deb of a Rust app that is also a CLAP/VST3 plugin (Ouroboros, Orpheus).
#   build-rust-deb.sh <name> <source dir> <version> <out dir>
# Needs cargo, g++, clang, libclang-dev and: libopus-dev libasound2-dev libjack-jackd2-dev libx11-dev libx11-xcb-dev libxcb1-dev libgl-dev libwayland-dev pkg-config
set -eu
name=$1; src=$(cd "$2" && pwd); ver=$3; out=$(mkdir -p "$4" && cd "$4" && pwd)
here=$(cd "$(dirname "$0")/.." && pwd)
title=$(printf '%s' "$name" | sed 's/^./\U&/')
extra=$(python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); print(" ".join(next(r for r in c["rust"] if r["name"]==sys.argv[2]).get("extra_bins",[])))' "$here/apps.json" "$name")
pkgs="-p $name"; for b in $extra; do pkgs="$pkgs -p $b"; done
(cd "$src" && cargo build --release --locked $pkgs)
root=$(mktemp -d)
install -Dm755 "$src/target/release/$name" "$root/usr/bin/$name"
for b in $extra; do install -Dm755 "$src/target/release/$b" "$root/usr/bin/$b"; done
install -Dm644 "$src/target/release/lib$name.so" "$root/usr/lib/clap/$title.clap"
mkdir -p "$root/usr/lib/vst3/$title.vst3/Contents/x86_64-linux"
ln -s "../../../../clap/$title.clap" "$root/usr/lib/vst3/$title.vst3/Contents/x86_64-linux/$title.so"
install -Dm644 "$src/data/$name.desktop" "$root/usr/share/applications/$name.desktop"
install -Dm644 "$src/data/$name.svg" "$root/usr/share/icons/hicolor/scalable/apps/$name.svg"
mkdir -p "$root/usr/share/doc/$name" "$root/DEBIAN"
cp "$src/README.md" "$root/usr/share/doc/$name/"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\n\nFiles: *\nLicense: GPL-3.0-or-later\n See /usr/share/common-licenses/GPL-3.\n' "$name" > "$root/usr/share/doc/$name/copyright"
size=$(du -sk "$root/usr" | cut -f1)
python3 - "$here/apps.json" "$name" "$ver" "$size" > "$root/DEBIAN/control" <<'P'
import json, sys
c = json.load(open(sys.argv[1])); r = next(r for r in c["rust"] if r["name"] == sys.argv[2])
print(f"""Package: {r['name']}
Version: {sys.argv[3]}-1
Architecture: amd64
Maintainer: {c['maintainer']}
Section: sound
Priority: optional
Depends: {r['deb_depends']}{chr(10) + 'Recommends: ' + r['deb_recommends'] if r.get('deb_recommends') else ''}
Homepage: https://github.com/anotherwildo/{r['repo']}
Installed-Size: {sys.argv[4]}
Description: {r['summary']}
 {r['description']}""")
P
chmod -R u+rwX,go+rX,go-w "$root"
dpkg-deb --root-owner-group -Zxz --build "$root" "$out/${name}_${ver}-1_amd64.deb"
