#!/bin/sh
# Build native OpenWrt 25.12.6 APKs using the matching mediatek/filogic SDK.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SDK="${1:-${OPENWRT_SDK:-}}"
[ -n "$SDK" ] && [ -d "$SDK" ] || { echo "Usage: $0 /path/to/openwrt-sdk-25.12.6-mediatek-filogic" >&2; exit 2; }
SDK="$(CDPATH= cd -- "$SDK" && pwd)"

VERSION_FILE="$SDK/include/version.mk"
[ -f "$VERSION_FILE" ] || { echo "Not an OpenWrt SDK: $VERSION_FILE missing" >&2; exit 2; }
grep -q '25\.12' "$VERSION_FILE" || { echo "SDK version is not OpenWrt 25.12.x" >&2; exit 2; }

# Copy only package source trees; do not copy this project's .git or build output.
for pkg in maofan-stun maofan-data luci-app-maofan luci-theme-maofan; do
    rm -rf "$SDK/package/$pkg"
    cp -a "$ROOT/packages/$pkg" "$SDK/package/$pkg"
done

# Enable APK backend and make each local package visible to the SDK config.
make -C "$SDK" defconfig >/dev/null
# Explicitly select the four packages so SDK package targets emit installable APKs.
for pkg in maofan-stun maofan-data luci-app-maofan luci-theme-maofan; do
    if grep -q "^CONFIG_PACKAGE_${pkg}=" "$SDK/.config"; then
        sed -i "s/^CONFIG_PACKAGE_${pkg}=.*/CONFIG_PACKAGE_${pkg}=m/" "$SDK/.config"
    else
        printf 'CONFIG_PACKAGE_%s=m\n' "$pkg" >> "$SDK/.config"
    fi
done
make -C "$SDK" defconfig >/dev/null
if ! grep -q '^CONFIG_TARGET_mediatek_filogic=y$' "$SDK/.config"; then
    echo "This SDK is not configured for the mediatek/filogic target." >&2
    exit 3
fi
if ! grep -q '^CONFIG_USE_APK=y$' "$SDK/.config"; then
    echo "This SDK is not configured for the OpenWrt APK backend (CONFIG_USE_APK=y missing)." >&2
    exit 3
fi
for pkg in maofan-stun maofan-data luci-app-maofan luci-theme-maofan; do
    grep -q "^CONFIG_PACKAGE_${pkg}=m$" "$SDK/.config" || {
        echo "SDK did not select CONFIG_PACKAGE_${pkg}=m" >&2
        exit 3
    }
done

# Build the native target binary first, then the all-architecture LuCI packages.
make -C "$SDK" package/maofan-stun/compile V=s -j"$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
make -C "$SDK" package/maofan-data/compile V=s -j"$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
make -C "$SDK" package/luci-app-maofan/compile V=s -j"$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
make -C "$SDK" package/luci-theme-maofan/compile V=s -j"$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"

OUT="$ROOT/dist-apk"
rm -rf "$OUT"
mkdir -p "$OUT"
for pkg in maofan-stun maofan-data luci-app-maofan luci-theme-maofan; do
    found="$(find "$SDK/bin/packages" -type f -name "$pkg-*.apk" -print -quit)"
    [ -n "$found" ] || { echo "Build output missing: $pkg-*.apk" >&2; exit 4; }
    cp "$found" "$OUT/"
done

# Fail if the package set is incomplete or empty; record reproducibility metadata.
for pkg in maofan-stun maofan-data luci-app-maofan luci-theme-maofan; do
    set -- "$OUT/$pkg-"*.apk
    [ -f "$1" ] && [ -s "$1" ] || { echo "Invalid APK output for $pkg" >&2; exit 5; }
done
(
    cd "$OUT"
    sha256sum ./*.apk > SHA256SUMS.txt
    {
        echo "OpenWrt SDK: 25.12.6"
        echo "Target: mediatek/filogic"
        echo "Package architecture: aarch64_cortex-a53 (maofan-stun); all (LuCI/data)"
        echo "MaoFan package release: 1.1.0-r5"
    } > BUILD-INFO.txt
    zip -q -9 maofan-ru-en-openwrt-25.12.6-mediatek-filogic.zip ./*.apk SHA256SUMS.txt BUILD-INFO.txt
)
echo "APK build complete: $OUT"
ls -lh "$OUT"
