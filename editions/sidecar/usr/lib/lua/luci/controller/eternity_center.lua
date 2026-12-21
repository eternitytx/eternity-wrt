module('luci.controller.eternity_center', package.seeall)

local http = require "luci.http"
local json = require "luci.jsonc"
local nixio = require "nixio"
local fs = require "nixio.fs"
local C = dofile "/usr/share/eternity-center/common.lua"

local ISO = "/etc/eternity-isolation.json"
local RATE = 30

local function emit(t, code)
	local obj = http
	http.prepare_content("application/json")
	http.header("Cache-Control", "no-store")
	if code and type(obj) == "table" and obj.status then pcall(obj.status, code, "OK") end
	http.write(json.stringify(t or {}))
end

local function fail(msg, code)
	emit({ error = msg }, code or 400)
end

local function read_iso()
	local raw = fs.readfile(ISO)
	if not raw then return false end
	local ok, t = pcall(json.parse, raw)
	return ok and type(t) == "table" and t.enabled == true
end

local function load_fn(name)
	local p = C.base .. "/" .. name .. ".lua"
	if not fs.access(p) then return nil end
	local ok, fn = pcall(dofile, p)
	if ok and type(fn) == "function" then return fn end
	return nil
end

function index()
 entry({"admin","services","eternity_center"},template("eternity_center"),"网络中心",63).dependent=true
 entry({"admin","services","eternity_center","data"},call("action_data")).leaf=true
 entry({"admin","services","eternity_center","probe"},post("action_probe")).leaf=true
 entry({"admin","services","eternity_center","isolate"},post("action_isolate")).leaf=true
end
function action_data()
	local out = { history = {}, proxy = {}, exits = {}, isolation = false }
	if not C.ensure_run() then return fail("runtime",503) end
	local h = C.load and C.load(C.run .. "/history.json", {}) or {}
	if type(h) == "table" and #h > 0 then out.history = h end
	local p = C.load and C.load(C.run .. "/proxy.json", {}) or {}
	if type(p) == "table" then out.proxy = p end
	local e = C.load and C.load(C.run .. "/exits.json", {}) or {}
	if type(e) == "table" then out.exits = e end
	out.resolvers=C.dns_servers()
 out.isolation = read_iso()
	local fn = load_fn("traffic")
	if fn then local ok, r = pcall(fn); if ok and r ~= nil then out.traffic = r end end
	fn = load_fn("guardian")
	if fn then local ok, r = pcall(fn); if ok and r ~= nil then out.guardian = r end end
	fn = load_fn("domains")
	if fn then
		local ok, r = pcall(fn, http)
		if ok and r ~= nil then out.domains = r;out.dnsStatus = r.status;out.aghPort = r.port end
	end
	emit(out)
end

function action_probe()
 if not C.ensure_run() then return fail("runtime",503) end
 local l=C.lock("gate")
 if not l then return fail("busy",429) end
 local now=os.time()
 local path=C.run.."/probe"
 if fs.access(path) or now-(C.load(path..".last",{}).at or 0)<30 then
  l:close();return fail("busy",429)
 end
 C.write(path..".last",{at=now})
 C.write(path,{at=now})
 l:close()
 emit({ok=true})
end
function action_isolate()
 local v=http.formvalue("enabled")
 if v~="1" and v~="0" then return fail("enabled",400) end
 if not (C.read("/usr/share/passwall-guardian/engine.lua") or ""):find("eternity_isolate",1,true) then return fail("unsupported",409) end
 C.write(ISO,{enabled=v=="1"})
 emit({ok=true})
end
