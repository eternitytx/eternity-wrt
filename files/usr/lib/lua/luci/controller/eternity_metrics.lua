module('luci.controller.eternity_metrics',package.seeall)
local http=require'luci.http'
local json=require'luci.jsonc'
local n=require'nixio'

function index()
 entry({'admin','status','etmetrics'},call('read_metrics')).leaf=true
end

local function history()
 local R=dofile('/usr/share/passwall-guardian/runtime.lua')
 local s=R.state()
 local cfg=R.settings()
 if not s or not cfg.enabled or s.sampleTargets~=cfg.targets then return {nodes={}} end
 local requested=http.formvalue('id')
 local id,points,options=s.node,{},{}
 local inv=R.inventory(cfg,s)
 for _,v in ipairs(inv.nodes) do
  if requested==v.id then id=requested end
  options[#options+1]={id=v.id,name=v.name,source=v.provider}
 end
 for _,point in ipairs((s.history or {})[id] or {}) do
  points[#points+1]={at=point[1],score=point[2],main=point[3]==1}
 end
 return {nodes=options,active=inv.active and inv.active.id,id=id,points=points}
end

-- Only contact the configured local HTTP listener. Never use a request Host,
-- forward the LuCI cookie, persist session data or return query/client lists.
local function listener()
 local f=io.open('/etc/adguardhome/adguardhome.yaml')
 if not f then return end
 local inhttp,ip,port
 for line in f:lines() do
  if line:match('^%S') then inhttp=line:match('^http:') end
  if inhttp then
   ip,port=line:match('^  address: (%d+%.%d+%.%d+%.%d+):(%d+)%s*$')
   if ip then break end
  end
 end
 f:close()
 if ip=='0.0.0.0' then ip='127.0.0.1' end
 for _,a in ipairs(n.getifaddrs()) do
  if a.family=='inet' and a.addr==ip and port and tonumber(port)<=65535 then return ip,tonumber(port) end
 end
end

local function stats()
 local ip,port=listener()
 if not ip then return {status='offline'} end
 local key=http.getcookie('agh_session')
 if not key or #key>128 or not key:match('^%x+$') then return {status='login',port=port} end
 local sock=n.socket('inet','stream')
 sock:setopt('socket','rcvtimeo',2)
 sock:setopt('socket','sndtimeo',2)
 if not sock:connect(ip,port) then sock:close();return {status='offline'} end
 local req='GET /control/stats HTTP/1.0\r\nHost: '..ip..':'..port..'\r\nCookie: agh_session='..key..'\r\nConnection: close\r\n\r\n'
 if sock:send(req)~=#req then sock:close();return {status='offline'} end
 local bufs,total={},0
 while total<1048576 do
  local b=sock:recv(8192)
  if not b or b=='' then break end
  bufs[#bufs+1]=b;total=total+#b
 end
 sock:close()
 local raw=table.concat(bufs)
 local code=raw:match('^HTTP/%d%.%d (%d%d%d)')
 if code=='401' or code=='403' or code=='302' then return {status='login',port=port} end
 if code~='200' then return {status='offline'} end
 local data=json.parse(raw:match('\r\n\r\n(.*)$') or '')
 if not data or not data.num_dns_queries or not data.num_blocked_filtering then return {status='offline'} end
 return {status='ok',total=data.num_dns_queries,blocked=data.num_blocked_filtering,
  units=data.time_units,bins=data.blocked_filtering or {},port=port}
end

function read_metrics()
 local kind=http.formvalue('kind')
 local ok,data=pcall(kind=='history' and history or stats)
 http.header('Cache-Control','private, no-store')
 http.prepare_content('application/json')
 http.write(json.stringify(ok and data or {status='offline'}))
end
