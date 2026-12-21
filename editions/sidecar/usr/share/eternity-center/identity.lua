local function heuristic_network(org, isp)
  local s = (tostring(org or "") .. " " .. tostring(isp or "")):lower()
  if s:match("mobile") or s:match("cellular") or s:match("wireless") or s:match("5g") or s:match("4g") then
    return "移动网络（名称推测）"
  end
  local hosting = { "hosting", "cloud", "datacenter", "data center", "server", "digitalocean", "amazon", "aws",
    "google", "microsoft", "azure", "oracle", "vultr", "linode", "hetzner", "ovh", "leaseweb", "alibaba",
    "aliyun", "tencent", "cloudflare", "akamai", "m247", "choopa", "contabo", "bandwagon", "racknerd" }
  for _, k in ipairs(hosting) do
    if s:find(k, 1, true) then return "机房 / 云服务（名称推测）" end
  end
  local fixed = { "broadband", "cable", "fiber", "dsl", "telecom", "unicom", "comcast", "verizon", "at&t",
    "chinanet", "chinatelecom", "china unicom", "mobile", "telstra", "ntt", "kddi", "softbank" }
  for _, k in ipairs(fixed) do
    if s:find(k, 1, true) then return "宽带 / 固定网络（名称推测）" end
  end
  return "未知（仅凭 ASN/运营商名称无法判断）"
end

return function(port)
  local ok, nio = pcall(require, "nixio.fs")
  local port = tonumber(port)
  if not ok or not port or port % 1 ~= 0 or port < 1 or port > 65535 then return {} end
  local function is_ip(s)
    if type(s) ~= "string" or #s > 45 then return false end
    if s:match("^%d+%.%d+%.%d+%.%d+$") then
      local a, b, c, d = s:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
      for _, n in ipairs({a, b, c, d}) do if tonumber(n) > 255 then return false end end
      a, b = tonumber(a), tonumber(b)
      return not (a == 10 or a == 127 or a == 0 or (a == 169 and b == 254) or (a == 172 and b >= 16 and b <= 31)
        or (a == 192 and b == 168) or (a == 100 and b >= 64 and b <= 127) or a >= 224)
    end
    return s:match("^[23]%x%x%x:[%x:]+$") and not s:lower():match("^2001:db8:")
  end
  local function shell(s)
    s = s:gsub("'", "'\\''")
    return "'" .. s .. "'"
  end
  local function run(cmd)
    local p = io.popen(cmd .. " 2>/dev/null")
    if not p then return "" end
    local out = p:read("*a") or ""
    p:close()
    return out
  end
  local function get(route, family)
    local base = "curl -q --max-filesize 16384 -sS --connect-timeout 2 --max-time 4 --proto =https --tlsv1.2 "
    if route == "proxy" then base = base .. "--proxy socks5h://127.0.0.1:" .. port .. " --noproxy '' " else base=base.." --noproxy '*' -"..family.." " end
    local host = family == 4 and "https://v4.ident.me" or "https://v6.ident.me"
    local ip = run(base .. shell(host)):gsub("%s+$", "")
    local r = {route = route, family = family, ip = ip, asn = "未知", isp = "未知", country = "未知", region = "未知", kind = "未知", error = ""}
    if not is_ip(ip) or (family==4)~= (ip:find(":")==nil) then r.error = ip == "" and "请求失败" or "IP不合法"; r.ip = ""; return r end
    local meta = run(base .. shell("https://ipwho.is/" .. ip))
    local okj, j = pcall(require("luci.jsonc").parse, meta)
    if okj and j and j.success ~= false then
      r.country = j.country or "未知"
      r.region = j.region or "未知"
      r.isp = j.connection and j.connection.isp or "未知"
      r.asn = j.connection and j.connection.asn and ("AS" .. j.connection.asn) or "未知"
    else
      r.region = "地区查询失败"
    end
    r.kind = heuristic_network(r.isp, r.isp)
    return r
  end
  local res = {}
  for _, route in ipairs({"direct", "proxy"}) do
    for _, f in ipairs({4, 6}) do
      res[#res + 1] = get(route, f)
    end
  end
  local reply=run("timeout 4 nslookup -type=A whoami.akamai.net 127.0.0.1")
  local answer=reply:match("Name:.-Address.-:%s*(%d+%.%d+%.%d+%.%d+)")
  return res,is_ip(answer) and answer or nil
end
