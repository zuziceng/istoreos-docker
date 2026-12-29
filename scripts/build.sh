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

# Official tarball ships neither 'repositories' nor a signed packages.adb.
# CONFIG_SIGNATURE_CHECK=y requires packages.adb to be signed with the local
# build key, so let the official Makefile generate it (with empty repositories)
# before switching repositories to the online feeds.
touch ib/repositories
(cd ib && make -s _check_keys && make -s package_index)
grep -q '^CONFIG_SIGNATURE_CHECK=y$' ib/.config

# Build-side feeds: OpenWrt upstream + iStoreOS store feeds.
# Use downloads.openwrt.org on GitHub runners (cernet education mirror drops
# connections from US runners: wget error 4 / unexpected EOF). The running
# container keeps mirrors.cernet.edu.cn in /etc/apk/repositories.d/distfeeds.list.
cat > ib/repositories <<'REPOS'
https://istore.istoreos.com/repo-apk/all/nas_luci/packages.adb
https://istore.istoreos.com/repo-apk/all/store/packages.adb
https://istore.istoreos.com/repo-apk/all/linkease-noarch/packages.adb
https://istore.istoreos.com/repo-apk/all/meta/packages.adb
https://istore.istoreos.com/repo-apk/all/compat/packages.adb
https://istore.istoreos.com/repo-apk/aarch64_generic/nas/packages.adb
https://istore.istoreos.com/repo-apk/aarch64_generic/linkease-bin/packages.adb
https://downloads.openwrt.org/releases/25.12.7/targets/armsr/armv8/packages/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/base/packages.adb
https://downloads.openwrt.org/releases/25.12.7/targets/armsr/armv8/kmods/6.12.122-1-a239bdf48854e0057928df5473b82f3c/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/luci/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/packages/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/routing/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/telephony/packages.adb
https://downloads.openwrt.org/releases/25.12.7/packages/aarch64_generic/video/packages.adb
REPOS

# 4. Assemble packages list
PKGS="$(tr '\n' ' ' < packages.txt)"

# 5. Build rootfs with injected files
(cd ib && make image PACKAGES="$PKGS" FILES="$ROOT/files" ROOTFS_FILESYSTEM=targz)

# 6. Place rootfs.tar.gz in build context root
cp "ib/bin/targets/armsr/armv8/$ROOTFS_NAME" "$ROOT/rootfs.tar.gz"
ls -lh "$ROOT/rootfs.tar.gz"
