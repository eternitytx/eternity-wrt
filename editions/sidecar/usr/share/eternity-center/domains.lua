local n,json=require'nixio',require'luci.jsonc'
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
return function(http)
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
 local out={}
 for i,pair in ipairs(data.top_queried_domains or {}) do
  if i>20 then break end
  local name,count=next(pair)
  if name and tonumber(count) then out[#out+1]={name=name,count=tonumber(count)} end
 end
 return out
end
