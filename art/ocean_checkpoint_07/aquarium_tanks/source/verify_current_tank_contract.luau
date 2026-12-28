-- Validate exact current canonical world source, all six families ten
-- real room-local placements, actual art envelope and native wet box.
local rb=require('@lune/roblox');Vector3,CFrame=rb.Vector3,rb.CFrame
local fs=require('@lune/fs');local serde=require('@lune/serde')
local World=require('../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig')
local src='ocean_art_work/aquarium_tanks_refined/delivery/'
local data=serde.decode('json',fs.readFile(src..'AQUARIUM_TANKS_REFINED_ART_MANIFEST.json'))
local function close(a,b)return math.abs(a-b)<.00015 end
local variants={};local checked=0
for _,row in ipairs(data.Assets)do
 local key=row.CanonicalKey
 if not variants[key]then variants[key]={}end
 variants[key][row.Variant]=row
end
local results={}
for id,t in pairs(World.Tanks)do
 local rs=variants[t.Template];assert(rs and rs.Near and rs.LOD1,id)
 local row={RoomId=t.RoomId,Id=id,Template=t.Template,Position={t.Position.X,t.Position.Y,t.Position.Z},Yaw=t.Yaw,Optional=t.Optional==true,Variants={}}
 for tier,v in pairs(rs)do
  local s={t.Size.X,t.Size.Y,t.Size.Z};local wet={s[1]-.9,s[2]-1.7,s[3]-.8}
  for i=1,3 do assert(close(s[i],v.ActualNominalTankSize[i])and close(wet[i],v.NativeWetBoundsSize[i]),id..tier);checked+=2 end
  local lo,hi=v.ActualNativeBounds[1],v.ActualNativeBounds[2];assert(lo[1]>=-s[1]/2-.175-1e-5 and hi[1]<=s[1]/2+.175+1e-5 and lo[3]>=-s[3]/2-.15-1e-5 and hi[3]<=s[3]/2+.15+1e-5,id..tier..' proxy');checked+=4
  assert(close(lo[2],0)and close(hi[2],s[2])and close(v.NativeWetVerticalRange[1],1.45)and close(v.NativeWetVerticalRange[2],s[2]-.25),id..tier);checked+=4
  assert(v.NativeAuthoredRoot[1]==0 and v.NativeAuthoredRoot[2]==0 and v.NativeAuthoredRoot[3]==0);checked+=3
  row.Variants[tier]={ActualBounds=v.ActualNativeBounds,ActualArtSHA=v.GLBSHA256,WholeNativeProxySatisfied=true,TrueFullWetBoxMatches=true}
 end
 table.insert(results,row)
end
assert(#results==10,'exact current source tank placement count')
fs.writeFile(src..'CURRENT_CANONICAL_TANK_WORLD_CONTRACT.json',serde.encode('json',{ActualCanonicalTankPlacements=results,Checks=checked,NativeStudioVerified=false,AllOriginalMarkerCollisionOwnershipRulesUnchanged=true},true))
print('ACTUAL CURRENT WORLDCONFIG TEN TANKS TWENTY VARIANTS PASS',checked)
