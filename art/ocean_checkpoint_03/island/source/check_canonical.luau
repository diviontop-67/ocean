local fs=require("@lune/fs")
local luau=require("@lune/luau")
local serde=require("@lune/serde")
local roblox=require("@lune/roblox")
local root="/workspace/scratch/856b0d7d9ea8/"
local W=luau.load(fs.readFile(root.."ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig.luau"),{environment={Vector3=roblox.Vector3,CFrame=roblox.CFrame}})()
local pts=serde.decode("json",fs.readFile(root.."ocean_art_work/island_shared/source/land_vertex_points.json"))
local failed=0
for _,p in ipairs(pts)do if not W.IsLand(p[1],p[2]) then failed+=1 end end
print("canonical actual island visual vertex samples",#pts,"outside",failed)
assert(failed==0, "Visual extends outside authoritative land")
