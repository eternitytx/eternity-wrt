-- Only filter automatic candidates. Keep the original list if all fail.
return function(pool,s)
 local out={}
 for _,v in ipairs(pool) do
  local a=(s.samples or {})[v.id] or {}
  local n=#a
  if n<3 or a[n]>=0 or a[n-1]>=0 or a[n-2]>=0 then out[#out+1]=v end
 end
 return #out>0 and out or pool
end
