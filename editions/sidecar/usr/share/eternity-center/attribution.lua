return function(C,config)
  local outs=config and config.outbounds
  if type(outs)~="table" then return nil end
  local proxy={}
  for _,o in ipairs(outs) do
    local t=o and o.type
    if t~="direct" and t~="block" and t~="dns" then proxy[#proxy+1]=o end
  end
  if #proxy~=1 then return nil end
  local p=proxy[1]
  local id=C.load('/tmp/passwall-guardian/state',{}).node
  if type(id)~="string" or not id:match("^[%w_]+$") then return nil end
  local u=require'uci'.cursor():get_all("passwall",id)
  if type(u)~="table" or u.address==nil or u.port==nil then return nil end
  if tostring(p.server)~=tostring(u.address) or tostring(p.server_port)~=tostring(u.port) then return nil end
  return {id=id,name=u.remarks or id}
end
