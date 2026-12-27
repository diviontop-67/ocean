--!nonstrict
-- Test exact actual native QA floor colors (not imported model shader proof).
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function chk(x,m)n+=1;assert(x,m)end
local root=r.Instance.new("Workspace");local rs=r.Instance.new("Folder")
local names,cache={},{}
for _,f in ipairs(fs.readDir("src/overhaul_world"))do if f:match("%.luau$")then local k=f:gsub("%.luau$","");names[k]=k end end
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=names},require=load,workspace=root,game={GetService=function()return rs end},Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}
 local m=luau.load(fs.readFile("src/overhaul_world/"..k..".luau"),{environment=env})();cache[k]=m;return m
end
local B=load("WorldBuilder");local C=load("WorldConfig")
local world,reason=B.Build(root,{templates=r.Instance.new("Folder"),catalog=require("../src/aquarium/AquariumCatalog"),allowFallback=true});chk(world~=nil,tostring(reason))
local expected={SunlitShelf={196,186,162},Rootmaze={173,166,149},DeepGrotto={100,113,124},SaltglassReach={210,199,179}}
local function close(a,b)return math.abs(a.R-b.R)<.001 and math.abs(a.G-b.G)<.001 and math.abs(a.B-b.B)<.001 end
-- The radial native geometry combines visual surface and collision in actual
-- canonical parts; the retired box hierarchy no longer exists. Validate each
-- actual facet rather than testing a stale named rectangle or just color presence.
local counts={}
local function facetCenterAndMinY(part)
 local num=part:GetAttribute("TT_SurfaceVertexCount")
 chk(num==3 or num==4,"actual radial face vertex count")
 local center=r.Vector3.zero
 local low=math.huge
 for i=1,num do
  local v=part:GetAttribute("TT_SurfaceV"..i)
  chk(typeof(v)=="Vector3","actual face vertex")
  center+=v;low=math.min(low,v.Y)
 end
 return center/num,low
end
for _,p in ipairs(world.Habitats.RadialSeabed:GetChildren())do
 local center,low=facetCenterAndMinY(p)
 -- Above z=0, palette follows the canonical floor datum: shallow terrace,
 -- medium terrace/ramp, and deep terrace/ramp. North uses the exact apron
 -- and saltwater region, not a misleading radial distance through land.
 local id
 if center.Z<-.001 then
  -- Underfill beneath the island has a floor datum, but is not navigable.
  id=if center.Z<C.Regions.Saltwater.MaxZ-.001 then "SaltglassReach" else "SunlitShelf"
 elseif low<-55.01 then id="DeepGrotto"
 elseif low<-27.01 then id="Rootmaze"
 else id="SunlitShelf" end
 counts[id]=(counts[id]or 0)+1
 chk(close(p.Color,r.Color3.fromRGB(table.unpack(expected[id]))),"actual consistent radial bed palette "..p.Name.." "..id)
 chk(p.CanCollide and p.CanQuery and p.Transparency==0 and p:GetAttribute("TT_RadialNativeFloor")==true,"visible native bed is the actual collision surface")
 local datum=C.FloorAt(center)
 chk(datum~=nil and center.Y<=datum+.003,"actual bed beneath canonical depth")
end
for _,zone in ipairs(C.Zones)do chk((counts[zone.Id]or 0)>0,"nonempty actual palette "..zone.Id)end
local found=false
for _,p in ipairs(world.CoastalFoliage:GetDescendants())do
 if p:IsA("BasePart")and (p.Name=="PalmFrond"or p.Name=="Foliage")then
  chk(close(p.Color,r.Color3.fromRGB(130,190,120))or close(p.Color,r.Color3.fromRGB(89,154,99)),"green foliage unchanged");found=true
 end
end
chk(found,"actual plant coverage")
local waterCounts={}
for _,p in ipairs(world.WaterSurfaces:GetChildren())do
 local water=p:GetAttribute("WaterType")
 chk(water=="Freshwater" or water=="Saltwater","actual water tile type")
 waterCounts[water]=(waterCounts[water]or 0)+1
 local color=if water=="Freshwater" then r.Color3.fromRGB(72,213,210) else r.Color3.fromRGB(57,120,180)
 chk(close(p.Color,color),"original cyan/salt tile palette unchanged")
 chk(not p.CanCollide and not p.CanQuery,"water remains noncolliding")
end
chk((waterCounts.Freshwater or 0)>0 and (waterCounts.Saltwater or 0)>0,"both actual water tile types")
print("V12 native fallback seabed-only palette: "..n.." checks passed")
