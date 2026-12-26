-- Verify the actual retained shared school/manifest source remains useful to
-- V1.2 background schools after old underwater gameplay/assets are removed.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau")
local manifest=require("../src/underwater/UnderwaterAssetManifest")
local scriptParent={WaitForChild=function(_,n)assert(n=="UnderwaterAssetManifest");return n end}
local School=luau.load(fs.readFile("src/underwater/UnderwaterFishSchool.luau"),{environment={
 Vector3=rb.Vector3,CFrame=rb.CFrame,Color3=rb.Color3,script={Parent=scriptParent},
 require=function(n)assert(n=="UnderwaterAssetManifest");return manifest end,
}})()
local source=fs.readFile("src/overhaul_world/AmbientSchoolPresentation.luau")
local a=assert(string.find(source,"local sites={",1,true));local b=assert(string.find(source,"function P.new(",a,true))
local sites=luau.load(string.sub(source,a,b-1).."\nreturn sites",{environment={Vector3=rb.Vector3}})()
assert(#sites==5)
local checks=0
for _,site in ipairs(sites)do
 local conf={id=site.Id,zoneId=site.Zone,species=site.Species,seed=site.Seed,home=site.Home,halfExtents=site.Half,count=6,minDepth=site.DepthMin,maxDepth=site.DepthMax,floorY=site.Floor,stepHz=8,fleeRadius=38}
 local one,two=School.new(conf),School.new(conf)
 for i=1,240 do
  local dt=1/30;local t=i*dt;local far=site.Home+rb.Vector3.new(80,0,0)
  one:update(dt,far,nil);two:update(dt,far,nil)
  assert((one:getCenter()-two:getCenter()).Magnitude<1e-6);checks+=1
  local p=one:getCenter()
  assert(p.Y<=-site.DepthMin+1e-3 and p.Y>=-site.DepthMax-1e-3,"actual school depth")
  checks+=1
  for f=1,6 do
   local x,y=one:getFishTransform(f,t),two:getFishTransform(f,t)
   assert((x.Position-y.Position).Magnitude<1e-6 and (x.LookVector-y.LookVector).Magnitude<1e-6)
   checks+=1
  end
 end
end
print("PASS actual retained V12 background school geometry and deterministic motion: "..checks.." checks, five actual sites")
