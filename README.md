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

## Make your own Gentoo binhost

For amd64 Gentoo (not musl). You need a GitHub account, `git`, `gpg` and
`github-cli`. Replace `doas` with `sudo` if that is what you use.

The repo is **public**: your package list and `/etc/portage` will be visible.
Remove secrets first, and do not publish software you may not redistribute.

### 1. Copy the project

    git clone https://github.com/sweet0potato/gentoo-binhost my-binhost
    cd my-binhost
    rm -rf .git portage world binhost.asc

### 2. Set your values

    gh auth login -s workflow
    gh auth setup-git

    OWNER=$(gh api user -q .login)
    REPO=my-binhost
    MARCH=x86-64-v3        # use x86-64 if your CPU lacks AVX2
    MTUNE=generic          # or your CPU family, e.g. alderlake, znver3
    PROFILE=$(readlink -f /etc/portage/make.profile)
    PROFILE=${PROFILE##*/profiles/}
    IMAGE=gentoo/stage3:latest      # systemd users: gentoo/stage3:systemd

    sed -i "s|sweet0potato/gentoo-binhost|$OWNER/$REPO|g" binhost.sh status.sh
    sed -i "s/x86-64-v3/$MARCH/g; s/alderlake/$MTUNE/g" binhost.sh .github/workflows/build.yml
    sed -i "s|eselect profile set \".*\"|eselect profile set \"$PROFILE\"|
            s|image: gentoo/stage3:.*|image: $IMAGE|" .github/workflows/build.yml
    # sudo users only:
    # sed -i 's/doas/sudo/g' binhost.sh

Set your CPU USE flags with `app-portage/cpuid2cpuflags`. Leave out
instruction sets that GitHub's runners may lack, such as `avx_vnni`.

### 3. Copy your config

    mkdir portage
    tar -C /etc/portage --exclude=./gnupg --exclude=./make.profile \
        --exclude=mybinhost.conf --exclude='*~' --exclude='*~echo' \
        -cf - . | tar -C portage -xf -
    cp /var/lib/portage/world world
    sed -i -E "s/-march=[A-Za-z0-9_.-]+/-march=$MARCH/g
               s/-mtune=[A-Za-z0-9_.-]+/-mtune=$MTUNE/g" portage/make.conf

Read through `portage/` before going further.

### 4. Create a signing key

Use a new key for this only. Never upload your personal key.

    export GNUPGHOME=$(mktemp -d)
    gpg --batch --passphrase '' --quick-gen-key "my binhost" ed25519 sign never
    gpg --armor --export > binhost.asc
    gpg --armor --export-secret-keys > /tmp/binhost.key
    FPR=$(gpg --with-colons --list-keys | awk -F: '/^fpr/{print $10; exit}')
    unset GNUPGHOME

### 5. Publish

    git init -b main
    git add -A
    git commit -m "my binhost"
    gh repo create "$REPO" --public --source=. --push
    gh secret set BINHOST_KEY -R "$OWNER/$REPO" < /tmp/binhost.key &&
        rm /tmp/binhost.key
    gh api -X POST "repos/$OWNER/$REPO/pages" -f build_type=workflow

### 6. Connect your machine

    doas mkdir -p /etc/portage/binrepos.conf
    printf '%s\n' '[mybinhost]' 'priority = 10000' \
        "sync-uri = https://${OWNER,,}.github.io/$REPO/" \
        'verify-signature = true' |
        doas tee /etc/portage/binrepos.conf/mybinhost.conf

    doas getuto
    doas gpg --homedir /etc/portage/gnupg --import binhost.asc
    doas gpg --homedir /etc/portage/gnupg --batch --yes --pinentry-mode loopback \
        --passphrase-file /etc/portage/gnupg/pass --lsign-key "$FPR"
    doas gpg --homedir /etc/portage/gnupg --check-trustdb

### 7. Build

    ./binhost.sh

Follow progress from another terminal with `./status.sh`.
