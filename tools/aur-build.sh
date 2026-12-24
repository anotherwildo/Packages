#!/bin/bash
# Render the PKGBUILDs for the newest versions, build and install every one of
# them in this Arch container (as the "builder" user), and write .SRCINFO.
#   aur-build.sh <versions.json> <out dir>
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
versions=$(realpath "$1"); out=$(mkdir -p "$2" && cd "$2" && pwd)
cd "$out"

sha() { curl -fsSL "$1" | sha256sum | cut -d' ' -f1; }
v() { python3 -c "import json,sys; print(json.load(open('$versions'))['$1'])"; }

args=()
for name in $(python3 -c "import json; c=json.load(open('$here/apps.json')); print(' '.join(a['name'] for a in c['apps']))"); do
    read -r repo prefix < <(python3 -c "import json; c=json.load(open('$here/apps.json')); a=next(a for a in c['apps'] if a['name']=='$name'); print(a['repo'], a['tag_prefix'])")
    ver=$(v "$name")
    args+=("$name=$ver:$(sha "https://github.com/anotherwildo/$repo/archive/refs/tags/$prefix$ver.tar.gz")")
done
pv=$(v beatpad-plugin)
args+=("beatpad-plugin=$pv:$(sha "https://github.com/anotherwildo/beatpad/archive/refs/tags/plugin-v$pv.tar.gz")")
for name in $(python3 -c "import json; c=json.load(open('$here/apps.json')); print(' '.join(r['name'] for r in c.get('rust', [])))"); do
    read -r repo prefix < <(python3 -c "import json; c=json.load(open('$here/apps.json')); r=next(r for r in c['rust'] if r['name']=='$name'); print(r['repo'], r['tag_prefix'])")
    ver=$(v "$name")
    args+=("$name=$ver:$(sha "https://github.com/anotherwildo/$repo/archive/refs/tags/$prefix$ver.tar.gz")")
done
args+=("ouroboros-suite=$(v ouroboros-suite)")
av=$(v python3-alsa-midi)
args+=("python-alsa-midi=$av:$(sha "https://files.pythonhosted.org/packages/source/a/alsa-midi/alsa_midi-$av.tar.gz")")
python3 "$here/aur/render.py" "$out" "${args[@]}"
chown -R builder: "$out"

as_builder() { sudo -u builder env HOME=/home/builder "$@"; }

# python-sounddevice moved from the Arch repos to the AUR: build it the way yay would.
if ! pacman -Si python-sounddevice >/dev/null 2>&1; then
    as_builder git clone -q https://aur.archlinux.org/python-sounddevice.git /home/builder/python-sounddevice
    (cd /home/builder/python-sounddevice && as_builder makepkg -si --noconfirm --needed)
fi

# Our own packages, dependencies first.
for pkg in python-alsa-midi ouroboros-controllers midi-bridge tae-control tahuti verity-ripper beatpad beatpad-plugin ouroboros ouroboros-studio tae-control-plugin ouroboros-synth orpheus harpocrates ouroboros-suite; do
    echo "::group::$pkg"
    (cd "$out/$pkg" && as_builder makepkg -si --noconfirm --needed && as_builder sh -c 'makepkg --printsrcinfo > .SRCINFO')
    echo "::endgroup::"
done

export QT_QPA_PLATFORM=offscreen
python3 - "$here/apps.json" <<'P'
import importlib, json, sys
c = json.load(open(sys.argv[1]))
for a in c["apps"]:
    for m in a["import"]:
        importlib.import_module(m)
    print(f"ok  {a['name']}")
import alsa_midi
P
test -f /usr/lib/clap/BeatPad.clap && echo "ok  beatpad-plugin"
test -f /usr/lib/clap/Ouroboros.clap && test -x /usr/bin/ouroboros && echo "ok  ouroboros"
test -f "/usr/lib/clap/Ouroboros Pedalboard.clap" && test -x /usr/bin/ouroboros-studio && test -x /usr/bin/ouroboros-pedalboard && echo "ok  ouroboros-studio"
test -f "/usr/lib/clap/Ouroboros Vocal Booth.clap" && test -x /usr/bin/ouroboros-vocal-booth && echo "ok  ouroboros-vocal-booth"
test -f "/usr/lib/clap/Ouroboros Sampler.clap" && test -x /usr/bin/ouroboros-sampler && echo "ok  ouroboros-sampler"
test -f "/usr/lib/clap/Ouroboros Synth.clap" && test -x /usr/bin/ouroboros-synth && echo "ok  ouroboros-synth"
pacman -Q ouroboros-suite && echo "ok  ouroboros-suite"
test -x /usr/bin/orpheus && echo "ok  orpheus"
test -x /usr/bin/harpocrates && test -f /usr/share/applications/harpocrates.desktop && ! ldd /usr/bin/harpocrates | grep -q "not found" && echo "ok  harpocrates"
for b in ouroboros-controllers akai-configurator midi-bridge tae-control tahuti verity beatpad; do test -x /usr/bin/$b; done
echo "All Arch packages built, installed and checked."
