#!/usr/bin/env bash
# prune packages; ci/sign.sh signs and indexes them in a separate job
set -euo pipefail
P=/var/cache/binpkgs
mkdir -p "$P"
# eclean-pkg deletes whatever has no ebuild, so every repository must be present
ready=1
for r in gentoo $(cat $(find /etc/portage/repos.conf -type f 2>/dev/null) /dev/null |
    sed -n '/^\[DEFAULT\]/!s/^\[\(.*\)\]/\1/p'); do
    d=$(portageq get_repo_path / "$r" 2>/dev/null) || d=
    if [[ -z $d || -z $(find "$d/" -name '*.ebuild' -print -quit 2>/dev/null) ]]; then
        echo "::warning::Repository $r is missing; old packages kept"
        ready=
    fi
done
if [[ -n $ready ]]; then
    if command -v eclean-pkg >/dev/null ||
        emerge -1 --getbinpkg --buildpkg=n app-portage/gentoolkit; then
        eclean-pkg --changed-deps || echo "::warning::eclean-pkg failed; old packages kept"
    else
        echo "::warning::Could not install gentoolkit; old packages kept"
    fi
fi
rm -rf $P/sys-kernel/linux-firmware $P/sys-kernel/*-sources $P/virtual $P/*/*-bin
for d in $P/*/*/; do
    ls -t "$d"*.gpkg.tar 2>/dev/null | tail -n +3 | xargs -r rm -f || true
done
find $P -mindepth 1 -type d -empty -delete
touch $P/keep    # an empty folder would upload no artifact
