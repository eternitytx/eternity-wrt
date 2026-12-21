local M=dofile("proxy.lua")
local t=os.time{year=2026,month=12,day=20,hour=13,min=0}
local addr="192.168.32.101"
local function row(n,m,port)
 return "ipv4 2 tcp 6 100 ESTABLISHED src="..addr.." dst=198.51.100.2 sport=45215 dport=443 packets=5 bytes="..n.." src=192.168.32.20 dst="..addr.." sport="..(port or 1041).." dport=45215 packets=5 bytes="..m.." [ASSURED] mark=0 use=1"
end
local function check(prev,ts,n,m,d,mo)
 local lines={row(n,m),row(9000,8000,443)}
 local i=0
 local s=M.sample(prev,1041,ts,function()i=i+1;return lines[i] end)
 local dev=assert(s.devices[addr])
 assert(dev.day==d and dev.month==mo,tostring(dev.day).."/"..tostring(dev.month))
 assert(dev.active==1)
 return s
end
local a=check(nil,t,50,50,0,0)
a=check(a,t+60,100,100,100,100)
a=check(a,t+120,20,10,130,130)
a=check(a,t+86400,20,10,0,130)
a=check(a,t+86400*15,20,10,0,0)
print("proxy fixture OK")
local fn=dofile('isolate.lua')
local a,b={id='a'},{id='b'}
local s={samples={a={-1,-1,-1},b={-1,1,-1}}}
assert(#fn({a,b},s)==1 and fn({a,b},s)[1]==b and #fn({a},s)==1)
s.samples.a[4]=100
assert(#fn({a,b},s)==2)
local region=dofile('region.lua')
local path=os.tmpname()
local file=assert(io.open(path,'w'))
file:write('223.5.0.0/16\n1.1.1.0/24\n223.5.5.0/24\n')
file:close()
local test=region(path)
os.remove(path)
assert(test('223.5.5.5')=='cn' and test('8.8.8.8')=='outside' and test('198.18.1.1')=='unknown')
-- No live lookups in the identity tests.
io.popen=function(cmd)
 local raw=cmd:find("ipwho.is",1,true) and '{"success":true,"connection":{"asn":100,"isp":"Example Cloud"}}' or cmd:find("v4.ident",1,true) and '8.8.8.8' or cmd:find("v6.ident",1,true) and '2606:4700:4700::1111' or 'Name: whoami.akamai.net\nAddress: 1.1.1.1'
 return {read=function()return raw end,close=function()end}
end
local rows,ip=dofile('identity.lua')(1070)
assert(#rows==4 and rows[1].asn=="AS100" and rows[4].family==6 and rows[4].ip~="" and ip=="1.1.1.1")
print('isolation, recovery, region and exit fixtures OK')
