#!/usr/bin/env bash
set -euo pipefail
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

echo "::warning::Build failed; installing the laptop's packages and retrying"
have=()
while read -r atom; do
    if [[ -n $(portageq best_visible / "$atom" 2>/dev/null) ]]; then have+=("$atom"); fi
done < config/installed
run --oneshot --noreplace --getbinpkg --backtrack=100 "${have[@]}" || true
run "${target[@]}"
