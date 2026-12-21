-- Shared runtime helpers for Eternity Center. Lua 5.1 / LuCI.
local n = require "nixio"
local fs = require "nixio.fs"
local json = require "luci.jsonc"

local M = {}
M.version = "1.0.0"
M.run = "/tmp/eternity-center"
M.base = "/usr/share/eternity-center"
function M.read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

function M.load(path, fallback)
  local raw = M.read(path)
  if not raw or raw == "" then return fallback end
  local ok, t = pcall(json.parse, raw)
  if ok and type(t) == "table" then return t end
  return fallback
end

function M.write(path, t)
  local tmp = path .. ".tmp." .. tostring(n.getpid()) .. "." .. tostring(math.random(100000, 999999))
  local f = assert(io.open(tmp, "wb"))
  pcall(fs.chmod, tmp, 600)
  local ok, err = pcall(function()
    assert(f:write(json.stringify(t)))
    assert(f:close())
    assert(os.rename(tmp, path))
  end)
  if not ok then
    pcall(function() f:close() end)
    os.remove(tmp)
    error(err)
  end
  return true
end

function M.ensure_run()
  local st = fs.lstat(M.run)
  if not st then
    pcall(fs.mkdir, M.run, 0700)
    st = fs.lstat(M.run)
  end
  if not st or st.uid ~= 0 or st.type ~= "dir" then return false end
  pcall(fs.chmod, M.run, 0700)
  return true
end

function M.lock(name)
  M.ensure_run()
  local ok, f = pcall(n.open, M.run .. "/" .. name, "a", 600)
  if not ok or not f then return nil end
  if f:lock("tlock") then return f end
  f:close()
  return nil
end

function M.run_command(cmd)
  local f = io.popen(cmd, "r")
  if not f then return "" end
  local out = f:read("*a") or ""
  f:close()
  return out
end

function M.valid_ipv4(ip)
  if type(ip) ~= "string" or #ip > 15 then return false end
  local a, b, c, d = ip:match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
  if not a then return false end
  for _, v in ipairs({ a, b, c, d }) do
    local x = tonumber(v)
    if not x or x < 0 or x > 255 then return false end
  end
  return true
end

function M.socks_port()
  local port = 1070
  local ok, uci = pcall(require, "uci")
  if ok and uci then
    local cok, cur = pcall(uci.cursor)
    if cok and cur then
      local pok, val = pcall(function() return cur:get("passwall", "@global[0]", "node_socks_port") end)
      local num = pok and tonumber(val) or nil
      if num and num % 1 == 0 and num >= 1 and num <= 65535 then port = num end
    end
  end
  return port
end

function M.port_listening(port)
  if type(port) ~= "number" then return false end
  local needle = string.format(":%04X", port)
  for _, path in ipairs({ "/proc/net/tcp", "/proc/net/tcp6" }) do
    local raw = M.read(path)
    if raw then
      for line in raw:gmatch("[^\r\n]+") do
        local local_addr, state = line:match("^%s*%S+%s+(%S+)%s+%S+%s+(%x+)")
        if local_addr and state == "0A" and local_addr:upper():sub(-5) == needle then return true end
      end
    end
  end
  return false
end

function M.default_gateway()
  local raw = M.read("/proc/net/route")
  if not raw then return nil end
  local first = raw:match("^[^\r\n]*\r?\n")
  raw = raw:sub(#(first or "") + 1)
  for line in raw:gmatch("[^\r\n]+") do
    local iface, dest, gw, flags = line:match("^(%S+)%s+(%x+)%s+(%x+)%s+(%x+)")
    if dest == "00000000" and gw and gw ~= "00000000" and tonumber(flags or "0", 16) then
      local flag = tonumber(flags, 16)
      if flag and math.floor(flag / 2) % 2 == 1 and #gw == 8 then
        local a = tonumber(gw:sub(7, 8), 16)
        local b = tonumber(gw:sub(5, 6), 16)
        local c = tonumber(gw:sub(3, 4), 16)
        local d = tonumber(gw:sub(1, 2), 16)
        local ip = string.format("%d.%d.%d.%d", a, b, c, d)
        if M.valid_ipv4(ip) and a ~= 0 then return ip end
      end
    end
  end
  return nil
end

function M.dns_servers()
  local out, seen = {}, {}
  for _, path in ipairs({ "/tmp/resolv.conf.d/resolv.conf.auto", "/etc/resolv.conf" }) do
    local raw = M.read(path)
    if raw then
      for line in raw:gmatch("[^\r\n]+") do
        local ip = line:match("^%s*nameserver%s+([%x%.:%%%-]+)")
        if ip and ip:match("^[%x.:]+$") and not seen[ip] then
          seen[ip] = true
          out[#out + 1] = ip
          if #out >= 4 then return out end
        end
      end
    end
    if #out > 0 then break end
  end
  return out
end

return M
