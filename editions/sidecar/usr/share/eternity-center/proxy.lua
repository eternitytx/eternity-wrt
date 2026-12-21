local M = {}

local PATH = "/proc/net/nf_conntrack"
local MAX_DEVICES = 256
local MAX_CONN = 1024
local LIMIT = 9007199254740991

local function nonneg(v)
  if type(v) == "string" then v = tonumber(v) end
  if type(v) ~= "number" or v ~= v or v < 0 or v > LIMIT then return nil end
  return math.floor(v)
end

local function parse_ipv4(s)
  if type(s) ~= "string" or #s > 15 then return nil end
  local a, b, c, d = s:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if not a then return nil end
  a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
  if not a or not b or not c or not d then return nil end
  if a > 255 or b > 255 or c > 255 or d > 255 then return nil end
  return a, b, c, d
end

local function canon_private(s)
  local a, b, c, d = parse_ipv4(s)
  if not a then return nil end
  if a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) then
    return string.format("%d.%d.%d.%d", a, b, c, d)
  end
  return nil
end

-- Hashes the 5-tuple so tracked state never contains destination addresses.
local function hash_key(src, sport, dst, dport)
  local s = src .. "|" .. sport .. "|" .. dst .. "|" .. dport
  local h1, h2 = 5381, 2166136261
  for i = 1, #s do
    local b = s:byte(i)
    h1 = (h1 * 131 + b) % 4294967296
    h2 = (h2 * 65599 + b + 7) % 4294967296
  end
  return string.format("%04x%04x%04x%04x",
    math.floor(h1 / 65536), h1 % 65536,
    math.floor(h2 / 65536), h2 % 65536)
end

local function parse_line(line, port)
  local toks = {}
  for tok in line:gmatch("%S+") do
    toks[#toks + 1] = tok
    if #toks >= 80 then break end
  end
  if toks[1] ~= "ipv4" or toks[3] ~= "tcp" then return nil end

  local t1, t2 = {}, {}
  local dir = 0
  local cur = nil
  for i = 4, #toks do
    local k, v = toks[i]:match("^([%a_][%w_]*)=(.*)$")
    if k == "src" then
      dir = dir + 1
      if dir == 1 then cur = t1 elseif dir == 2 then cur = t2 else cur = nil end
      if cur then cur.src = v end
    elseif cur then
      if k == "dst" then cur.dst = v
      elseif k == "sport" then cur.sport = v
      elseif k == "dport" then cur.dport = v
      elseif k == "bytes" then cur.bytes = v
      end
    end
  end
  if dir < 2 then return nil end

  local src = canon_private(t1.src)
  if not src then return nil end
  local rport = tonumber(t2.sport)
  if rport ~= port then return nil end
  local odport = tonumber(t1.dport)
  if not odport or odport == port then return nil end
  local osport = tonumber(t1.sport)
  if not osport then return nil end
  if type(t1.dst) ~= "string" or t1.dst == "" then return nil end

  if not nonneg(t1.bytes) or not nonneg(t2.bytes) then return nil end
  local total = nonneg(t1.bytes) + nonneg(t2.bytes)
  return src, t1.dst, osport, odport, total
end

local function date_strings(now)
  local t = nil
  if type(now) == "table" then
    local y, m, d = tonumber(now.year), tonumber(now.month), tonumber(now.day)
    if y and m and d then t = { year = y, month = m, day = d } end
  end
  if not t then
    local ts = nil
    if type(now) == "number" or type(now) == "string" then ts = tonumber(now) end
    if not ts or ts ~= ts or ts == math.huge or ts == -math.huge then ts = os.time() end
    local ok, res = pcall(os.date, "*t", ts)
    if not (ok and type(res) == "table") then
      ok, res = pcall(os.date, "*t", os.time())
    end
    if ok and type(res) == "table" then
      t = res
    else
      t = { year = 1970, month = 1, day = 1 }
    end
  end
  local y = math.floor(tonumber(t.year) or 1970)
  local m = math.floor(tonumber(t.month) or 1)
  local d = math.floor(tonumber(t.day) or 1)
  return string.format("%04d-%02d-%02d", y, m, d), string.format("%04d-%02d", y, m)
end

local function fallback_state(prev, day, month, status)
  local out = { last = {}, day = day, month = month, devices = {}, status = status }
  if type(prev) ~= "table" then return out end
  if type(prev.day) == "string" and #prev.day > 0 and #prev.day <= 32 then out.day = prev.day end
  if type(prev.month) == "string" and #prev.month > 0 and #prev.month <= 16 then out.month = prev.month end

  local n = 0
  if type(prev.last) == "table" then
    for k, v in pairs(prev.last) do
      if type(k) == "string" and #k > 0 and #k <= 64 then
        local c = nonneg(v)
        if c then
          if n >= MAX_CONN then break end
          out.last[k] = c
          n = n + 1
        end
      end
    end
  end

  local dn = 0
  if type(prev.devices) == "table" then
    for k, v in pairs(prev.devices) do
      local ck = canon_private(k)
      if ck and type(v) == "table" and not out.devices[ck] then
        if dn >= MAX_DEVICES then break end
        out.devices[ck] = {
          day = nonneg(v.day) or 0,
          month = nonneg(v.month) or 0,
          active = nonneg(v.active) or 0,
        }
        dn = dn + 1
      end
    end
  end
  return out
end

function M.sample(prev, port, now, lines, classify)
  local increments={cn=0,outside=0,unknown=0}
  local cur_day, cur_month = date_strings(now)

  local p = nil
  if type(port) == "number" or type(port) == "string" then p = tonumber(port) end
  if not p or p ~= p or p < 0 or p > 65535 or p ~= math.floor(p) then
    return fallback_state(prev, cur_day, cur_month, "error")
  end

  local prev_day, prev_month = nil, nil
  if type(prev) == "table" then
    if type(prev.day) == "string" then prev_day = prev.day end
    if type(prev.month) == "string" then prev_month = prev.month end
  end
  local new_month = (prev_month ~= cur_month)
  local new_day = new_month or (prev_day ~= cur_day)
  local limited = false

  local devices = {}
  local dev_count = 0
  if not new_month and type(prev) == "table" and type(prev.devices) == "table" then
    for k, v in pairs(prev.devices) do
      local ck = canon_private(k)
      if ck and type(v) == "table" and not devices[ck] then
        local d = nonneg(v.day) or 0
        local m = nonneg(v.month) or 0
        if new_day then d = 0 end
        if d > 0 or m > 0 then
          if dev_count < MAX_DEVICES then
            devices[ck] = { day = d, month = m, active = 0 }
            dev_count = dev_count + 1
          else
            limited = true
          end
        end
      end
    end
  end

  local prev_last = {}
  if type(prev) == "table" and type(prev.last) == "table" then
    local count = 0
    for k, v in pairs(prev.last) do
      if type(k) == "string" and #k > 0 and #k <= 64 then
        local c = nonneg(v)
        if c then
          if count >= MAX_CONN then limited = true; break end
          prev_last[k] = c
          count = count + 1
        end
      end
    end
  end

  local f = nil
  if lines == nil then
    f = io.open(PATH, "r")
    if not f then
      return fallback_state(prev, cur_day, cur_month, "error")
    end
    lines = function() return f:read("*l") end
  end

  local new_last = {}
  local last_count = 0
  local active = {}
  local processed_lines = 0
  local had_error = false

  while true do
    local ok, line, extra = pcall(lines)
    if not ok then had_error = true; break end
    if type(line) ~= "string" then
      if type(extra) == "string" then line = extra else break end
    end
    processed_lines = processed_lines + 1
    if processed_lines>12000 then limited=true;break end

    if line ~= "" and #line <= 4096 then
      local src, dst, osport, odport, total = parse_line(line, p)
      if src then
        local key = hash_key(src, osport, dst, odport)
        if new_last[key] == nil then
          local dev = devices[src]
          if dev == nil and dev_count >= MAX_DEVICES then
            limited = true
          elseif last_count >= MAX_CONN then
            limited = true
          else
            if dev == nil then
              dev = { day = 0, month = 0, active = 0 }
              devices[src] = dev
              dev_count = dev_count + 1
            end
            local old = prev_last[key]
            local delta = 0
            if old ~= nil then
              if total >= old then delta = total - old else delta = total end
            end
            local area = classify and classify(dst) or "unknown"
            increments[area] = increments[area]+delta
            new_last[key] = total
            last_count = last_count + 1
            local nd = dev.day + delta
            if nd > LIMIT then nd = LIMIT end
            dev.day = nd
            local nm = dev.month + delta
            if nm > LIMIT then nm = LIMIT end
            dev.month = nm
            active[src] = (active[src] or 0) + 1
          end
        end
      end
    end
  end

  if f then f:close() end
  if had_error and processed_lines == 0 then
    return fallback_state(prev, cur_day, cur_month, "error")
  end

  for ip, cnt in pairs(active) do
    local dev = devices[ip]
    if dev then dev.active = cnt end
  end
  for ip, dev in pairs(devices) do
    if dev.day == 0 and dev.month == 0 and dev.active == 0 then
      devices[ip] = nil
    end
  end

  local status
  if had_error then
    status = "partial"
  elseif limited then
    status = "limited"
  else
    status = "ok"
  end

  return {
    last = new_last, increments=increments,
    day = cur_day,
    month = cur_month,
    devices = devices,
    status = status,
  }
end

return M
