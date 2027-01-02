# gentoo-binhost

![build](https://github.com/sweet0potato/gentoo-binhost/actions/workflows/build.yml/badge.svg)

A personal Gentoo binary package host: GitHub Actions compiles, GitHub
Pages serves, and my laptop only downloads and installs.

## Why I use GitHub as a binhost

**I don't want my laptop battery to die.** Gentoo builds packages from
source, and long compiles drain the battery. Here GitHub's machines do
the compiling instead. Standard runners are free for public repositories.

> *It works better if you plug it in.*<br>
> — Sattinger's Law

> *Never put off till run-time what you can do at compile-time.*<br>
> — D. Gries

> *All power corrupts, but we need electricity.*

### Why GitHub Pages and not Releases

- **Folders:** Portage's package layout can be uploaded as it is. Release
  files sit in one flat list, so names and index paths would need rewriting.
- **Consistency:** the index and packages are published together. Release
  files change one at a time, so a download could catch a mismatch.
- **Less to maintain:** no custom upload or cleanup of old release files.

The trade-off is size: a Pages site is limited to 1 GB. Releases has no
total limit, so the [publish modes](#publish-modes) can move package files
there. The index stays on Pages, and is switched only after the upload.

## Contents

- [Commands](#commands)
- [How it works](#how-it-works)
- [What gets published](#what-gets-published)
- [Files](#files)
- [Configuration](#configuration)
- [Make your own](#make-your-own)
- [Connect another machine](#connect-another-machine)
- [Maintenance](#maintenance)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Limits](#limits)
- [License](#license)
- [AI disclosure](#ai-disclosure)

## Commands

Run these inside the repo folder.

| Command | What it does |
|---|---|
| `./binhost.sh` | full update of `@world` |
| `./binhost.sh -v cat/name` | build and install one package |
| `./binhost.sh <emerge args>` | same, with your own options |
| `./binhost.sh status` | follow the latest build |
| `./binhost.sh now` | start a full build, install nothing |
| `./binhost.sh cancel` | stop running and queued builds |
| `./binhost.sh log` | logs from the last failed build |
| `./binhost.sh list` | published packages |
| `./binhost.sh delete cat/name` | remove a published package (or `all`) |
| `./binhost.sh mode [name]` | show or set `pages`, `releases` or `auto` |
| `./binhost.sh sync` | push Portage config only |
| `./binhost.sh connect` | (re)write this machine's binhost config |
| `./binhost.sh setup [name]` | make your own binhost from a clone |
| `./binhost.sh help` | short help |

It uses `doas`, or `sudo` if `doas` is not installed.

## How it works

1. For updates, syncs the package trees.
2. Runs a preview to find what this machine would have to compile.
3. Copies `/etc/portage`, `world` and the installed package list into
   `config/`, shows you the changes and pushes only after you agree.
4. GitHub installs your laptop's build tools and builds those packages. If
   the build fails, it installs everything else your laptop has and tries
   again. A separate job, where no ebuild runs, signs them before publishing.
5. Runs `emerge`, which asks before installing. Full updates also
   reinstall packages that were rebuilt at the same version.

A nightly build also runs at 18:00 UTC (02:00 UTC+8), using the last
pushed config.

**To save battery, check the preview.** Anything marked `[ebuild]`
compiles on your machine. `-bin`, virtual and firmware packages show
that way too, but have nothing to compile.

## What gets published

Only packages compiled and signed by the builder. Virtuals, `*-bin`
packages, kernel sources and `linux-firmware` are left out. At most two builds are kept
per package. Everything else comes from Gentoo's own sources.

To remove packages, run `./binhost.sh delete cat/name`, or `delete all`.
Anything still in your config is built again by the next full or nightly
build, so remove it from your system and run `./binhost.sh sync` first if
it should stay gone.

## Publish modes

Pages always serves the package index, so your machine needs no changes
when the mode does. Run `./binhost.sh now` after changing it.

| Mode | Where package files go |
|---|---|
| `pages` (default) | Pages; publishing fails above 1 GB |
| `releases` | a GitHub release per publish |
| `auto` | Pages, then Releases above 900 MiB; back below 700 MiB |

In `releases` mode the current and previous releases are kept, or only the
current one after a delete. Back on Pages, releases older than 2 days go.

At each build, `eclean-pkg --changed-deps` removes packages whose ebuild has
left the tree or has changed dependencies.

Full updates use `--rebuilt-binaries=y`, so a package rebuilt at the same
version is installed again. This also applies to Gentoo's own binhost.

Every entry in `/etc/portage/binrepos.conf` needs its own `location`.

## Files

| Path | Purpose |
|---|---|
| `binhost.sh` | everything you run |
| `install.sh` | makes a new binhost from this project |
| `ci/configure.sh` | sets up the builder; trusts the public key only |
| `ci/build.sh` | compiles, retries failures, prints log tails every minute |
| `ci/publish.sh` | prunes packages |
| `ci/sign.sh` | signs and indexes packages in a clean job |
| `ci/delete.sh` | removes published packages on request |
| `ci/release.py` | chooses Pages or Releases, cleans up old releases |
| `ci/publish-mode` | the chosen mode |
| `.github/workflows/build.yml` | build, deploy and report |
| `config/portage/` | copy of `/etc/portage` |
| `config/world` | copy of the world file |
| `config/installed` | installed packages; build tools go in before building |
| `config/profile` | Portage profile |
| `config/flags` | `-march` and `-mtune` values |
| `binhost.asc` | public signing key |
| `.github/workflows/lint.yml` | runs ShellCheck and the tests |
| `tests/` | tests for the installer and release cleanup |
| `.github/dependabot.yml` | monthly updates for GitHub Actions |
| `CONTRIBUTING.md` | commit and script rules |
| `LICENSE` | MIT license |

## Configuration

Edit `/etc/portage` as usual; `config/portage/` is overwritten on every
sync. USE flags, keywords, licenses, masks and overlays are all copied.
Your compiler flags are kept, except `-march` and `-mtune`, which come from
`config/flags`.

The builder targets `x86-64-v3` tuned for Alder Lake (Intel Core
i3-1215U), not `native`, because its CPU differs from the laptop's.
Change `config/flags` for other hardware.

To change the schedule, edit the `cron` line in the workflow. It uses UTC.

## Make your own

For amd64 Gentoo (not musl) with `doas` or `sudo`. You need a GitHub account.

**Your repo will be public**, including `/etc/portage`, your world file
and the list of installed packages (kernels and firmware left out).
Remove secrets first.

Download the installer, read it, check your machine, then install. Run it
as your normal user, not through `doas`:

    wget https://raw.githubusercontent.com/sweet0potato/gentoo-binhost/main/install.sh
    less install.sh
    bash install.sh --check
    bash install.sh my-binhost

It installs missing tools (it asks first), logs you in to GitHub, clones
this project into `~/my-binhost` and runs `./binhost.sh setup`, which asks
for a CPU family, shows what will be uploaded, creates your signing key and
repo, enables Pages and connects your machine. Then build and install:

    cd ~/my-binhost
    ./binhost.sh

If `--check` warns about CPU flags, compare yours with
`app-portage/cpuid2cpuflags` and drop any GitHub's machines may lack.

## Connect another machine

It needs a compatible CPU, the same profile and matching USE flags.
Install `git` and `app-crypt/gnupg`, then clone your repo and connect:

    git clone https://github.com/USER/REPO
    cd REPO
    ./binhost.sh connect

This writes `/etc/portage/binrepos.conf/mybinhost.conf` with its own cache
`location`, then imports and trusts the key in `binhost.asc`.

Install with `doas emerge -av --getbinpkg cat/name`. On a second machine,
run only `connect`, `list` and `help`: other commands can change the shared
config or published packages.

## Maintenance

**Update GitHub Actions:** Dependabot opens pull requests monthly. Read
the release notes, merge, then run `./binhost.sh now` to test the build.

**Replace the signing key** if it may have leaked:

    export GNUPGHOME=$(mktemp -d)
    gpg --batch --passphrase '' --quick-gen-key "my binhost" ed25519 sign never
    gpg --armor --export > binhost.asc
    gpg --armor --export-secret-keys | gh secret set BINHOST_KEY
    unset GNUPGHOME
    gh cache delete --all
    git commit -am "new signing key" && git push

Then remove the old key from `/etc/portage/gnupg` with
`--delete-keys`, run `./binhost.sh connect` to trust the new one, then
`./binhost.sh now`. Other machines need `git pull` first.

**Remove the binhost** from a machine:

    doas rm /etc/portage/binrepos.conf/mybinhost.conf
    doas rm -rf /var/cache/binhost/mybinhost

Delete its key from `/etc/portage/gnupg`, and delete the GitHub repo in
its settings if you no longer need it.

## Troubleshooting

| Problem | What to do |
|---|---|
| Build failed | one retry is automatic; if it fails too, `./binhost.sh log` |
| Preview shows `[ebuild]` | versions or USE flags differ, or Pages is still updating; wait a few minutes |
| Blank screen after password | dependencies are being calculated |
| Push fails | check `gh auth status`; the token needs the `workflow` scope |
| Signature error | `git pull`, then `./binhost.sh connect` |
| Two binhosts share a `location` | give each entry in `/etc/portage/binrepos.conf` its own, then `./binhost.sh sync` |
| Set up before `connect` existed | run `./binhost.sh connect` once to add the `location` line |
| Compiles although a package is listed | compare USE flags: `emerge -pv --getbinpkg --usepkgonly --binpkg-respect-use=n cat/name` |
| Linker errors after installing | update GCC to the latest stable version |
| Nightly builds stopped | GitHub disables schedules after 60 days without activity; re-enable in the Actions tab |

## Security

- Never put passwords or tokens in `/etc/portage`. The secret check
  before copying is basic and can miss things.
- Build logs and published packages are public.
- The private key is in the `BINHOST_KEY` repository secret. It has no
  passphrase, so protect your GitHub account with two-factor login.
- Only trust a binhost you control: its packages install as root.

## Limits

- The build step stops after 5 hours, setup and retry included; run it again to
  continue.
- GitHub Pages sites are limited to about 1 GB. A release holds up to
  1000 files, each under 2 GiB.
- Do not publish software you may not redistribute.
- Follow GitHub's terms on Actions use, and avoid needless builds.

## License

The scripts and documentation are under the [MIT license](LICENSE).
Published packages keep their own licenses.

## AI disclosure

The scripts, workflow and documentation in this repository were written
with the help of Claude, an AI model made by Anthropic, at my direction.

AI-generated code can contain mistakes, and not every command or path
here has been tested. Read the scripts before running them, especially
the parts that use root, handle signing keys or publish your files.
Use at your own risk.
