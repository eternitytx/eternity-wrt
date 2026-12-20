// Operate on the Sidecar overlay only. UCI's "dhcp" package also owns DNS.
import { readfile, writefile, rename, unlink, stat, chmod } from 'fs';
const base = ARGV[0] || '';
function read(path) {
 let text = readfile(base + path);
 assert(length(text) > 0, 'Missing ' + path);
 return text;
}
if (trim(read('/etc/eternity-edition')) != 'sidecar') exit(0);
const res = '/www/luci-static/resources/';
const menu = '/usr/share/luci/menu.d/luci-mod-network.json';
const iface = res + 'view/network/interfaces.js';
const net = res + 'network.js';
let routes = json(read(menu));
assert(routes['admin/network/dns'] && stat(base + res + 'view/network/dns.js'), 'Separate DNS view required');
delete routes['admin/network/dhcp'];
let script = read(iface);
function removeBlock(start, end) {
 let left = index(script, start);
 if (left < 0) return;
 let right = index(substr(script, left), end);
 assert(right > 0, 'Unexpected LuCI block ' + start);
 script = substr(script, 0, left) + substr(script, left + right);
}
// Only strip bounded blocks. Do not guess line numbers on newer snapshots.
removeBlock("if(dhcptools.hasDHCPServer()){", "ifc.renderFormOptions(s);");
removeBlock("o=s.option(form.Value,'dhcp_default_duid',", "o.datatype='and(rangelength(6,260),hexstring)';");
script = replace(script, "o.datatype='and(rangelength(6,260),hexstring)';", "");
script = replace(script, "s.tab('dhcp',_('DHCP Server'));", "");
script = replace(script, "'require tools.dhcp as dhcptools';", "");
assert(index(script, 'DHCP Server') < 0 && index(script, 'dhcptools.') < 0 &&
       index(script, 'dhcp_default_duid') < 0 && index(script, "ifc.renderFormOptions(s);") >= 0,
       'Unrecognized LuCI interface view');
let protocols = read(net);
if (index(protocols, 'delete protos.dhcp;') < 0) {
 let anchor = 'delete protos.bonding;';
 assert(index(protocols, anchor) >= 0, 'Unrecognized protocol registry');
 protocols = replace(protocols, anchor, anchor + 'delete protos.dhcp;delete protos.dhcpv6;');
}
function install(path, text) {
 let dest = base + path;
 if (readfile(dest) == text) return;
 assert(writefile(dest + '.sidecar', text) == length(text), 'Cannot stage ' + path);
 assert(chmod(dest + '.sidecar', 0644) && rename(dest + '.sidecar', dest), 'Cannot apply ' + path);
}
const dns = res + 'view/network/dns.js';
let view = read(dns);
// Drop obsolete lease-related hints, keeping all DNS fields and their labels.
for (let hint in [
 'Never forward these matching domains or subdomains; resolve from DHCP or hosts files only.',
 'Local domain suffix appended to DHCP names and hosts file entries.',
 'Hostnames are used to bind a domain name to an IP address. This setting is redundant for hostnames already configured with static leases, but it can be useful to rebind an FQDN.'
]) view = replace(view, ",_('" + hint + "')", "");
install(dns, view);
install(iface, script);
install(net, protocols);
install(menu, sprintf('%J', routes) + '\n');
for (let path in [res + 'view/network/dhcp.js', res + 'view/status/include/40_dhcp.js',
                  res + 'protocol/dhcp.js', res + 'protocol/dhcpv6.js',
                  '/lib/netifd/proto/dhcp.sh', '/lib/netifd/dhcp.script']) {
 if (stat(base + path)) assert(unlink(base + path), 'Cannot remove ' + path);
}
