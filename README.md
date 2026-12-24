# Wildo's apps: Linux packages

Packages of [Wildo's Linux apps](https://williammaitland.net/apps) for Debian, Ubuntu and Arch:
Ouroboros Controllers (formerly Akai Configurator), MIDI Bridge, TAE Control and the TAE Control plugin, BeatPad and the BeatPad plugin, Tahuti, Verity, Ouroboros, Ouroboros Studio, Ouroboros Synth, Orpheus, Harpocrates, and the Ouroboros suite.
(Fedora packages are built on Copr from each app's own repository.)

## Install

**Debian 13 and Ubuntu 26.04** (apt repository on GitHub Pages):

```bash
sudo curl -fsSLo /etc/apt/keyrings/wildo-apps.gpg https://anotherwildo.github.io/Packages/wildo-apps.gpg
sudo curl -fsSLo /etc/apt/sources.list.d/wildo-apps.sources https://anotherwildo.github.io/Packages/wildo-apps.sources
sudo apt update
sudo apt install beatpad beatpad-plugin
```

**The whole Ouroboros suite** (looper, studio, pedalboard, vocal booth, synth,
drums, MIDI tools) in one go: `sudo apt install ouroboros-suite` (Fedora:
`sudo dnf install ouroboros-suite`). Each app still updates on its own.

**Arch Linux** (pacman repository, signed with the same key as the apt one):

```bash
curl -fsSL https://anotherwildo.github.io/Packages/wildo-apps.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key "$(curl -fsSL https://github.com/anotherwildo/packages/releases/download/arch-repo/fingerprint.txt)"
printf '\n[wildo-apps]\nServer = https://github.com/anotherwildo/packages/releases/download/arch-repo\n' | sudo tee -a /etc/pacman.conf
sudo pacman -Sy beatpad beatpad-plugin
```

(The fingerprint is also on https://anotherwildo.github.io/Packages/. The AUR is
closed to new accounts for now; the PKGBUILDs go there once it reopens.)

**Fedora** (Copr): `sudo dnf copr enable anotherwildo/apps && sudo dnf install beatpad beatpad-plugin`

| Package | App |
|---|---|
| `ouroboros-controllers` | Ouroboros Controllers: MIDImix, MPD218 and MC6 Pro setup (formerly `akai-configurator`; installed with `ouroboros`) |
| `midi-bridge` | MIDI Bridge |
| `tae-control` | TAE Control |
| `tae-control-plugin` | TAE Control as a CLAP/VST3 plugin |
| `tahuti` | Tahuti |
| `verity-ripper` | Verity (the command is `verity`) |
| `beatpad` | BeatPad |
| `beatpad-plugin` | BeatPad as a CLAP/VST3 plugin |
| `ouroboros` | Ouroboros looper (the app plus its CLAP/VST3 plugin) |
| `ouroboros-studio` | Ouroboros Studio, plus the Ouroboros Pedalboard, Ouroboros Vocal Booth and Ouroboros Sampler apps and their CLAP/VST3 plugins |
| `ouroboros-synth` | Ouroboros Synth, the modular synth room (the app plus its CLAP/VST3 plugin) |
| `ouroboros-suite` | Installs the whole Ouroboros suite (follows Ouroboros Studio's version; built on Fedora from the studio's repository) |
| `orpheus` | Orpheus song trainer (the app plus its CLAP/VST3 plugin) |
| `harpocrates` | Harpocrates: OpenPGP keys and file encryption, without GnuPG |
| `python3-alsa-midi` / `python-alsa-midi` | a library MIDI Bridge, TAE Control and BeatPad need |

## How it works

Nothing here needs to change when an app gets a new version. Tag the app's
repository as usual (`v1.2.3`, or `plugin-v1.2.3` for the BeatPad plugin) and,
within the hour:

- **Apt repository** (`.github/workflows/apt.yml`): builds every app as a
  `.deb` from its newest tag (`tools/build-debs.py`), installs and checks them
  all on Debian 13 and Ubuntu 26.04 (`tools/test-debs.sh`), then signs the
  repository and publishes it on GitHub Pages (`apt/make-repo.sh`).
- **Arch** (`.github/workflows/aur.yml`): writes the PKGBUILDs for the newest
  tags (`aur/render.py`), builds, installs and checks them all on Arch
  (`tools/aur-build.sh`), signs the packages and publishes them as a pacman
  repository in this repository's `arch-repo` release (`tools/arch-repo.sh`),
  then pushes the PKGBUILDs to the AUR if an AUR key is set (`tools/aur-publish.sh`).

Package details (dependencies, descriptions, desktop files) live in
`apps.json`. To add an app, add it there.

You can also run either workflow by hand from the Actions tab.

## One-time setup

- **Pages:** Settings → Pages → Source: *GitHub Actions*.
- **Secret `APT_SIGNING_KEY`:** the armored private GPG key that signs the apt
  and Arch repositories. Its public half is published as `wildo-apps.gpg`. If it's ever
  lost, make a new one; users then download the new `wildo-apps.gpg` once.
- **Secret `AUR_SSH_KEY`:** the private SSH key of your AUR account. Its
  public half goes in your AUR account (My Account → SSH Public Key).
- **Variable `AUR_USERNAME`** (optional): your AUR user name, if it isn't
  `anotherwildo`.
