
local function parse(s)
  local a, b, c, d, m = tostring(s or ""):match("^%s*(%d+)%.(%d+)%.(%d+)%.(%d+)/(%d+)%s*$")
  if not a then return nil end
  a, b, c, d, m = tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(m)
  if a > 255 or b > 255 or c > 255 or d > 255 or m > 32 then return nil end
  local ip, bits = ((a * 256 + b) * 256 + c) * 256 + d
  local size = 2 ^ (32 - m)
  return math.floor(ip / size) * size, math.floor(ip / size) * size + size - 1
end

local function is_unknown(ip)
  local a, b = math.floor(ip / 16777216), math.floor(ip / 65536) % 256
  if a == 0 or a == 127 or a >= 224 then return true end
  if a == 10 or a == 198 and (b == 18 or b == 19) then return true end
  if a == 172 and b >= 16 and b <= 31 then return true end
  if a == 192 and b == 168 or a == 169 and b == 254 then return true end
  return a == 100 and b >= 64 and b <= 127
end

return function(path)
 local ranges,merged={},{}
 local f=io.open(path)
 if f then
  for line in f:lines() do
   local a,b=parse((line:gsub("#.*$","")))
   if a then ranges[#ranges+1]={a,b} end
  end
  f:close()
 end
 table.sort(ranges,function(x,y)return x[1]<y[1] end)
 for _,r in ipairs(ranges)do
  local prev=merged[#merged]
  if not prev or r[1]>prev[2]+1 then merged[#merged+1]=r
  else prev[2]=math.max(prev[2],r[2]) end
 end
 return function(addr)
  local v=parse(tostring(addr).."/32")
  if not v or is_unknown(v) or #merged==0 then return "unknown" end
  local lo,hi=1,#merged
  while lo<=hi do
   local mid=math.floor((lo+hi)/2)
   if v<merged[mid][1] then hi=mid-1 elseif v>merged[mid][2] then lo=mid+1 else return "cn" end
  end
  return "outside"
 end
end
