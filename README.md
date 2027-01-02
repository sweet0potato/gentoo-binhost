# gentoo-binhost

A personal Gentoo binhost: GitHub Actions compiles, GitHub Pages serves.

- URL: https://sweet0potato.github.io/gentoo-binhost/
- Target: Intel Core i3-1215U, amd64, built with `-march=x86-64-v3 -mtune=alderlake`

## Usage

Run from this folder:

    ./binhost.sh                     # full update (-vuDN --with-bdeps=y @world)
    ./binhost.sh -v category/name    # build and install one package
    ./status.sh                      # follow the latest build

`binhost.sh` works out what would be compiled locally, pushes the Portage
config and `world`, asks GitHub to build those versions, then installs.
Updates also sync the package trees first. Builds run only on request.

## What gets published

Only packages compiled by the builder and signed with its key.
Virtuals, `*-bin` packages and `linux-firmware` are left out.
At most two builds are kept per package.

## Files

| Path | Purpose |
|---|---|
| `.github/workflows/build.yml` | build, prune and deploy |
| `binhost.sh` | sync, build, install |
| `status.sh` | build progress and result |
| `portage/`, `world` | copy of the laptop's config (overwritten on sync) |
| `binhost.asc` | public signing key |

Edit Portage settings in `/etc/portage`, not in `portage/`.

## Setting up a machine again

`/etc/portage/binrepos.conf/mybinhost.conf`:

    [mybinhost]
    priority = 10000
    sync-uri = https://sweet0potato.github.io/gentoo-binhost/
    verify-signature = true

Trust the key (from this folder):

    doas getuto
    doas gpg --homedir /etc/portage/gnupg --import binhost.asc
    doas gpg --homedir /etc/portage/gnupg --batch --yes --pinentry-mode loopback \
        --passphrase-file /etc/portage/gnupg/pass \
        --lsign-key 4085344EF6F3569A27DAFF7B253C5DD725818459
    doas gpg --homedir /etc/portage/gnupg --check-trustdb

## Limits

- A job is cut off after 6 hours; the build step stops at 5.
- GitHub Pages sites are limited to about 1 GB.
- This repo is public. Never put secrets in `/etc/portage`.
- The signing key is stored in the `BINHOST_KEY` repository secret.

## Make your own

See [GUIDE.md](GUIDE.md).
