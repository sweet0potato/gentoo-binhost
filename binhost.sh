#!/usr/bin/env bash
#   ./binhost.sh                 full update
#   ./binhost.sh -v cat/name     build and install a package
#   ./binhost.sh status          follow the latest build
#   ./binhost.sh sync            push config only
#   ./binhost.sh connect         (re)write this machine's binhost config
#   ./binhost.sh setup [name]    make your own binhost from a clone
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

die() { echo "ERROR: $*" >&2; exit 1; }
SUDO=$(command -v doas || command -v sudo) || die "need doas or sudo"
repo() { git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##'; }

list_installed() {
    local d p
    for d in /var/db/pkg/*/*/; do
        d=${d%/}
        [[ $d != *-MERGING-* ]] || continue
        p=$(sed -E 's/-[0-9]+(\.[0-9]+)*[a-z]?(_(alpha|beta|pre|rc|p)[0-9]*)*(-r[0-9]+)?$//' <<<"${d#/var/db/pkg/}")
        echo "$p:$(cut -d/ -f1 "$d/SLOT")"
    done | grep -vE '^sys-kernel/([^:]*kernel|linux-firmware)' | sort -u
}

copy_config() {
    local p img=gentoo/stage3:latest
    if grep -rqiE --exclude-dir=gnupg --exclude='*~*' \
        '(token|password|passwd|secret|api_?key|access_?key|private_?key)[a-z0-9_]*[[:space:]]*=|://[^/ ]+:[^/@ ]+@' /etc/portage 2>/dev/null; then
        die "possible secret in /etc/portage; nothing copied"
    fi
    rm -rf config/portage; mkdir -p config/portage
    tar -C /etc/portage --exclude=./gnupg --exclude=./make.profile \
        --exclude=mybinhost.conf --exclude='*~' --exclude='*~echo' \
        -cf - . | tar -C config/portage -xf -
    cp /var/lib/portage/world config/world
    list_installed > config/installed
    p=$(readlink -f /etc/portage/make.profile); p=${p##*/profiles/}
    echo "$p" > config/profile
    [[ $p != *systemd* ]] || img=gentoo/stage3:systemd
    sed -i "s|image: gentoo/stage3:.*|image: $img|g" .github/workflows/build.yml
}

sync_config() {
    git pull -q --rebase --autostash
    copy_config
    git add -A config .github
    if ! git diff --cached --quiet -- config .github; then
        git --no-pager diff --cached -- config .github
        local ok=""
        read -rp "Publish these changes to a PUBLIC repo? [y/N] " ok || true
        if [[ $ok != [yY] ]]; then
            git reset -q -- config .github
            die "nothing was pushed"
        fi
        git commit -qm "sync config" -- config .github
    fi
    git push -q
}

watch_run() {
    local id=$1 out result
    SECONDS=0
    while true; do
        out=$(gh run view "$id" -R "$R" --json status,jobs -q '.status,
            (.jobs[].steps[]? | (if .status == "completed" then .conclusion
             elif .status == "in_progress" then "NOW" else "wait" end) + "  " + .name)')
        clear
        echo "https://github.com/$R/actions/runs/$id (watching ${SECONDS}s)"
        echo "$out"
        [[ ${out%%$'\n'*} != completed ]] || break
        sleep 30
    done
    result=$(gh run view "$id" -R "$R" --json conclusion -q .conclusion)
    echo "RESULT: $result"
    command -v notify-send >/dev/null && notify-send binhost "Build: $result" || true
    [[ $result == success ]] && return
    gh run view "$id" -R "$R" --log | grep -E '\* ERROR:|!!!' | cut -f3- | tail -n 20 || true
    return 1
}

build() {
    local tag id="" i
    tag="$(date +%s)-$$"
    gh workflow run build.yml -R "$R" -f pkg="$1" -f tag="$tag" -f delete="${2:-}"
    for i in {1..30}; do
        sleep 5
        id=$(gh run list -R "$R" -w build.yml -L 20 --json databaseId,displayTitle \
            -q ".[] | select(.displayTitle == \"build $tag\") | .databaseId")
        [[ -z $id ]] || break
    done
    [[ -n $id ]] || die "the build did not appear; check the Actions page"
    watch_run "$id"
}

plan() {
    local out
    echo ">>> Calculating dependencies..." >&2
    out=$($SUDO emerge -p --color=n --getbinpkg --usepkg "$@") || { echo "$out" >&2; return 1; }
    sed -nE 's/^\[ebuild[^]]*\] +([^ :]+).*/=\1/p' <<<"$out" |
        sed -E '/^=virtual\/|^=sys-kernel\/linux-firmware-|-bin-[0-9]/d'
}

connect() {
    local owner=${R%/*} fpr
    fpr=$(gpg --with-colons --show-keys binhost.asc | awk -F: '/^fpr/ && !n++ {print $10}')
    $SUDO mkdir -p /etc/portage/binrepos.conf
    printf '%s\n' '[mybinhost]' 'priority = 10000' \
        "sync-uri = https://${owner,,}.github.io/${R#*/}/" \
        'location = /var/cache/binhost/mybinhost' 'verify-signature = true' |
        $SUDO tee /etc/portage/binrepos.conf/mybinhost.conf >/dev/null
    $SUDO getuto
    local G=($SUDO gpg --homedir /etc/portage/gnupg --batch --yes)
    "${G[@]}" --import binhost.asc
    "${G[@]}" --pinentry-mode loopback --passphrase-file /etc/portage/gnupg/pass --lsign-key "$fpr"
    "${G[@]}" --check-trustdb
}

setup() {
    local name=${1:-gentoo-binhost} owner march=x86-64 mtune ok c
    [[ $EUID -ne 0 ]] || die "run as your normal user"
    for c in git gh gpg; do command -v $c >/dev/null || die "install $c first"; done
    gh auth status >/dev/null 2>&1 || gh auth login -s workflow
    gh auth setup-git
    owner=$(gh api user -q .login)
    [[ $(repo 2>/dev/null) != "$owner/"* ]] || die "this clone is already your binhost"
    ! gh repo view "$owner/$name" >/dev/null 2>&1 || die "$owner/$name already exists"
    grep -qw avx2 /proc/cpuinfo && march=x86-64-v3
    read -rp "CPU family to tune for [generic]: " mtune

    mkdir -p config
    echo "$march ${mtune:-generic}" > config/flags
    copy_config
    find config -type f
    read -rp "These files will be PUBLIC. Continue? [y/N] " ok
    [[ $ok == [yY] ]] || die "nothing was uploaded"
    rm -rf .git binhost.asc    # only after the user agreed

    KEYHOME=$(mktemp -d)
    trap 'gpgconf --homedir "$KEYHOME" --kill all; rm -rf "$KEYHOME"' EXIT
    gpg --homedir "$KEYHOME" --batch --passphrase '' --quick-gen-key "my binhost" ed25519 sign never
    gpg --homedir "$KEYHOME" --armor --export > binhost.asc

    sed -i "s|sweet0potato/gentoo-binhost/actions|$owner/$name/actions|g" README.md
    git init -q -b main
    git config user.name >/dev/null || git config user.name "$owner"
    git config user.email >/dev/null || git config user.email "$owner@users.noreply.github.com"
    git add -A
    git commit -qm "binhost setup"
    gh repo create "$name" --public --source=. --push
    R="$owner/$name"
    gpg --homedir "$KEYHOME" --armor --export-secret-keys | gh secret set BINHOST_KEY -R "$R"
    gh api -X POST "repos/$R/pages" -f build_type=workflow >/dev/null
    connect
    echo "Done. Now run ./binhost.sh"
}

if [[ ${1:-} == setup ]]; then shift; setup "$@"; exit; fi
R=$(repo)
case ${1:-} in
    status)
        watch_run "$(gh run list -R "$R" -w build.yml -L 1 --json databaseId -q '.[0].databaseId')"
        exit ;;
    now) sync_config; build ""; exit ;;
    list)
        o=${R%/*}
        curl -fsS "https://${o,,}.github.io/${R#*/}/Packages" | sed -n 's/^CPV: //p'
        exit ;;
    log)
        id=$(gh run list -R "$R" -w build.yml -s failure -L 1 --json databaseId -q '.[0].databaseId')
        [[ -n $id ]] || die "no failed runs"
        d=$(mktemp -d)
        gh run download "$id" -R "$R" -n build-logs -D "$d" || die "that run saved no logs"
        find "$d" -name build.log -exec tail -n 30 {} +
        echo "Full logs: $d"
        exit ;;
    cancel)
        for id in $(gh run list -R "$R" -w build.yml -L 10 --json databaseId,status \
                -q '.[] | select(.status != "completed") | .databaseId'); do
            gh run cancel "$id" -R "$R"
        done
        exit ;;
    help|--help|-h)
        printf '%s\n' "./binhost.sh [emerge args]   build, then install" \
            "  status | now | cancel    follow, start or stop builds" \
            "  log | list | sync        failed logs, packages, push config" \
            "  delete cat/name | all    remove published packages" \
            "  mode [auto|pages|releases]  where package files go" \
            "  connect                  (re)write this machine's binhost config" \
            "  setup [name]             make your own binhost"
        exit ;;
    delete)
        shift
        [[ $# -gt 0 ]] || die "usage: ./binhost.sh delete cat/name... | all"
        for a in "$@"; do
            [[ $a == all || $a =~ ^[a-z0-9-]+/[A-Za-z0-9+_-]+$ ]] || die "not cat/name or all: $a"
        done
        read -rp "Delete from the binhost: $* ? [y/N] " ok
        [[ $ok == [yY] ]] || die "nothing was deleted"
        build "" "$*"
        exit ;;
    mode)
        if [[ $# -lt 2 ]]; then cat ci/publish-mode; exit; fi
        [[ $2 =~ ^(auto|pages|releases)$ ]] || die "usage: ./binhost.sh mode [auto|pages|releases]"
        git pull -q --rebase --autostash
        echo "$2" > ci/publish-mode
        git add ci/publish-mode
        git diff --cached --quiet -- ci/publish-mode ||
            git commit -qm "ci: publish mode $2" ci/publish-mode
        git push -q
        echo "Mode: $2. Run ./binhost.sh now to apply it."
        exit ;;
    sync) sync_config; exit ;;
    connect) connect; exit ;;
esac

[[ $# -gt 0 ]] || set -- -vuDN --with-bdeps=y --rebuilt-binaries=y @world
for a in "$@"; do
    if [[ $a == --update || $a =~ ^-[a-zA-Z]*u ]]; then $SUDO emaint sync -a; break; fi
done

list=$(plan "$@")
if [[ -n $list ]]; then
    echo "GitHub needs to build:"; echo "$list"
    sync_config
    if build "$(echo $list)"; then
        for i in {1..10}; do    # GitHub Pages can lag
            [[ -n $(plan "$@") ]] || break
            sleep 60
        done
    else
        echo "Build had errors. Check the preview before saying yes."
    fi
fi
$SUDO emerge -a --getbinpkg --usepkg "$@"
