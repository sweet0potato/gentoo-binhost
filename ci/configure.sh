#!/usr/bin/env bash
set -euo pipefail
mkdir -p /run/lock
emerge-webrsync
emaint sync -r gentoo
cp -a config/portage/. /etc/portage/
cp config/world /var/lib/portage/world
eselect profile set "$(cat config/profile)"
read -r MARCH MTUNE < config/flags

mkdir -m 700 /root/sign
echo "$KEY" | gpg --homedir /root/sign --batch --import
FPR=$(gpg --homedir /root/sign --list-secret-keys --with-colons | awk -F: '/^fpr/ && !n++ {print $10}')
getuto
G=(gpg --homedir /etc/portage/gnupg --batch --yes)
gpg --homedir /root/sign --export "$FPR" | "${G[@]}" --import
"${G[@]}" --pinentry-mode loopback --passphrase-file /etc/portage/gnupg/pass --lsign-key "$FPR"
"${G[@]}" --check-trustdb

cat >> /etc/portage/make.conf <<EOF

COMMON_FLAGS="-O2 -pipe -march=$MARCH -mtune=$MTUNE"
CFLAGS="\${COMMON_FLAGS}"
CXXFLAGS="\${COMMON_FLAGS}"
FCFLAGS="\${COMMON_FLAGS}"
FFLAGS="\${COMMON_FLAGS}"
RUSTFLAGS="-C target-cpu=$MARCH"
MAKEOPTS="-j$(nproc) -l$(nproc)"
GENTOO_MIRRORS="https://distfiles.gentoo.org"
EMERGE_DEFAULT_OPTS="--buildpkg-exclude 'virtual/* */*-bin sys-kernel/linux-firmware sys-kernel/*-sources'"
FEATURES="\${FEATURES} buildpkg binpkg-signing getbinpkg"
BINPKG_FORMAT="gpkg"
BINPKG_GPG_SIGNING_GPG_HOME="/root/sign"
BINPKG_GPG_SIGNING_KEY="$FPR"
EOF

OVERLAYS=$(cat $(find /etc/portage/repos.conf -type f 2>/dev/null) /dev/null |
    sed -n 's/^\[\(.*\)\]/\1/p' | grep -vxE 'DEFAULT|gentoo' || true)
if [[ -n $OVERLAYS ]]; then
    emerge -1n --getbinpkg dev-vcs/git
    for r in $OVERLAYS; do emaint sync -r "$r"; done
fi
