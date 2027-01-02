#!/usr/bin/env bash
# remove the packages named in $DELETE; publish.sh then rebuilds the index
set -euo pipefail
set -f
P=${BINPKGS:-/var/cache/binpkgs}
for a in $DELETE; do
    if [[ $a == all ]]; then
        find "$P" -name '*.gpkg.tar' -delete
    elif [[ $a =~ ^[a-z0-9-]+/[A-Za-z0-9+_-]+$ && -d $P/$a ]]; then
        rm -rf "${P:?}/$a"
    else
        echo "::warning::Not published: $a"
        continue
    fi
    echo "Deleted: $a"
done
