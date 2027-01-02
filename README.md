# gentoo-binhost

![build](https://github.com/sweet0potato/gentoo-binhost/actions/workflows/build.yml/badge.svg)

GitHub Actions compiles Gentoo packages; GitHub Pages serves them.

## Use

    ./binhost.sh                 # full update
    ./binhost.sh -v cat/name     # build and install a package
    ./binhost.sh status          # follow the latest build

Also: `now`, `cancel`, `log`, `list`, `sync`, `help`.
Builds also run nightly.

## Make your own (amd64, not musl)

Install `git`, `gnupg` and `github-cli`, then:

    git clone https://github.com/sweet0potato/gentoo-binhost
    cd gentoo-binhost
    ./binhost.sh setup my-binhost

Your repo will be **public**, including your package list and
`/etc/portage`. Keep secrets out. The builder's CPU may lack some of
yours (such as `avx_vnni`), so drop those from `CPU_FLAGS_X86`.

## Layout

- `binhost.sh`: everything you run
- `ci/`: what the builder runs
- `config/`: copy of your Portage config (edit `/etc/portage`, not this)

## Limits

Builds stop after 5 hours. Pages sites are limited to about 1 GB.
