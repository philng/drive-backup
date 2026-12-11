#!/bin/sh
# Install a pinned drive-backup release and the rclone it was tested with, for
# the current user (no root). Safe to rerun: an installed version is left alone.
# drive-backup reads its keys through bws-kit: install that too (README).
#
#   sh install.sh 0.1.0                      # drive-backup 0.1.0 + its pinned rclone
#   sh install.sh 0.1.0 --sha256 <sum>       # also check the release archive
#   sh install.sh 0.1.0 --no-rclone          # you install rclone yourself
#
# Puts drive-backup (and rclone) in $DRIVE_BACKUP_BIN (default ~/.local/bin);
# releases are kept under $DRIVE_BACKUP_HOME (default ~/.local/share/drive-backup).
# Needs curl, tar, unzip, python3 (3.9+) and sha256sum or shasum.
set -eu

RCLONE_VERSION=1.71.2
# From rclone's SHA256SUMS for v1.71.2.
rclone_sum() {
  case $1 in
    linux-amd64) echo ab9fa5877cee91c64fdfd61a27028a458cf618b39259e5c371dc2ec34a12e415 ;;
    linux-arm64) echo e2e2efc7ed143026352d60216ef0d46d3fa4fe9d647eff1bd929e6fea498e6f1 ;;
    osx-amd64) echo 37e50641cd736de296b8aca8149e607b9923b357d79abb902e89c4cdb1fcc790 ;;
    osx-arm64) echo d1cea838b618f9b4f15984748502232684e92ff0b90e3c4c8bd91ac21f4d8695 ;;
    *) return 1 ;;
  esac
}

die() { echo "install.sh: $*" >&2; exit 1; }
version=${1:-}
[ -n "$version" ] || die "usage: sh install.sh <version> [--sha256 <sum>] [--no-rclone]"
version=${version#v}
shift
want_sum="" with_rclone=1
while [ $# -gt 0 ]; do
  case $1 in
    --sha256) want_sum=${2:?--sha256 needs a value}; shift ;;
    --no-rclone) with_rclone=0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

bin=${DRIVE_BACKUP_BIN:-$HOME/.local/bin}
home=${DRIVE_BACKUP_HOME:-$HOME/.local/share/drive-backup}
mkdir -p "$bin" "$home"
for t in curl tar unzip python3; do command -v "$t" >/dev/null || die "$t not found"; done
python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))' || die "python3 3.9 or newer needed"

sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
check() { # file expected-sum
  got=$(sha256 "$1")
  [ "$got" = "$2" ] || die "checksum mismatch for $(basename "$1"): got $got, want $2"
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# --- drive-backup ---
dest="$home/$version"
if [ -x "$dest/drive-backup" ]; then
  echo "drive-backup $version: already installed"
else
  url="https://github.com/philng/drive-backup/releases/download/v$version/drive-backup-$version.tar.gz"
  if [ -n "${DRIVE_BACKUP_ARCHIVE:-}" ]; then # tests: a local archive instead of the release
    cp "$DRIVE_BACKUP_ARCHIVE" "$tmp/kit.tar.gz"
  else
    curl -fsSL -o "$tmp/kit.tar.gz" "$url" || die "download failed: $url"
  fi
  [ -z "$want_sum" ] || check "$tmp/kit.tar.gz" "$want_sum"
  mkdir -p "$tmp/kit" && tar -xzf "$tmp/kit.tar.gz" -C "$tmp/kit"
  [ -x "$tmp/kit/drive-backup-$version/drive-backup" ] || die "unexpected archive layout"
  rm -rf "$dest" && mv "$tmp/kit/drive-backup-$version" "$dest"
  echo "drive-backup $version: installed"
fi
ln -sf "$dest/drive-backup" "$bin/drive-backup"

# --- rclone ---
if [ "$with_rclone" = 1 ]; then
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) target=linux-amd64 ;;
    Linux-aarch64 | Linux-arm64) target=linux-arm64 ;;
    Darwin-x86_64) target=osx-amd64 ;;
    Darwin-arm64) target=osx-arm64 ;;
    *) die "no pinned rclone build for $(uname -s) $(uname -m): rerun with --no-rclone and install rclone yourself" ;;
  esac
  rdest="$home/rclone-$RCLONE_VERSION"
  if [ -x "$rdest/rclone" ]; then
    echo "rclone $RCLONE_VERSION: already installed"
  else
    zip="rclone-v$RCLONE_VERSION-$target.zip"
    curl -fsSL -o "$tmp/$zip" "https://github.com/rclone/rclone/releases/download/v$RCLONE_VERSION/$zip" \
      || die "rclone download failed"
    check "$tmp/$zip" "$(rclone_sum "$target")"
    mkdir -p "$rdest" && unzip -oqj "$tmp/$zip" "rclone-v$RCLONE_VERSION-$target/rclone" -d "$rdest" && chmod 755 "$rdest/rclone"
    echo "rclone $RCLONE_VERSION: installed"
  fi
  ln -sf "$rdest/rclone" "$bin/rclone"
fi
command -v bws-kit >/dev/null || echo "Next: install bws-kit too (README, Install); drive-backup reads its keys through it."

case ":$PATH:" in
  *":$bin:"*) ;;
  *) echo "Add $bin to your PATH (e.g. in ~/.profile): export PATH=\"$bin:\$PATH\"" ;;
esac
"$bin/drive-backup" --version
