local S=require('../src/overhaul_world/HarborScenes')
local cf=require('@lune/roblox').CFrame
local cam={CFrame=cf.new(),CameraSubject='self',CameraType='Custom'}
local valid,loaded,clear=true,true,true
local toasts,clears=0,0
local a={camera=function()return cam end,scriptable='Scriptable',
 valid=function(owner,actor)return valid and owner==7 and actor=='me'end,
 resolve=function()if loaded then return cf.new(1,2,3),cf.new(4,5,6)end end,
 clearSight=function()return clear end,toast=function()toasts+=1 end,
 clear=function()clears+=1 end,caption=function()end,inline=function()end,cue=function()end}
local function restored()
 assert(cam.CameraType=='Custom' and cam.CameraSubject=='self' and cam.CFrame==cf.new())
end
for key,d in pairs(S.Shots) do
 for _,beat in ipairs({0,d.At,d.Until,d.Duration-.01}) do
  local s=S.new(a)
  assert(not s.begin(key,8,'me',0,false))
  local h=s.begin(key,7,'me',0,false);assert(h)
  assert(s.tick(h,beat) and s.skip(h) and not s.skip(h))
  restored();assert(not s.begin(key,7,'me',12,false))
 end
 local s=S.new(a);local h=s.begin(key,7,'me',0,false)
 for i=0,math.ceil(d.Duration*30) do s.tick(h,i/30) end
 restored()
end
local s=S.new(a)
local first=s.begin('Welcome',7,'me',0,false)
local second=s.begin('Floor',7,'me',1,false)
assert(not s.tick(first,2) and not s.skip(first))
loaded=false;assert(not s.tick(second,2));restored()
s.begin('Exhibit',7,'me',2,false);loaded=true
s.begin('Research',7,'me',2,true);assert(toasts==2)
local h=s.begin('Habitat',7,'me',3,false)
valid=false;assert(not s.tick(h,4));restored()
valid=true;s.close();clear=false
assert(not s.begin('Welcome',7,'me',5,false));restored()
print('Five scenes, beat skips, overlap, lost anchors, ownership and restoration passed',clears)
