# shellcheck shell=bash
# DNS and both physical and virtual NIC support are common to both images.
nic_packages="kmod-r8169 r8169-firmware kmod-e1000 kmod-e1000e kmod-igb kmod-ixgbe"
edition_packages() {
  case "$1" in
    full) echo "$nic_packages luci-ssl ppp ppp-mod-pppoe luci-proto-ppp odhcp6c odhcpd-ipv6only" ;;
    sidecar)
      # luci-light (pulled by luci-ssl) depends on luci-proto-ppp.
      echo "$nic_packages qemu-ga -ppp -ppp-mod-pppoe -kmod-ppp -kmod-pppoe -kmod-pppox -luci-proto-ppp -odhcpd-ipv6only -odhcp6c -kmod-drm-i915 -i915-firmware-dmc luci-app-firewall luci-mod-admin-full -luci-proto-ipv6 -kmod-amazon-ena -kmod-amd-xgbe -kmod-bnx2 -bnx2-firmware -kmod-forcedeth -kmod-tg3 kmod-igc luci-theme-bootstrap rpcd-mod-rrdns uhttpd uhttpd-mod-ubus libustream-mbedtls px5g-mbedtls luci-app-package-manager"
      ;;
    *) return 2 ;;
  esac
}
check_edition() {
  local edition=$1 manifest=$2 pkg
  for pkg in $nic_packages luci-app-adguardhome luci-app-tailscale-community luci-app-passwall luci-app-passwall-guardian luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn wget-ssl adguardhome tailscale xray-core sing-box luci-app-nlbwmon dnsmasq-full uhttpd px5g-mbedtls kmod-nft-tproxy; do
    grep -q "^$pkg " "$manifest" || { echo "Missing $pkg ($edition)"; return 1; }
  done
  if [[ $edition == sidecar ]]; then
    grep -q '^kmod-igc ' "$manifest" || return 1
    if grep -E '^(luci-proto-ipv6|kmod-amazon-ena|kmod-amd-xgbe|kmod-bnx2|bnx2-firmware|kmod-forcedeth|kmod-tg3|ppp|ppp-mod-.*|kmod-ppp[^ ]*|luci-proto-ppp|odhcpd[^ ]*|odhcp6c|kmod-drm-i915) ' "$manifest"; then return 1; fi
  else
    for pkg in ppp ppp-mod-pppoe luci-proto-ppp odhcpd-ipv6only odhcp6c; do
      grep -q "^$pkg " "$manifest" || return 1
    done
  fi
}
