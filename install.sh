#!/usr/bin/env bash
# Make your own binhost from this project.
#   bash install.sh [--check] [repo-name]
# --check only tests this machine and changes nothing.
set -euo pipefail
UPSTREAM=https://github.com/sweet0potato/gentoo-binhost
ROOT=${BINHOST_ROOT:-}    # used by the tests

die() { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARNING: $*" >&2; }

main() {
    local check="" name="" a c dir su ok march
    local missing=()
    for a in "$@"; do
        case $a in
            --check) check=1 ;;
            -h|--help) echo "usage: bash install.sh [--check] [repo-name]"; return ;;
            -*) die "unknown option: $a" ;;
            *) name=$a ;;
        esac
    done
    name=${name:-gentoo-binhost}
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || die "repo name may use letters, digits, . _ -"
    dir=$HOME/$name

    [[ $EUID -ne 0 ]] || die "run as your normal user, without doas or sudo"
    [[ -f $ROOT/etc/gentoo-release ]] || die "this is not Gentoo"
    [[ $(uname -m) == x86_64 ]] || die "only amd64 is supported"
    [[ $(readlink -m "$ROOT/etc/portage/make.profile") != *musl* ]] || die "musl is not supported"
    [[ -r $ROOT/var/lib/portage/world ]] || die "cannot read the world file"
    su=$(command -v doas || command -v sudo) || die "need doas or sudo"

    command -v git >/dev/null || missing+=(dev-vcs/git)
    command -v gh >/dev/null || missing+=(dev-util/github-cli)
    command -v gpg >/dev/null || missing+=(app-crypt/gnupg)

    if grep -rqE 'avx_vnni|avx512' "$ROOT/etc/portage" 2>/dev/null; then
        warn "/etc/portage mentions avx_vnni or avx512."
        warn "GitHub's machines may lack them; remove those CPU flags first."
    fi
    march=$(gcc -march=native -Q --help=target 2>/dev/null | awk '$1=="-march="{print $2; exit}') || march=""
    [[ -z $march ]] || echo "Your CPU family (answer for the 'tune for' question): $march"

    if [[ -n $check ]]; then
        [[ ${#missing[@]} -eq 0 ]] || echo "Would install: ${missing[*]}"
        echo "Check passed. Nothing was changed."
        return
    fi
    [[ -t 0 ]] || die "run this from a terminal: bash install.sh"
    [[ ! -e $dir ]] || die "$dir already exists; move it or choose another name"

    if [[ ${#missing[@]} -gt 0 ]]; then "$su" emerge -an "${missing[@]}"; fi
    for c in git gh gpg; do command -v "$c" >/dev/null || die "$c is still missing"; done

    gh auth status >/dev/null 2>&1 || gh auth login -s workflow
    # pushing workflow files needs this scope; find out before anything is created
    if [[ -z ${GH_TOKEN:-}${GITHUB_TOKEN:-} ]] &&
        ! grep -qiE '^x-oauth-scopes:.*\bworkflow\b' <<<"$(gh api -i user)"; then
        gh auth refresh -h github.com -s workflow
    fi

    echo "Your new repo will be PUBLIC, including /etc/portage and your package list."
    read -rp "Continue? [y/N] " ok
    [[ $ok == [yY] ]] || die "nothing was created"

    git clone -q "$UPSTREAM" "$dir"
    cd "$dir"
    if ! ./binhost.sh setup "$name"; then
        cat >&2 <<MSG

Setup did not finish. Your files are in $dir.
- If the only failure was while trusting the key (the last step):
      cd $dir && ./binhost.sh connect
- Otherwise delete the GitHub repo "$name" if it was created (its Settings
  page), remove $dir, and run this installer again.
MSG
        return 1
    fi
    echo "Installed in $dir. Next: cd $dir && ./binhost.sh"
}

main "$@"
