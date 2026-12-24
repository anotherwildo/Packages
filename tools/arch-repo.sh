#!/bin/bash
# Turn the packages aur-build.sh built into a signed pacman repository and
# publish it as the assets of this repository's "arch-repo" release, where
# pacman downloads from:
#   [wildo-apps]
#   Server = https://github.com/anotherwildo/packages/releases/download/arch-repo
# Signs with the same key as the apt repository (secret APT_SIGNING_KEY).
#   arch-repo.sh <aur-build out dir> <dir with other built packages> <versions.json>
set -euo pipefail
built=$1; extra=$2; versions=$(realpath "$3")
[ -n "${SIGNING_KEY:-}" ] || { echo "::error::Add the APT_SIGNING_KEY secret (see README.md)"; exit 1; }
repo=$(mktemp -d)
find "$built" "$extra" -name '*.pkg.tar.zst' -exec cp {} "$repo/" \;
cd "$repo"
export GNUPGHOME=$(mktemp -d)
printf '%s\n' "$SIGNING_KEY" | gpg --batch --import
key=$(gpg --list-secret-keys --with-colons | awk -F: '/^fpr/{print $10; exit}')
for p in *.pkg.tar.zst; do
    gpg --batch --yes --default-key "$key" --detach-sign "$p"
done
repo-add --sign --key "$key" wildo-apps.db.tar.gz *.pkg.tar.zst
# release assets can't be symlinks: give pacman the real files under its names
for f in db files; do
    rm -f "wildo-apps.$f" "wildo-apps.$f.sig"
    cp "wildo-apps.$f.tar.gz" "wildo-apps.$f"
    cp "wildo-apps.$f.tar.gz.sig" "wildo-apps.$f.sig"
done
cp "$versions" versions.json
gpg --batch --armor --export "$key" > wildo-apps.asc
echo "$key" > fingerprint.txt
ls -la

cd "$GITHUB_WORKSPACE"
gh release view arch-repo >/dev/null 2>&1 || gh release create arch-repo --latest=false \
    --title "Arch Linux repository" \
    --notes "The pacman repository for Wildo's apps. See https://anotherwildo.github.io/Packages/ for how to add it."
gh release upload arch-repo "$repo"/* --clobber
# drop what the new database no longer lists (older versions)
keep=$(cd "$repo" && ls)
gh release view arch-repo --json assets -q '.assets[].name' | while read -r a; do
    grep -qxF "$a" <<<"$keep" || gh release delete-asset arch-repo "$a" -y
done
echo "Published $(ls "$repo"/*.pkg.tar.zst | wc -l) packages."
