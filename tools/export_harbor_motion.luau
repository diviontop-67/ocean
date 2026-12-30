local M=require('../src/overhaul_world/HarborMotion')
local serde=require('@lune/serde')
local result={}
for name,c in pairs(M.Clips) do
 local frames={}
 for i=0,c.Last do
  local pose={}
  assert(M.sample(name,i/30,pose,false))
  table.insert(frames,pose)
 end
 result[name]={Meta=c,Frames=frames}
end
print(serde.encode('json',result))
