#!/usr/bin/env bash
# usage: ./binhost.sh                  full verbose system update
#        ./binhost.sh -v <package>     build and install one package
set -euo pipefail
R=sweet0potato/gentoo-binhost
cd "$(dirname "$(readlink -f "$0")")"
[[ $# -gt 0 ]] || set -- -vuDN --with-bdeps=y @world

# refresh the package tree when updating
for a in "$@"; do
    if [[ $a == --update || $a =~ ^-[a-zA-Z]*u ]]; then doas emaint sync -a; break; fi
done

# what would this laptop have to compile?
plan() {
    local out
    echo ">>> Calculating dependencies, this can take a few minutes..." >&2
    out=$(doas emerge -p --color=n --getbinpkg --usepkg "$@") || { echo "$out" >&2; return 1; }
    sed -nE 's/^\[ebuild[^]]*\] +([^ :]+).*/=\1/p' <<<"$out" | sed -E '/^=virtual\/|^=sys-kernel\/linux-firmware-|-bin-[0-9]/d'
}
list=$(plan "$@")

if [[ -n $list ]]; then
    echo "GitHub needs to build:"; echo "$list"

    # send current config
    git pull -q --ff-only
    cp /var/lib/portage/world world
    rm -rf portage; mkdir portage
    tar -C /etc/portage --exclude=./gnupg --exclude=./make.profile \
        --exclude=mybinhost.conf --exclude='*~' --exclude='*~echo' -cf - . | tar -C portage -xf -
    find portage -type f -exec sed -i -E \
        -e 's/-march=[A-Za-z0-9_.-]+/-march=x86-64-v3/g' \
        -e 's/-mtune=[A-Za-z0-9_.-]+/-mtune=alderlake/g' \
        -e 's/target-cpu=native/target-cpu=x86-64-v3/g' {} +
    if grep -rqiE '(token|password|passwd|secret)[a-z_]*=|://[^/ ]+:[^/@ ]+@' portage; then
        echo "Possible secret in portage config; not pushing." >&2; exit 1
    fi
    git add -A world portage
    git diff --cached --quiet || { git commit -qm "sync config"; git push -q; }

    # build and wait
    last() { gh run list -R $R -w build.yml -e workflow_dispatch -L1 --json databaseId -q '.[0].databaseId'; }
    old=$(last)
    gh workflow run build.yml -R $R -f pkg="$(echo $list)"
    id=$old
    while [[ $id == "$old" ]]; do sleep 5; id=$(last); done
    gh run watch "$id" -R $R --exit-status || echo "Build run failed; check it before continuing."

    left=$(plan "$@")
    if [[ -n $left ]]; then
        echo "Still not available as binaries (GitHub Pages can lag ~10 min):"; echo "$left"
    fi
fi

doas emerge -a --getbinpkg --usepkg "$@"
