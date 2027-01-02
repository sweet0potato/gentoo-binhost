#!/usr/bin/env bash
set -euo pipefail
if [[ -n ${DELETE:-} ]]; then exec bash ci/delete.sh; fi
( while sleep 60; do
    for l in /var/tmp/portage/*/*/temp/build.log; do
        if [[ -f $l ]]; then echo "--- $l"; tail -n 5 "$l"; fi
    done
done ) &
trap "kill $!" EXIT

set -f
if [[ -n ${PKG:-} ]]; then
    target=(--oneshot $PKG)
else
    target=(-uDN --with-bdeps=y @world)
fi

END=$((SECONDS + 300*60))    # shared 5 hour budget
run() {
    local left=$((END - SECONDS))
    ((left > 60)) || return 124
    timeout "$left" emerge --jobs="$(nproc)" --load-average="$(nproc)" \
        --usepkg --keep-going "$@"
}

extra=$(grep -v '^#' ci/extra-bdeps 2>/dev/null | xargs || true)
if [[ -n $extra ]]; then run --oneshot --noreplace --getbinpkg $extra || true; fi

if run "${target[@]}"; then exit 0; fi

# Install atoms; if the set is refused, split it so one bad atom cannot block the rest.
fill() {
    (($#)) || return 0
    if run --oneshot --noreplace --getbinpkg --backtrack=100 "$@"; then return 0; fi
    (($# > 1)) || { echo "::warning::Could not install $1"; return 0; }
    local half=$(($# / 2))
    fill "${@:1:half}"
    fill "${@:half+1}"
}

echo "::warning::Build failed; installing the laptop's build tools and retrying"
have=()
tools=()
while read -r atom; do
    [[ -n $(portageq best_visible / "$atom" 2>/dev/null) ]] || continue
    have+=("$atom")
    case $atom in dev-build/*|dev-util/*|virtual/*) tools+=("$atom") ;; esac
done < config/installed
fill "${tools[@]}"
if run "${target[@]}"; then exit 0; fi

echo "::warning::Still failing; installing all of the laptop's packages"
run --oneshot --noreplace --getbinpkg --backtrack=100 "${have[@]}" || true
run "${target[@]}"
