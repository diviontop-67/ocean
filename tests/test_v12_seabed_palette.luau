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
for _,zone in ipairs(C.Zones)do
 local z=world.Habitats:FindFirstChild(zone.Id)
 local p=z.SeabedArt.Visual.HabitatFloor;local color=expected[zone.Id]
 chk(close(p.Color,r.Color3.fromRGB(table.unpack(color))),"exact actual consistent bed palette "..zone.Id)
 chk(p.CanCollide==false and z.HabitatFloorCollision.CanCollide==true,"only visible bed material, unchanged proxy")
 chk(math.abs(z.HabitatFloorCollision.CFrame.Position.Y-zone.FloorY+1)<.0001,"unchanged floor collision height")
end
chk(close(world.Habitats.BasinBase.Color,r.Color3.fromRGB(100,113,124)),"broad deep floor cohesive")
local found=false
for _,p in ipairs(world.CoastalFoliage:GetDescendants())do
 if p:IsA("BasePart")and (p.Name=="PalmFrond"or p.Name=="Foliage")then
  chk(close(p.Color,r.Color3.fromRGB(130,190,120))or close(p.Color,r.Color3.fromRGB(89,154,99)),"green foliage unchanged");found=true
 end
end
chk(found,"actual plant coverage")
chk(close(world.WaterSurfaces.FreshwaterSurface.Color,r.Color3.fromRGB(72,213,210))and close(world.WaterSurfaces.SaltwaterSurface.Color,r.Color3.fromRGB(57,120,180)),"original cyan and salt water plane unchanged")
print("V12 native fallback seabed-only palette: "..n.." checks passed")
