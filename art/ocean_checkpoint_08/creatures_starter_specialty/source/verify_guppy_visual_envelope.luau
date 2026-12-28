-- Actual existing GUPPY capture geometry benchmark. New candidates are NOT
-- active in catalogue, spawns, economy, specimen eligibility or rewards.
local fs=require("@lune/fs");local serde=require("@lune/serde");local rb=require("@lune/roblox")
local C=require("../../../ocean_v12_ambient_integrated/src/subcapture/CaptureRules")
local Catalog=require("../../../ocean_v12_ambient_integrated/src/subcapture/CreatureCatalog")
local frameId="GUPPY-01";local device=C.Device(frameId)
local keys={{"PEAPUFFER","Fish_PeaPuffer_A"},{"BUTTERFLYFISH","Fish_FreshwaterButterflyfish_A"},{"PENCILFISH","Fish_DwarfPencilfish_A"},{"PEACOCKGUDGEON","Fish_PeacockGudgeon_A"},{"SPARKLINGGOURAMI","Fish_SparklingGourami_A"},{"BLACKSKIRTTETRA","Fish_BlackSkirtTetra_A"}}
local function read(p)return serde.decode("json",fs.readFile(p))end
local checks=0;local rows={};local function ck(v,m)checks+=1;assert(v,m)end
local minRadius=math.min(device.Radius.X,device.Radius.Y,device.Radius.Z);local size=Catalog.Scale("Large");ck(size==1.18,"actual existing Large visual factor")
local pose=rb.CFrame.new(0,0,0);local aim=C.DefaultAim(frameId);ck(C.ValidateAim(frameId,aim),"actual valid source default aim")
local volume=C.ToWorld(pose,aim,device,nil,1);ck(volume.Kind=="Ellipsoid"and volume.Radius.X==device.Radius.X and volume.Radius.Y==device.Radius.Y and volume.Radius.Z==device.Radius.Z,"exact actual source volume")
for _,q in ipairs(keys)do
 local species,key=q[1],q[2];ck(Catalog.Get(species)==nil and not Catalog.IsEncounterEnabled(species),"candidate is not an actual live species "..species)
 for _,suffix in ipairs({"","_LOD1","_LOD2"})do
  local stem=key..suffix;local d="ocean_art_work/creatures_starter_specialty/models/"..key.."/"..stem
  local mesh=read(d.."_Verification.json");local runtime=read(d.."_RuntimeMotion_Verified.json")
  ck(mesh.sha256==runtime.sha256 and mesh.cleanBlenderReimport and runtime.poses==320 and runtime.nativeStudioVerified==false,"actual exact raw shape and motion evidence")
  local radius=math.max(mesh.max_animated_radius,runtime.maxSampledRadius)*size
  ck(radius<=minRadius+1e-4,stem.." largest sampled actual raw visual radius exceeds smallest true source capture axis")
  for y=0,8 do local b=math.pi*y/8 for x=0,15 do local a=2*math.pi*x/16;local p=volume.Center+rb.Vector3.new(radius*math.sin(b)*math.cos(a),radius*math.cos(b),radius*math.sin(b)*math.sin(a));ck(C.InVolume(volume,p),stem.." real canonical source volume sampled enclosing visual sphere") end end
  table.insert(rows,{SpeciesArtOnly=species,Model=stem,RawSHA256=mesh.sha256,OriginalSourceAuthoredMotionMaxRadius=mesh.max_animated_radius,ActualCurrentFallbackMotionMaxRadius=runtime.maxSampledRadius,LargestExistingVisualScale=size,ScaledActualSampledEnclosingSphere=radius,TrueCurrentSmallestGuppyVolumeRadius=minRadius,MeasuredExtraVisualClearance=minRadius-radius,NoActiveCatalogOrCaptureClaim=true})
 end
end
fs.writeFile("ocean_art_work/creatures_starter_specialty/reports/GUPPY_VISUAL_GEOMETRY_SOURCE_PROOF.json",serde.encode("json",{Checks=checks,Rows=rows,CurrentGuppyDevice={Kind=device.Kind,Radius={device.Radius.X,device.Radius.Y,device.Radius.Z}},Scope="Real current capture geometry sample benchmark only, candidate art unintegrated. No eligibility, stats, gameplay, capture, native import, or catalogue implementation inferred.",NativeVerified=false},true))
print("ACTUAL SPECIALTY GUPPY VISUAL BENCHMARK PASS",checks,#rows)
