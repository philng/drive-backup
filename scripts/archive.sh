#!/bin/sh
# Build the release archive: dist/drive-backup-<version>.tar.gz and its .sha256.
# The version is the one in drive-backup itself; a tag must match it (release.yml).
set -eu
cd "$(dirname "$0")/.."
version=$(python3 -I drive-backup --version | cut -d' ' -f2)
name="drive-backup-$version"
rm -rf dist && mkdir -p "dist/$name"
cp drive-backup install.sh README.md PRIVACY.md recovery-keys.json "dist/$name/"
# Same bytes for the same inputs: fixed order, owner and times.
tar -C dist --sort=name --owner=0 --group=0 --numeric-owner --mtime='2000-01-01 00:00Z' -cf - "$name" | gzip -n > "dist/$name.tar.gz"
rm -rf "dist/$name"
(cd dist && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256")
echo "dist/$name.tar.gz"
