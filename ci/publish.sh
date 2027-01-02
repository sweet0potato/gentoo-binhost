#!/usr/bin/env bash
# keep only what this builder compiled and signed
set -euo pipefail
P=/var/cache/binpkgs
rm -rf $P/sys-kernel/linux-firmware $P/virtual $P/*/*-bin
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
