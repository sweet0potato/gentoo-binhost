#!/usr/bin/env bash
set -euo pipefail
mkdir -p /run/lock
emerge-webrsync
emaint sync -r gentoo
cp -a config/portage/. /etc/portage/
cp config/world /var/lib/portage/world
eselect profile set "$(cat config/profile)"
read -r MARCH MTUNE < config/flags

# The private key is NOT loaded here: ebuilds run in this container.
# Trust only the public key, so cached packages can be verified.
getuto
G=(gpg --homedir /etc/portage/gnupg --batch --yes)
"${G[@]}" --import binhost.asc
FPR=$(gpg --with-colons --show-keys binhost.asc | awk -F: '/^fpr/ && !n++ {print $10}')
"${G[@]}" --pinentry-mode loopback --passphrase-file /etc/portage/gnupg/pass --lsign-key "$FPR"
"${G[@]}" --check-trustdb

# keep the laptop's own flags (-O, LTO, ...); replace only -march and -mtune
flags() {
    local f
    f=$({ portageq envvar "$1" || true; } | sed -E 's/(^|[[:space:]])-m(arch|tune)=[^[:space:]]+//g')
    echo "${f:--O2 -pipe} -march=$MARCH -mtune=$MTUNE"
}
C=$(flags CFLAGS); CXX_=$(flags CXXFLAGS); FC_=$(flags FCFLAGS); F_=$(flags FFLAGS)
RUST="$(portageq envvar RUSTFLAGS || true) -C target-cpu=$MARCH"

cat >> /etc/portage/make.conf <<EOF

CFLAGS="$C"
CXXFLAGS="$CXX_"
FCFLAGS="$FC_"
FFLAGS="$F_"
RUSTFLAGS="$RUST"
MAKEOPTS="-j$(nproc) -l$(nproc)"
GENTOO_MIRRORS="https://distfiles.gentoo.org"
EMERGE_DEFAULT_OPTS="--buildpkg-exclude 'virtual/* */*-bin sys-kernel/linux-firmware sys-kernel/*-sources'"
FEATURES="\${FEATURES} buildpkg getbinpkg -binpkg-signing -binpkg-request-signature"
BINPKG_FORMAT="gpkg"
EOF

OVERLAYS=$(cat $(find /etc/portage/repos.conf -type f 2>/dev/null) /dev/null |
    sed -n 's/^\[\(.*\)\]/\1/p' | grep -vxE 'DEFAULT|gentoo' || true)
if [[ -n $OVERLAYS ]]; then
    emerge -1n --getbinpkg dev-vcs/git
    for r in $OVERLAYS; do emaint sync -r "$r"; done
fi
