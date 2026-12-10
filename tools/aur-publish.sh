#!/bin/bash
# Push each package's PKGBUILD and .SRCINFO to the AUR when they changed.
# A package that already exists on the AUR under someone else's account is
# left alone (ours depends on theirs instead).
#   aur-publish.sh <dir with one folder per package>
# Needs AUR_SSH_KEY (private key) and AUR_USERNAME in the environment.
set -euo pipefail
src=$(cd "$1" && pwd)
mkdir -p ~/.ssh && chmod 700 ~/.ssh
printf '%s\n' "$AUR_SSH_KEY" > ~/.ssh/aur && chmod 600 ~/.ssh/aur
ssh-keyscan -t ed25519 aur.archlinux.org >> ~/.ssh/known_hosts 2>/dev/null
cat > ~/.ssh/config <<C
Host aur.archlinux.org
  User aur
  IdentityFile ~/.ssh/aur
  IdentitiesOnly yes
C
git config --global user.name "$AUR_USERNAME"
git config --global user.email "${AUR_EMAIL:-$AUR_USERNAME@users.noreply.aur.archlinux.org}"
git config --global init.defaultBranch master

for dir in "$src"/*/; do
    pkg=$(basename "$dir")
    owner=$(curl -fsSL "https://aur.archlinux.org/rpc/v5/info?arg[]=$pkg" | python3 -c '
import json, sys
r = json.load(sys.stdin)["results"]
print(r[0]["Maintainer"] or "(orphan)" if r else "")')
    if [ -n "$owner" ] && [ "$owner" != "$AUR_USERNAME" ]; then
        echo "::warning::$pkg on the AUR belongs to $owner, so it was not published."
        continue
    fi
    work=$(mktemp -d)
    git clone -q "ssh://aur@aur.archlinux.org/$pkg.git" "$work"
    cp "$dir/PKGBUILD" "$dir/.SRCINFO" "$work/"
    cd "$work"
    git add PKGBUILD .SRCINFO
    if git diff --cached --quiet; then
        echo "$pkg: up to date"
    else
        ver=$(sed -n 's/^\tpkgver = //p' .SRCINFO)-$(sed -n 's/^\tpkgrel = //p' .SRCINFO)
        git commit -qm "Update to $ver"
        git push -q origin HEAD:master
        echo "$pkg: published $ver"
    fi
    cd - >/dev/null
done
