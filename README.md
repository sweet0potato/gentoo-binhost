# gentoo-binhost

![build](https://github.com/sweet0potato/gentoo-binhost/actions/workflows/build.yml/badge.svg)

A personal Gentoo binhost: GitHub Actions compiles, GitHub Pages serves.

## Usage

    ./binhost.sh                  # full update (-vuDN --with-bdeps=y @world)
    ./binhost.sh -v cat/name      # build and install one package
    ./binhost.sh status           # follow the latest build
    ./binhost.sh now              # start a full build, install nothing
    ./binhost.sh cancel           # stop running builds
    ./binhost.sh log              # logs from the last failed build
    ./binhost.sh list             # published packages
    ./binhost.sh sync             # push Portage config only
    ./binhost.sh help

## How it works

1. Syncs the package trees (for updates).
2. Finds what your machine would have to compile.
3. Copies your Portage config and `world` to `config/` and pushes.
4. GitHub builds, signs and publishes the packages.
5. Installs with `emerge`, asking first.

A nightly build runs at 18:00 UTC using the last pushed config.

Only packages compiled and signed by the builder are published. Virtuals,
`*-bin` packages and `linux-firmware` are left out. At most two builds
are kept per package.

## Layout

| Path | Purpose |
|---|---|
| `binhost.sh` | everything you run |
| `ci/configure.sh` | sets up the builder and signing key |
| `ci/build.sh` | compiles |
| `ci/publish.sh` | prunes and indexes |
| `.github/workflows/build.yml` | workflow |
| `config/` | copy of your config (edit `/etc/portage`, not this) |
| `binhost.asc` | public signing key |

## Make your own

For amd64 Gentoo (not musl). You need a GitHub account.

**Your repo will be public**, including your package list and
`/etc/portage`. Remove secrets first.

1. Install the tools (use `sudo` if you don't have `doas`):

       doas emerge -a dev-vcs/git dev-util/github-cli app-crypt/gnupg

2. Check your CPU flags with `app-portage/cpuid2cpuflags`. Drop any
   that GitHub's machines may lack, such as `avx_vnni`.

3. Clone and run setup as your normal user:

       git clone https://github.com/sweet0potato/gentoo-binhost
       cd gentoo-binhost
       ./binhost.sh setup my-binhost

   It logs you in to GitHub, asks for a CPU family, shows what will be
   uploaded, creates your own signing key and repo, enables Pages and
   connects your machine.

4. Build and install:

       ./binhost.sh

## Connect another machine

It needs a compatible CPU, the same profile and matching USE flags.
Clone your repo, then add `/etc/portage/binrepos.conf/mybinhost.conf`:

    [mybinhost]
    priority = 10000
    sync-uri = https://USER.github.io/REPO/
    verify-signature = true

Trust the key, using the fingerprint shown by
`gpg --show-keys binhost.asc`:

    doas getuto
    doas gpg --homedir /etc/portage/gnupg --import binhost.asc
    doas gpg --homedir /etc/portage/gnupg --batch --yes --pinentry-mode loopback \
        --passphrase-file /etc/portage/gnupg/pass --lsign-key FINGERPRINT
    doas gpg --homedir /etc/portage/gnupg --check-trustdb

## Troubleshooting

- **Build failed:** `./binhost.sh log`
- **Preview shows `[ebuild]`:** versions or USE flags differ, or GitHub
  Pages hasn't updated yet. Wait a few minutes.
- **Blank screen after the password:** it is calculating dependencies.
- **Nightly builds stopped:** GitHub disables schedules after 60 days
  without repository activity. Re-enable them in the Actions tab.

## Limits

- The build step stops after 5 hours; run it again to continue.
- GitHub Pages sites are limited to about 1 GB.
- The private signing key is in the `BINHOST_KEY` repository secret.
