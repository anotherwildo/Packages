#!/bin/sh
# Install every built .deb on this system (a Debian or Ubuntu container) through
# apt, so their dependencies resolve the way they will for users, then check
# that each app imports and that the plugin is in place.
#   test-debs.sh <debs dir>
set -eu
debs=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")/.." && pwd)
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq apt-utils python3 >/dev/null
(cd "$debs" && apt-ftparchive packages . > Packages)
echo "deb [trusted=yes] file:$debs ./" > /etc/apt/sources.list.d/local-test.list
apt-get update -qq
pkgs=$(cd "$debs" && ls *.deb | sed 's/_.*//' | sort -u | tr '\n' ' ')
echo "Installing: $pkgs"
apt-get install -y --no-install-recommends $pkgs
export QT_QPA_PLATFORM=offscreen
python3 - "$here/apps.json" <<'P'
import importlib, json, shutil, sys
c = json.load(open(sys.argv[1]))
for a in c["apps"]:
    for m in a["import"]:
        importlib.import_module(m)
    print(f"ok  {a['name']}: imports {', '.join(a['import'])}")
for l in c["pylibs"]:
    importlib.import_module(l["import"])
    print(f"ok  {l['name']}")
P
for b in ouroboros-controllers akai-configurator midi-bridge tae-control tae-decode-capture tahuti verity beatpad; do
    test -x "/usr/bin/$b" || { echo "missing /usr/bin/$b"; exit 1; }
done
if ls "$debs"/beatpad-plugin_*.deb >/dev/null 2>&1; then
    test -f /usr/lib/clap/BeatPad.clap
    test -e /usr/lib/vst3/BeatPad.vst3/Contents/x86_64-linux/BeatPad.so
    ldd /usr/lib/clap/BeatPad.clap | grep -q "not found" && { ldd /usr/lib/clap/BeatPad.clap; exit 1; } || true
    echo "ok  beatpad-plugin"
fi
if ls "$debs"/ouroboros_*.deb >/dev/null 2>&1; then
    test -x /usr/bin/ouroboros
    test -f /usr/lib/clap/Ouroboros.clap
    test -e /usr/lib/vst3/Ouroboros.vst3/Contents/x86_64-linux/Ouroboros.so
    for f in /usr/bin/ouroboros /usr/lib/clap/Ouroboros.clap; do
        ldd "$f" | grep -q "not found" && { ldd "$f"; exit 1; } || true
    done
    echo "ok  ouroboros"
fi
if ls "$debs"/ouroboros-studio_*.deb >/dev/null 2>&1; then
    test -x /usr/bin/ouroboros-studio
    test -x /usr/bin/ouroboros-pedalboard
    test -f "/usr/lib/clap/Ouroboros Pedalboard.clap"
    test -e "/usr/lib/vst3/Ouroboros Pedalboard.vst3/Contents/x86_64-linux/Ouroboros Pedalboard.so"
    for f in /usr/bin/ouroboros-studio /usr/bin/ouroboros-pedalboard "/usr/lib/clap/Ouroboros Pedalboard.clap"; do
        ldd "$f" | grep -q "not found" && { ldd "$f"; exit 1; } || true
    done
    ouroboros-studio render 2>&1 | grep -q "render BOARD"
    if [ -e "/usr/lib/clap/Ouroboros Vocal Booth.clap" ]; then
        test -x /usr/bin/ouroboros-vocal-booth
        test -e "/usr/lib/vst3/Ouroboros Vocal Booth.vst3/Contents/x86_64-linux/Ouroboros Vocal Booth.so"
        for f in /usr/bin/ouroboros-vocal-booth "/usr/lib/clap/Ouroboros Vocal Booth.clap"; do
            ldd "$f" | grep -q "not found" && { ldd "$f"; exit 1; } || true
        done
        echo "ok  ouroboros-vocal-booth"
    fi
    if [ -e /usr/bin/harpocrates ]; then
        ldd /usr/bin/harpocrates | grep -q "not found" && { ldd /usr/bin/harpocrates; exit 1; } || true
        test -f /usr/share/applications/harpocrates.desktop
        echo "ok  harpocrates"
    fi
    if [ -e "/usr/lib/clap/Ouroboros Sampler.clap" ]; then
        test -x /usr/bin/ouroboros-sampler
        test -e "/usr/lib/vst3/Ouroboros Sampler.vst3/Contents/x86_64-linux/Ouroboros Sampler.so"
        for f in /usr/bin/ouroboros-sampler "/usr/lib/clap/Ouroboros Sampler.clap"; do
            ldd "$f" | grep -q "not found" && { ldd "$f"; exit 1; } || true
        done
        echo "ok  ouroboros-sampler"
    fi
    echo "ok  ouroboros-studio"
fi
if ls "$debs"/ouroboros-synth_*.deb >/dev/null 2>&1; then
    test -x /usr/bin/ouroboros-synth
    test -e "/usr/lib/vst3/Ouroboros Synth.vst3/Contents/x86_64-linux/Ouroboros Synth.so"
    for f in /usr/bin/ouroboros-synth "/usr/lib/clap/Ouroboros Synth.clap"; do
        ldd "$f" | grep -q "not found" && { ldd "$f"; exit 1; } || true
    done
    echo "ok  ouroboros-synth"
fi
if ls "$debs"/ouroboros-suite_*.deb >/dev/null 2>&1; then
    # every app the suite asks for must be installable
    suite=$(ls "$debs"/ouroboros-suite_*.deb)
    for p in $( (dpkg-deb -f "$suite" Depends; dpkg-deb -f "$suite" Recommends) | tr ',' ' '); do
        dpkg -s "$p" >/dev/null 2>&1 || { echo "suite member $p is not installed"; exit 1; }
    done
    echo "ok  ouroboros-suite"
fi
echo "All packages installed and checked on $(. /etc/os-release; echo "$PRETTY_NAME")"
