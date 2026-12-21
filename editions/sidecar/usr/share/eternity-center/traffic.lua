local jsonc = require("luci.jsonc")
local function run_cmd()
 local p=io.popen("timeout 3 nlbw -c json 2>/dev/null")
 if not p then return end
 local raw=p:read(2097153)
 p:close()
 if raw and #raw<=2097152 then return raw end
end

local function is_priv(ip)
	if not ip then return false end
	if ip:find("^10%.") or ip:find("^192%.168%.") or ip:find("^127%.") or ip == "0.0.0.0" then
		return true
	end
	local a, b = ip:match("^172%.(%d+)%.(%d+)%.")
	if a and tonumber(a) >= 16 and tonumber(a) <= 31 then return true end
	if ip:find("^169%.254%.") then return true end
	return false
end

local function list()
	local ok, devs, conns, count = false, {}, {}, 0

	-- nlbw
	local out = run_cmd()
	local parsed = false
	if out and #out > 0 then
		local j = jsonc.parse(out)
		if type(j) == "table" and type(j.data) == "table" then
			parsed = true
			for _, row in ipairs(j.data) do
				local ip, rx, tx, conns_n = row[5], tonumber(row[7]) or 0, tonumber(row[9]) or 0, tonumber(row[6]) or 0
				if ip and ip ~= "" and ip~="0.0.0.0" and ip~="::" then
					local d = devs[ip]
					if not d then
						d = { ip = ip, rx = 0, tx = 0, conns = 0 }
						devs[ip] = d
					end
					d.rx = d.rx + rx
					d.tx = d.tx + tx
					d.conns = d.conns + conns_n
				end
			end
		end
	end
	ok = parsed

	-- /proc/net/nf_conntrack
	local nf = io.open("/proc/net/nf_conntrack", "r")
	if nf then
		local lines = 0
		for line in nf:lines() do
			lines = lines + 1
			if lines > 10000 then break end
			local proto = line:match("^%S+%s+%S+%s+(%S+)")
			if proto then
				local src = line:match("src=(%S+)")
				local dst = line:match("dst=(%S+)")
				local sport = line:match("sport=(%d+)")
				local dport = line:match("dport=(%d+)")
				local state = line:match("ESTABLISHED") or line:match("ASSURED")
				local tcp_state = line:match("%sESTABLISHED%s")
				local assured = line:match("ASSURED")
				local counted = false
				if proto == "tcp" and is_priv(src) and tcp_state then counted = true end
				if proto == "udp" and is_priv(src) and assured then counted = true end
				if counted and dst and dport then
					count = count + 1
					if #conns < 50 then
						local mask = (dst:find(":") and dst or dst:gsub("(%.%d+)(%.%d+)$", "%1.0"))
						conns[#conns + 1] = {
							ip = src,
							peer = mask,
							proto = proto:upper(),
							port = tonumber(dport) or 0,
						}
					end
				end
			end
		end
		nf:close()
	end

	local dev_arr = {}
	for _, d in pairs(devs) do dev_arr[#dev_arr + 1] = d end
	table.sort(dev_arr, function(a, b)
		local sa, sb = a.rx + a.tx, b.rx + b.tx
		if sa == sb then return a.ip < b.ip end
		return sa > sb
	end)

	return { devices = dev_arr, connections = conns, count = count, ok = ok }
end

return list
