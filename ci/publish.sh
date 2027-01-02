#!/usr/bin/env bash
# keep only what this builder compiled and signed
set -euo pipefail
P=/var/cache/binpkgs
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
find $P -name '*.gpkg.tar' | while read -r f; do
    tar -xOf "$f" --wildcards '*/Manifest' |
        gpg --homedir /root/sign --verify >/dev/null 2>&1 || rm -f "$f"
done
for d in $P/*/*/; do
    ls -t "$d"*.gpkg.tar 2>/dev/null | tail -n +3 | xargs -r rm -f || true
done
find $P -mindepth 1 -type d -empty -delete
rm -f $P/Packages*
emaint binhost --fix
[[ -f $P/Packages ]] || printf 'PACKAGES: 0\nVERSION: 0\n\n' > $P/Packages
echo "::notice::Published size: $(du -sh $P | cut -f1)"
