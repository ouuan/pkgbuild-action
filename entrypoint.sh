#!/bin/bash

set -eo pipefail

path="$1"
archive="$2"
updpkgsums="$3"

if [[ ! -d "$path" ]]; then
    echo "::error ::Invalid path: [$path]"
    exit 1
fi

outputwarning() {
    local warnings="$1"
    if [[ -n "$warnings" ]]; then
        warnings="${warnings//'%'/'%25'}"
        warnings="${warnings//$'\n'/'%0A'}"
        warnings="${warnings//$'\r'/'%0D'}"
        echo "::warning::$warnings"
    fi
}

if [[ -n "$archive" ]]; then
    echo "::group::Use archive on $archive"
    echo "Server = https://archive.archlinux.org/repos/$archive/\$repo/os/\$arch" | sudo tee /etc/pacman.d/mirrorlist
    sudo pacman --noconfirm -Syyuu
    echo "::endgroup::"
fi

abspath="$(realpath "$path")"

export HOME=/home/build
echo "::group::Move files to $HOME"
cd "$HOME"
cp -r "$abspath" .
cd "$(basename "$abspath")"
echo "::endgroup::"

if [[ "$updpkgsums" == true ]]; then
    echo "::group::Update checksums"
    sudo pacman --noconfirm -S --needed pacman-contrib
    updpkgsums
    sudo cp PKGBUILD "$abspath"
    sudo pacman --noconfirm -Rns pacman-contrib
    echo "::endgroup::"
fi

echo "::group::Source PKGBUILD"
source PKGBUILD
echo "::endgroup::"

echo "::group::Install depends"
paru --noconfirm -Syu --removemake --needed "${depends[@]}" "${makedepends[@]}"
echo "::endgroup::"

echo "::group::Remove paru"
sudo pacman --noconfirm -Rns paru || true
echo "::endgroup::"

echo "::group::List all installed packages"
pacman -Q
echo "::endgroup::"

echo "::group::Make package"
logfile=$(mktemp)
makepkg --noconfirm -s 2>&1 | tee "$logfile"
warn="$(grep WARNING "$logfile" || true)"
outputwarning "$warn"
echo "::endgroup::"

echo "::group::Show package info"
source /etc/makepkg.conf # get PKGEXT
files=("${pkgname}-"*"${PKGEXT}")
pkgfile="${files[0]}"
echo "pkgfile=${pkgfile}" | sudo tee -a "$GITHUB_OUTPUT"
pacman -Qip "${pkgfile}"
pacman -Qlp "${pkgfile}"
echo "::endgroup::"

echo "::group::Install namcap"
sudo pacman --noconfirm -S --needed namcap
echo "::endgroup::"

echo "::group::Run namcap checks"
outputwarning "$(namcap PKGBUILD)"
outputwarning "$(namcap "${pkgfile}")"
echo "::endgroup::"

sudo mv "$pkgfile" /github/workspace

echo "::group::Generate .SRCINFO"
makepkg --printsrcinfo > .SRCINFO
sudo mv .SRCINFO "$abspath"
echo "::endgroup::"
