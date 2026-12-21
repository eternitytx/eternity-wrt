-- Network quality sampler. All probes run in the background daemon, never in a LuCI request.
local n = require "nixio"
local C = dofile("/usr/share/eternity-center/common.lua")

local M = {}
M.meta = {
  { key = "gateway", group = "gateway", route = "direct", kind = "ping", label = "默认网关", layer = "gateway" },
  { key = "dns_chatgpt", group = "dns", route = "direct", kind = "dns", label = "DNS · chatgpt.com", domain = "chatgpt.com" },
  { key = "direct_cn", group = "domestic", route = "direct", kind = "http", label = "国内 HTTPS · 百度", url = "https://www.baidu.com/robots.txt" },
  { key = "direct_intl", group = "international", route = "direct", kind = "http", label = "国际 HTTPS · Example", url = "https://example.com/" },
  { key = "proxy_chatgpt", group = "ai_proxy", route = "proxy", kind = "http", label = "ChatGPT 代理", url = "https://chatgpt.com/robots.txt", ai = "ChatGPT" },
  { key = "proxy_claude", group = "ai_proxy", route = "proxy", kind = "http", label = "Claude 代理", url = "https://claude.ai/robots.txt", ai = "Claude" },
  { key = "proxy_gemini", group = "ai_proxy", route = "proxy", kind = "http", label = "Gemini 代理", url = "https://gemini.google.com/robots.txt", ai = "Gemini" },
  { key = "proxy_github", group = "ai_proxy", route = "proxy", kind = "http", label = "GitHub 代理", url = "https://github.com/robots.txt", ai = "GitHub" }
}

local function now_ms()
  local sec, usec = n.gettimeofday()
  return sec + (usec or 0) / 1000000
end

local function curl_error(rc)
  local map = {
    [5] = "SOCKS5 代理域名解析失败",
    [6] = "DNS 解析失败",
    [7] = "连接失败",
    [28] = "请求超时",
    [35] = "TLS 握手失败",
    [51] = "TLS 证书校验失败",
    [52] = "TLS 服务端无响应",
    [56] = "接收数据失败",
    [60] = "TLS 证书校验失败",
    [97] = "SOCKS5 代理连接失败"
  }
  return map[tonumber(rc)] or ("curl 退出码 " .. tostring(rc))
end

local function parse_ping(raw, rc)
  local tx, rx, loss = raw:match("(%d+) packets transmitted,%s*(%d+)%s*[^,]-received,%s*(%d+)%% packet loss")
  if not tx then
    local t2, r2, l2 = raw:match("(%d+) packets transmitted,%s*(%d+) received,%s*(%d+)%% packet loss")
    tx, rx, loss = t2, r2, l2
  end
  tx, rx, loss = tonumber(tx), tonumber(rx), tonumber(loss)
  if not tx or tx == 0 then
    return { state = "unknown", kind = "ping", error = tonumber(rc) == 0 and "ping_unavailable" or "ping_failed", rc = tonumber(rc) or 0 }
  end
  if not loss then loss = math.floor(100 * (tx - (rx or 0)) / tx + 0.5) end
  local minv, avgv, maxv = raw:match("([%d%.]+)/([%d%.]+)/([%d%.]+)")
  local res = {
    kind = "ping", tx = tx, rx = rx or 0, loss = loss,
    min_ms = tonumber(minv) and math.floor(tonumber(minv) * 10 + 0.5) / 10 or nil,
    avg_ms = tonumber(avgv) and math.floor(tonumber(avgv) * 10 + 0.5) / 10 or nil,
    max_ms = tonumber(maxv) and math.floor(tonumber(maxv) * 10 + 0.5) / 10 or nil
  }
  if (rx or 0) == 0 then
    res.state = "fail"; res.ms = nil; res.loss = 100
  else
    res.state = "ok"; res.ms = res.avg_ms; res.avg_ms = res.avg_ms
  end
  return res
end

local function ping_probe(host)
  if not host or not C.valid_ipv4(host) then
    return { state = "unknown", kind = "ping", error = "no_gateway" }
  end
  local cmd = "timeout 7 ping -c 4 -W 1 " .. host .. " 2>/dev/null; printf '\\n__rc=%d\\n' $?"
  local raw = C.run_command(cmd)
  local rc = tonumber(raw:match("__rc=(%d+)")) or 0
  return parse_ping(raw, rc)
end

local function dns_probe(domain)
  local t0 = now_ms()
  local cmd = "timeout 4 nslookup " .. domain .. " 127.0.0.1 2>/dev/null; printf '\\n__rc=%d\\n' $?"
  local raw = C.run_command(cmd)
  local ms = math.floor((now_ms() - t0) * 1000 + 0.5)
  local rc = tonumber(raw:match("__rc=(%d+)")) or 0
  local name_seen, has_addr = false, false
  for line in raw:gmatch("[^\r\n]+") do
    if line:match("^%s*Name%s*:") then
      name_seen = true
    elseif name_seen and (line:match("^%s*Address") or line:match("^%s*%d+%.%d+%.%d+%.%d+")) then
      has_addr = true
    end
  end
  local ok = rc == 0 and name_seen and has_addr
  return { kind = "dns", state = ok and "ok" or "fail", ms = ok and ms or nil, elapsed_ms = ms, rc = rc, error = ok and nil or "resolve_failed" }
end

local function http_probe(url, proxy_port)
  local route
  if proxy_port then
    route = "--noproxy '' --proxy 'socks5h://127.0.0.1:" .. tostring(proxy_port) .. "'"
  else
    route = "--noproxy '*'"
  end
  local fmt = "\\n__meta=%{http_code} %{time_namelookup} %{time_connect} %{time_appconnect} %{time_starttransfer} %{time_total}"
  local cmd = "curl -q -sS -I -o /dev/null " .. route ..
    " --proto '=https' --tlsv1.2 --max-time 5 --connect-timeout 3 -w '" .. fmt .. "' '" .. url ..
    "' 2>/dev/null; printf '\\n__rc=%d\\n' $?"
  local raw = C.run_command(cmd)
  local rc = tonumber(raw:match("__rc=(%d+)")) or 0
  local meta = raw:match("__meta=([^\r\n]+)")
  local code, tn, tc, tls, ttfb, total = 0, 0, 0, 0, 0, 0
  if meta then
    local a, b, c, d, e, f = meta:match("^(%d+)%s+([%d%.]+)%s+([%d%.]+)%s+([%d%.]+)%s+([%d%.]+)%s+([%d%.]+)")
    code, tn, tc, tls, ttfb, total = tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0, tonumber(d) or 0, tonumber(e) or 0, tonumber(f) or 0
  end
  local res = {
    kind = "http", code = code, rc = rc,
    dns_ms = math.floor(tn * 1000 + 0.5),
    connect_ms = math.floor(tc * 1000 + 0.5),
    tls_ms = math.floor(tls * 1000 + 0.5),
    ttfb_ms = math.floor(ttfb * 1000 + 0.5),
    ms = math.floor(total * 1000 + 0.5),
    tls_verified = rc == 0 and tls >= 0
  }
  if rc ~= 0 then
    res.state = "fail"
    res.error = curl_error(rc)
    res.tls_verified = false
  elseif code >= 500 then
    res.state = "warn"
    res.error = "http_" .. tostring(code)
  elseif code >= 200 and code < 400 then
    res.state = "ok"
  else
    res.state = "fail"
    res.error = "no_http_response"
  end
  if res.ms <= 0 and total > 0 then res.ms = math.floor(total * 1000 + 0.5) end
  return res
end

local function parallel(tasks)
  local out, jobs = {}, {}
  io.stdout:flush()
  for i, t in ipairs(tasks) do
    local path = C.run .. "/qprobe-" .. tostring(n.getpid()) .. "-" .. tostring(i)
    os.remove(path)
    local pid = n.fork()
    if pid == 0 then
      local ok, res = pcall(t.fn)
      if ok and type(res) == "table" then pcall(C.write, path, res) end
      os.exit(0)
    elseif pid and pid > 0 then
      jobs[#jobs + 1] = { i = i, pid = pid, path = path }
    else
      local ok, res = pcall(t.fn)
      out[i] = (ok and type(res) == "table") and res or { state = "unknown", error = "probe_failed" }
    end
  end
  for _, j in ipairs(jobs) do
    n.waitpid(j.pid)
    out[j.i] = C.load(j.path, nil) or { state = "unknown", error = "probe_no_result" }
    os.remove(j.path)
  end
  return out
end

function M.sample()
  local at = os.time()
  local gateway = C.default_gateway()
  local dns_servers = {}
  local port = C.socks_port()
  local listening = C.port_listening(port)
  local tasks, keys, results = {}, {}, {}

  for _, m in ipairs(M.meta) do
    local r
    if m.kind == "ping" then
      if m.key == "gateway" then
        if gateway then
          tasks[#tasks + 1] = { fn = function()
            local x = ping_probe(gateway); x.gateway = gateway; return x
          end }
          keys[#keys + 1] = m.key
        else
          results[m.key] = { state = "unknown", kind = "ping", error = "no_gateway" }
        end
      else
        tasks[#tasks + 1] = { fn = function() return ping_probe(m.target) end }
        keys[#keys + 1] = m.key
      end
    elseif m.kind == "dns" then
      tasks[#tasks + 1] = { fn = function() return dns_probe(m.domain) end }
      keys[#keys + 1] = m.key
    elseif m.kind == "http" then
      if m.route == "proxy" and not listening then
        results[m.key] = { state = "fail", kind = "http", code = 0, rc = 97, error = "proxy_port_closed", tls_verified = false, skipped = true }
      else
        local pport = m.route == "proxy" and port or nil
        tasks[#tasks + 1] = { fn = function() return http_probe(m.url, pport) end }
        keys[#keys + 1] = m.key
      end
    end
  end

  local values = parallel(tasks)
  for i, key in ipairs(keys) do results[key] = values[i] or { state = "unknown", error = "probe_missing" } end

  for _, m in ipairs(M.meta) do
    local r = results[m.key] or { state = "unknown", error = "probe_missing" }
    r.kind = m.kind
    r.route = m.route
    if m.kind == "ping" and m.target then r.target = m.target end
    if m.key == "gateway" and gateway then r.target = gateway end
    if m.kind == "http" then r.proto = "https"; r.url_host = m.url:match("^https://([^/]+)") end
    results[m.key] = r
  end

  return {
    at = at,
    gateway = gateway,
    dns_servers = dns_servers,
    proxy = { port = port, listening = listening, scheme = "socks5h" },
    probes = results
  }
end

function M.run()
 local sample=M.sample()
 local checks={}
 for name,key in pairs({gw="gateway",dns="dns_chatgpt",cn="direct_cn",intl="direct_intl",chatgpt="proxy_chatgpt",claude="proxy_claude",gemini="proxy_gemini",github="proxy_github"}) do
  local x=sample.probes[key]
  checks[name]={ok=x.state=="ok",ms=x.ms,code=x.code,loss=x.loss}
 end
 local tips={}
 local function add(text) tips[#tips+1]=text end
 if not checks.gw.ok then add("网关未响应，请检查局域网或 ICMP 限制。")
 elseif (checks.gw.loss or 0)>0 then add("网关有丢包，请检查网卡或交换机。") end
 if not checks.dns.ok then add("本机 DNS 解析失败，请检查 AdGuard Home 和上游 DNS。") end
 if not checks.cn.ok or not checks.intl.ok then add("路由器的 HTTPS 测试有失败，请对照下方各站结果。") end
 if not sample.proxy.listening then add("PassWall 本地 SOCKS 端口未监听。")
 elseif not (checks.chatgpt.ok and checks.claude.ok and checks.gemini.ok and checks.github.ok) then
  add("部分代理请求未通过，请对照 HTTP 状态和 Guardian 复查记录。")
 end
 return {at=sample.at,checks=checks,advice=#tips>0 and table.concat(tips) or "本轮网关、DNS 和 6 个站点均通过。"}
end
return M
