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
    set -- --oneshot $PKG
else
    set -- -uDN --with-bdeps=y @world
fi
timeout 300m emerge --jobs="$(nproc)" --load-average="$(nproc)" --usepkg --keep-going "$@"
