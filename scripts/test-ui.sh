#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
node --check files/www/luci-static/eternity/shell.js
node --check files/www/luci-static/eternity/metrics.js
sh -n files/etc/uci-defaults/99-zz-eternity-metrics
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R files/www "$stage/"
repo=$PWD
cd "$stage"
mkdir -p usr/share/ucode/luci/template/themes/bootstrap www/luci-static/resources/view/status/include
header=usr/share/ucode/luci/template/themes/bootstrap/header.ut
page=www/luci-static/resources/view/status/include/10_system.js
guardian=www/luci-static/resources/guardian.js
printf '<head>\n</head>\n' > "$header"
echo "const s='data-tab='; const t=b.dataset.tab;" > "$guardian"
sed -e 's|=/usr/|=usr/|g;s|=/www/|=www/|g;s/sed -i /sed -i.bak /g' "$repo/files/etc/uci-defaults/99-zz-eternity-brand" > setup
for expr in "boardinfo.release.description+' / '" "boardinfo.release.description + ' / '" '"ETERNITY Wrt · " + boardinfo.release.description *+" / "'; do
 echo "const boardinfo={model:'QEMU',release:{description:'OpenWrt 25.12.7'}};const fields=[boardinfo.model,$expr+'LuCI'];" > "$page"
 sh setup
 sh setup
 echo 'if(fields[1]!=="OpenWrt by Eternity · OpenWrt 25.12.7 / LuCI")throw Error(fields[1]);' >> "$page"
 node "$page"
done
test "$(grep -c 'eternity/shell.js' "$header")" -eq 1
grep -q 'data-guardian-tab=.*dataset.guardianTab' "$guardian"
