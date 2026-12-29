#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE_URL="https://dl.istoreos.com/iStoreOS/ib/armsr"
IB_NAME="istoreos-imagebuilder-armsr-armv8.Linux-x86_64.tar.zst"
ROOTFS_NAME="istoreos-armsr-armv8-generic-targz-rootfs.tar.gz"

cd "$ROOT"

# 1. Verify upstream checksums match the pinned ones in this repo
curl -fsSL "$BASE_URL/sha256sums" -o sha256sums.upstream
diff -u sha256sums sha256sums.upstream

# 2. Download ImageBuilder and verify integrity
curl -fsSL "$BASE_URL/$IB_NAME" -o "$IB_NAME"
sha256sum -c --ignore-missing sha256sums

# 3. Extract
rm -rf ib
mkdir -p ib
tar --zstd -xf "$IB_NAME" -C ib --strip-components=1

# Official ImageBuilder ships with squashfs only; enable targz rootfs output
sed -i 's/^# CONFIG_TARGET_ROOTFS_TARGZ is not set$/CONFIG_TARGET_ROOTFS_TARGZ=y/' ib/.config
grep -q '^CONFIG_TARGET_ROOTFS_TARGZ=y$' ib/.config
mkdir -p ib/tmp

# Official tarball has no 'repositories' file and no packages/packages.adb.
# Prebuild package index so make package_reload skips package_index (which fails
# on the missing ib/repositories). Online feeds still come from rootfs repositories.d/*.list.
touch ib/repositories
(cd ib/packages && "$ROOT/ib/staging_dir/host/bin/apk" mkndx \
  --allow-untrusted --output packages.adb *.apk)
touch ib/packages/packages.adb

# 4. Assemble packages list
PKGS="$(tr '\n' ' ' < packages.txt)"

# 5. Build rootfs with injected files
(cd ib && make image PACKAGES="$PKGS" FILES="$ROOT/files" ROOTFS_FILESYSTEM=targz)

# 6. Place rootfs.tar.gz in build context root
cp "ib/bin/targets/armsr/armv8/$ROOTFS_NAME" "$ROOT/rootfs.tar.gz"
ls -lh "$ROOT/rootfs.tar.gz"
