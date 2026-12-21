#!/usr/bin/env bash
set -euo pipefail
root=$PWD
if [[ ${GITHUB_EVENT_NAME:-} == schedule ]]; then CHANNEL=stable; fi
case "${CHANNEL:-snapshot}" in
  snapshot)
    target=https://downloads.openwrt.org/snapshots/targets/x86/64
    ib=openwrt-imagebuilder-x86-64.Linux-x86_64
    digest=9142bccdfc1d93769f01c75a3cf2322bc37728912985899795dd88823726ce50
    kernel=6.18.68
    ;;
  stable)
    version=25.12.7
    target=https://downloads.openwrt.org/releases/$version/targets/x86/64
    ib=openwrt-imagebuilder-$version-x86-64.Linux-x86_64
    digest=84464235e60b2da69131508881e353946ec9d4d9c2003cd5bad32094c69e271c
    kernel=6.12.122
    ;;
  *) exit 2 ;;
esac
work=$(mktemp -d)
cd "$work"
fetch() {
  curl -fsSL --retry 3 --connect-timeout 15 --max-time 240 "$1" -o "$2"
  echo "$3  $2" | sha256sum -c -
}
fetch "$target/$ib.tar.zst" ib.tar.zst "$digest"
tar --zstd -xf ib.tar.zst
cd "$ib"
cat repositories
sed -i 's/^CONFIG_GRUB_TITLE=.*/CONFIG_GRUB_TITLE="OpenWrt by Eternity"/' .config
mkdir -p packages
pw=https://github.com/Openwrt-Passwall/openwrt-passwall/releases/download/26.12.13-1
fetch "$pw/25.12+_luci-app-passwall-26.12.13-r1.apk" packages/luci-app-passwall-26.12.13-r1.apk 4e499b6b78848e497c1d2d227cfcc08e4d8567843c86046b67246d7c3e0e7290
fetch "$pw/25.12+_luci-i18n-passwall-zh-cn-26.12.13.apk" packages/luci-i18n-passwall-zh-cn-26.12.13.apk ac32f51d4fd00d8faba98fdd80e642e062d8c5b5385c34229a0be2474120b8be
guardian_package() {
  local edition=$1 revision src="$work/guardian-$1"
  case "$edition" in
    full) revision=9187cf4ff3fe68e3b1adce4d6c2e7c1fab4fa543 ;;
    sidecar) revision=ef15a80fdadd6fea29b896aca3f555838c8fb45e ;;
    *) return 2 ;;
  esac
git init -q "$src"
git -C "$src" fetch --depth=1 https://github.com/eternitytx/luci-app-passwall-guardian.git "$revision"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$revision"
docker run --rm -v "$src:/src" -w /src alpine:3.23 sh -ec '
  apk add --no-cache python3 lua5.1
  lua5.1 tests/core.lua
  chown -R 0:0 root
  python3 tools/package.py apk
  apk verify --allow-untrusted dist/*.apk'
  cp "$src/dist/luci-app-passwall-guardian-$guardian_version.apk" packages/
}
argon=https://github.com/jerrykuku/luci-theme-argon/releases/download/v3.2.2
fetch "$argon/luci-theme-argon-3.2.2-r1.apk" packages/luci-theme-argon-3.2.2-r1.apk acd55dc750842c408e707972c5bf5d7680122898f1a03028eecd95f169478dbc
fetch "$argon/luci-app-argon-config-3.2.2-r1.apk" packages/luci-app-argon-config-3.2.2-r1.apk 2a3a2274c4c48b34b5d0df086fe3dd76a8b924f56eec92da8f3686c803ae5bc5
fetch "$argon/luci-i18n-argon-config-zh-cn-3.2.2-r1.apk" packages/luci-i18n-argon-config-zh-cn-3.2.2-r1.apk e03a1581dfd4e8f8a73db4f7eb1c5a322e38fef356efadbb043409b49b638053
ls keys
cp "$root/keys/passwall.pem" keys/
echo 'https://master.dl.sourceforge.net/project/openwrt-passwall-build/releases/packages-25.12/x86_64/passwall_packages/packages.adb' >> repositories
pkgs="-dnsmasq dnsmasq-full luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn luci-app-passwall luci-i18n-passwall-zh-cn luci-app-passwall-guardian luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn wget-ssl xray-core sing-box geoview kmod-nft-tproxy kmod-nft-socket kmod-nft-nat flock adguardhome luci-app-adguardhome tailscale luci-app-tailscale-community luci-i18n-tailscale-community-zh-cn luci-app-nlbwmon luci-i18n-nlbwmon-zh-cn tcpdump-mini mtr ip-full ethtool"
source "$root/scripts/editions.sh"
case "${EDITION:-both}" in
 both) editions="sidecar full" ;;
 full|sidecar) editions="$EDITION" ;;
 *) exit 2 ;;
esac
for edition in $editions; do
  echo "Building $edition"
  guardian_version=0.4.1-r1
  if [[ $edition == sidecar ]]; then guardian_version=0.4.2-r2; fi
  guardian_package "$edition"
  files="$work/files-$edition"
  cp -a "$root/files" "$files"
  if [[ $edition == sidecar ]]; then cp -a "$root/editions/sidecar/." "$files/"; fi
  echo "$edition" > "$files/etc/eternity-edition"
  echo "OpenWrt by Eternity · $edition" >> "$files/etc/banner"
  extra=$(edition_packages "$edition")
  log="$work/$edition.log"
  make image PROFILE=generic ROOTFS_PARTSIZE=1024 PACKAGES="$pkgs $extra" FILES="$files" DISABLED_SERVICES="adguardhome tailscale passwall odhcpd" > "$log" 2>&1 || {
    grep -Ei 'ERROR:|warning:|no such package|breaks:|required by:' "$log" | tail -60 || :
    tail -20 "$log"
    exit 1
  }
  out="$root/out/$edition"
  mkdir -p "$out"
  cp bin/targets/x86/64/*squashfs-combined*.img.gz bin/targets/x86/64/*.manifest "$out/"
  (
    cd "$out"
    check_edition "$edition" *.manifest
    if [[ $edition == sidecar ]]; then
      grep '^qemu-ga - ' *.manifest || { echo "Missing qemu-ga ($edition)"; exit 1; }
    fi
    grep -F "luci-app-passwall-guardian - $guardian_version" *.manifest
    grep -F "kernel - $kernel" *.manifest
    gzip -t *.img.gz
    for f in *.img.gz *.manifest; do mv "$f" "eternity-$edition-$f"; done
    sha256sum *.img.gz *.manifest > SHA256SUMS
  )
  rm "packages/luci-app-passwall-guardian-$guardian_version.apk"
done
