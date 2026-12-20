#!/usr/bin/env bash
set -euo pipefail
root=$PWD
version=25.12.7
target=https://downloads.openwrt.org/releases/$version/targets/x86/64
ib=openwrt-imagebuilder-$version-x86-64.Linux-x86_64
work=$(mktemp -d)
cd "$work"
fetch() {
  curl -fsSL --retry 3 --connect-timeout 15 --max-time 240 "$1" -o "$2"
  echo "$3  $2" | sha256sum -c -
}
fetch "$target/$ib.tar.zst" ib.tar.zst 84464235e60b2da69131508881e353946ec9d4d9c2003cd5bad32094c69e271c
tar --zstd -xf ib.tar.zst
cd "$ib"
cat repositories
sed -i 's/^CONFIG_GRUB_TITLE=.*/CONFIG_GRUB_TITLE="OpenWrt by Eternity"/' .config
mkdir -p packages
pw=https://github.com/Openwrt-Passwall/openwrt-passwall/releases/download/26.12.13-1
fetch "$pw/25.12+_luci-app-passwall-26.12.13-r1.apk" packages/luci-app-passwall-26.12.13-r1.apk 4e499b6b78848e497c1d2d227cfcc08e4d8567843c86046b67246d7c3e0e7290
fetch "$pw/25.12+_luci-i18n-passwall-zh-cn-26.12.13.apk" packages/luci-i18n-passwall-zh-cn-26.12.13.apk ac32f51d4fd00d8faba98fdd80e642e062d8c5b5385c34229a0be2474120b8be
guardian=luci-app-passwall-guardian-0.1.0-r1.apk
fetch "https://github.com/eternitytx/luci-app-passwall-guardian/releases/download/v0.1.0/$guardian" "packages/$guardian" 28283b1ee8c531b5a28ed2702cdf15c9a6c95145117a20c1859d5bb4300174fc
ls keys
cp "$root/keys/passwall.pem" keys/
echo 'https://master.dl.sourceforge.net/project/openwrt-passwall-build/releases/packages-25.12/x86_64/passwall_packages/packages.adb' >> repositories
pkgs="-dnsmasq dnsmasq-full luci-ssl luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn luci-app-passwall luci-i18n-passwall-zh-cn luci-app-passwall-guardian xray-core sing-box geoview kmod-nft-tproxy kmod-nft-socket kmod-nft-nat flock adguardhome luci-app-adguardhome tailscale luci-app-tailscale-community luci-i18n-tailscale-community-zh-cn luci-app-nlbwmon luci-i18n-nlbwmon-zh-cn tcpdump-mini mtr ip-full ethtool"
make image PROFILE=generic ROOTFS_PARTSIZE=1024 PACKAGES="$pkgs" FILES="$root/files" DISABLED_SERVICES="adguardhome tailscale passwall odhcpd" > "$work/build.log" 2>&1 || { grep -Ei 'ERROR:|warning:|no such package|breaks:|required by:' "$work/build.log" | tail -60 || :; tail -20 "$work/build.log"; exit 1; }
cd bin/targets/x86/64
ls -lh
mkdir "$root/out"
cp *squashfs-combined*.img.gz *.manifest "$root/out/"
cd "$root/out"
for pkg in luci-app-adguardhome luci-app-tailscale-community luci-app-passwall luci-app-passwall-guardian adguardhome tailscale xray-core sing-box luci-app-nlbwmon; do grep "^$pkg " *.manifest; done
gzip -t *.img.gz
sha256sum *.img.gz *.manifest > SHA256SUMS
