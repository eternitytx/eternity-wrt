// Sidecar-only changes. Keep LuCI network libraries, DNS, VLANs and native IPv6.
import { readfile, writefile, rename, unlink, stat, chmod, lsdir } from 'fs';
const root = ARGV[0] || '';
if (trim(readfile(root + '/etc/eternity-edition')) != 'sidecar') exit(0);
const menu = root + '/usr/share/luci/menu.d/luci-mod-';
const view = root + '/www/luci-static/resources/view/';
const changes = {
 network: ['admin/network/wireless'],
 status: ['admin/status/channel_analysis', 'admin/status/realtime/wireless'],
 system: ['admin/system/leds']
};
let staged = [];
for (let mod, keys in changes) {
 let dest = menu + mod + '.json';
 let raw = readfile(dest), routes = json(raw);
 assert(type(routes) == 'object' && length(routes) > 1, 'Invalid menu ' + mod);
 for (let key in keys) delete routes[key];
 let text = sprintf('%J', routes) + '\n';
 if (raw == text) continue;
 assert(writefile(dest + '.trim', text) == length(text) && chmod(dest + '.trim', 0644), dest);
 push(staged, dest);
}
for (let dest in staged) assert(rename(dest + '.trim', dest), dest);
function remove(path) {
 if (stat(path)) assert(unlink(path), path);
}
for (let name in ['network/wireless.js', 'status/wireless.js', 'status/channel_analysis.js',
 'status/include/60_wifi.js', 'status/include/50_dsl.js', 'status/css/dsl.css', 'system/leds.js'])
 remove(view + name);
for (let file in (lsdir(view + 'system/led-trigger') || []))
 if (match(file, /\.js$/)) remove(view + 'system/led-trigger/' + file);
