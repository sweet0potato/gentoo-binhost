#!/usr/bin/env bash
# usage: ./status.sh [run-id]    (default: latest run)
set -euo pipefail
R=sweet0potato/gentoo-binhost
id=${1:-$(gh run list -R $R -w build.yml -L1 --json databaseId -q '.[0].databaseId')}
[[ -n $id ]] || { echo "No runs found."; exit 1; }

while true; do
    out=$(gh run view "$id" -R $R --json status,createdAt,jobs -q '
        ([.status, .createdAt] | @tsv),
        (.jobs[].steps[] |
          (if .status == "completed" then
              (if .conclusion == "success" then "done  "
               elif .conclusion == "skipped" then "skip  "
               else "FAIL  " end)
           elif .status == "in_progress" then "NOW   "
           else "wait  " end) + .name)')
    IFS=$'\t' read -r state started <<<"$out"
    secs=$(( $(date +%s) - $(date -d "$started" +%s) ))
    clear
    printf 'Run %s: %s (%dh %02dm since start)\n' "$id" "$state" $((secs/3600)) $((secs%3600/60))
    echo "Live log: https://github.com/$R/actions/runs/$id"
    echo
    tail -n +2 <<<"$out"
    [[ $state != completed ]] || break
    sleep 30
done

echo
log=$(gh run view "$id" -R $R --log)
if grep -q '##\[error\]' <<<"$log"; then
    result="Build finished WITH ERRORS"
    echo "$result:"
    grep -E '##\[error\]|\* ERROR:|!!!' <<<"$log" | cut -f3- | cut -c30- | tail -n 20
else
    result="Build finished OK"
    echo "$result"
fi
grep -E '##\[(notice|warning)\]Build' <<<"$log" | sed 's/.*##\[[a-z]*\]//' || true
command -v notify-send >/dev/null && notify-send "binhost" "$result" || true
