#!/usr/bin/env lua
-- Procd worker. All samples stay in RAM.
local nixio = require "nixio"
local D = "/usr/share/eternity-center/"
local common = dofile(D .. "common.lua")
local proxy, quality = dofile(D .. "proxy.lua"), dofile(D .. "quality.lua")
local identity = dofile(D .. "identity.lua")
local RUN = common.run

local function logerr(scope)

    local list = common.load(RUN .. "/errors.json", {})
    list[#list + 1] = {at = os.time(), scope = scope, err = "failed"}
    while #list > 50 do table.remove(list, 1) end
    common.write(RUN .. "/errors.json", list)

end
assert(common.ensure_run())
local classify=dofile(D.."region.lua")("/usr/share/passwall/rules/chnroute")
local attribute=dofile(D.."attribution.lua")
local proxy_prev, was_proxy, was_quality, previous
local saved=common.load(RUN.."/proxy.json",{})
if saved.day and saved.month then proxy_prev=saved end
local daily=common.load(RUN.."/daily.json",{})
local function aggregate(config)
 local n=attribute(common,config)
 local id=n and n.id
 if daily.day~=proxy_prev.day then
  daily={day=proxy_prev.day,nodes={},areas={cn=0,outside=0,unknown=0}}
 end
 local inc=proxy_prev.increments or {}
 local total=0
 for k,v in pairs(inc) do daily.areas[k]=daily.areas[k]+v;total=total+v end
 local key=id and previous==id and id or "_unknown"
 previous=id
 local row=daily.nodes[key] or {name=key=="_unknown" and "未归属" or n.name,bytes=0}
 row.bytes=row.bytes+total
 daily.nodes[key]=row
 common.write(RUN.."/daily.json",daily)
end
local t_proxy, t_quality = 0, -1
while true do
    assert(common.ensure_run())
    local now = os.time()
    local port = common.socks_port()
    local err = select(2, pcall(function()
        if now - t_proxy >= 20 or not was_proxy then
            local redir
            local config=common.load("/tmp/etc/passwall/acl/default/global.json",{})
            for _,v in ipairs(config.inbounds or {}) do
             if v.type=="redirect" or v.protocol=="dokodemo-door" and (v.settings or {}).followRedirect then redir=tonumber(v.listen_port or v.port);break end
            end
            proxy_prev = proxy.sample(proxy_prev, redir, now,nil,classify)
            aggregate(config)
            common.write(RUN .. "/proxy.json", {devices = proxy_prev.devices, status = proxy_prev.status,daily=daily,day=proxy_prev.day,month=proxy_prev.month})
            t_proxy, was_proxy = now, true
        end
    end))
    if err then logerr("proxy", err) end
    err = select(2, pcall(function()
        if now - t_quality >= 300 or not was_quality then
            t_quality, was_quality = now, true
            local before=common.load("/tmp/passwall-guardian/state",{}).node
            local p = quality.run(port)
            if before and before==common.load("/tmp/passwall-guardian/state",{}).node then p.node=before end

            local hist = common.load(RUN .. "/history.json", {})
            hist[#hist + 1] = p
            local keep, n = {}, 0
            for i = #hist, 1, -1 do
                if now - (tonumber(hist[i].at) or 0) <= 86400 and n < 288 then
                    table.insert(keep, 1, hist[i])
                    n = n + 1
                end
            end
            common.write(RUN .. "/history.json", keep)

        end
        if os.remove(RUN.."/probe") then
            local r,resolver = identity(port)
            local exits = common.load(RUN .. "/exits.json", {})
            exits[#exits + 1] = {at = os.time(), rows = r,resolver=resolver}
            while #exits > 24 do table.remove(exits, 1) end
            common.write(RUN .. "/exits.json", exits)

        end
    end))
    if err then logerr("quality", err) end
    nixio.nanosleep(3)
end
