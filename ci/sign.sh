#!/usr/bin/env bash
# sign and index packages in a clean container where no ebuild has run
set -euo pipefail
P=${BINPKGS:-/var/cache/binpkgs}
mkdir -p /run/lock
emerge-webrsync
eselect profile set "$(cat config/profile)"

mkdir -m 700 /root/sign
echo "$KEY" | gpg --homedir /root/sign --batch --import
unset KEY
FPR=$(gpg --homedir /root/sign --list-secret-keys --with-colons | awk -F: '/^fpr/ && !n++ {print $10}')
getuto
G=(gpg --homedir /etc/portage/gnupg --batch --yes)
gpg --homedir /root/sign --export "$FPR" | "${G[@]}" --import
"${G[@]}" --pinentry-mode loopback --passphrase-file /etc/portage/gnupg/pass --lsign-key "$FPR"
"${G[@]}" --check-trustdb

export PKGDIR=$P BINPKG_FORMAT=gpkg
export BINPKG_GPG_SIGNING_GPG_HOME=/root/sign BINPKG_GPG_SIGNING_KEY=$FPR
SIGN=$(command -v gpkg-sign || find /usr/lib/portage -name gpkg-sign -print -quit)
[[ -n $SIGN ]] || { echo "::error::gpkg-sign not found"; exit 1; }

# fail the job on any error, so the last good site stays published
find "$P" -name '*.gpkg.tar' -print0 | while IFS= read -r -d '' f; do
    "$SIGN" --allow-unsigned --skip-signed "$f"
done
rm -f "$P"/Packages*
emaint binhost --fix
[[ -f $P/Packages ]] || printf 'PACKAGES: 0\nVERSION: 0\n\n' > "$P/Packages"
echo "::notice::Published size: $(du -sh "$P" | cut -f1)"
