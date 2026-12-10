#!/bin/sh
# Turn a folder of .deb files into a signed apt repository.
#   make-repo.sh <debs dir> <public dir>
# Signs with the secret key already imported into gpg (APT_KEY_ID = its fingerprint).
# Needs apt-utils (apt-ftparchive) and gnupg.
set -eu
debs=$(cd "$1" && pwd); pub=$2
mkdir -p "$pub/pool/main"
cp "$debs"/*.deb "$pub/pool/main/"
cd "$pub"
for arch in amd64 arm64; do
    d=dists/stable/main/binary-$arch
    mkdir -p "$d"
    apt-ftparchive --arch "$arch" packages pool/main > "$d/Packages"
    gzip -9kf "$d/Packages"
    printf 'Archive: stable\nComponent: main\nArchitecture: %s\n' "$arch" > "$d/Release"
done
apt-ftparchive \
    -o APT::FTPArchive::Release::Origin="Wildo's apps" \
    -o APT::FTPArchive::Release::Label="Wildo's apps" \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures="amd64 arm64" \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Description="Linux apps by Wildo: https://williammaitland.net/apps" \
    release dists/stable > dists/stable/Release
gpg --batch --yes --default-key "$APT_KEY_ID" --clearsign -o dists/stable/InRelease dists/stable/Release
gpg --batch --yes --default-key "$APT_KEY_ID" -abs -o dists/stable/Release.gpg dists/stable/Release
gpg --batch --yes --export "$APT_KEY_ID" > wildo-apps.gpg
gpg --batch --yes --armor --export "$APT_KEY_ID" > wildo-apps.asc
