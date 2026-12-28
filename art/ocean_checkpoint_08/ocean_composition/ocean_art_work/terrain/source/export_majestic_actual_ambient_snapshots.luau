-- Exact retained native-shaped deterministic ambient school source. Preview
-- specifies admitted actor+camera poses. No new ecology/capture entities.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau")
local serde=require("@lune/serde");local V,CF=rb.Vector3,rb.CFrame
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local manifest=require("../../../ocean_v12_ambient_integrated/src/underwater/UnderwaterAssetManifest")
local input=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/majestic_review_views_final_candidate.json"))
local base="ocean_v12_ambient_integrated/src/"
local raw=fs.readFile(base.."overhaul_world/AmbientSchoolPresentation.luau")
local a=assert(string.find(raw,"local sites={",1,true));local b=assert(string.find(raw,"function P.new(",a,true))
local sites=luau.load(string.sub(raw,a,b-1).."\nreturn sites",{environment={Vector3=V}})()
-- Only source-certified OPTIONAL decorative proposals for preview. The real
-- retained runtime source isn't modified or activated; same CanShow and
-- full actual SiteEnvelope, original exact caps and actual LOD model scale.
local optional=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/OptionalNewAmbientSchoolSites.json")).Proposals
for _,q in ipairs(optional)do table.insert(sites,{Id=q.Id,Zone=q.Zone,Species=q.Species,Seed=q.Seed,Home=V.new(q.Home[1],q.Home[2],q.Home[3]),Half=V.new(q.Half[1],q.Half[2],q.Half[3]),Scale=q.Scale,Key=q.Key,DepthMin=q.DepthMin,DepthMax=q.DepthMax,Floor=q.Floor,Water=q.Water,Optional=true})end
local school=luau.load(fs.readFile(base.."underwater/UnderwaterFishSchool.luau"),{environment={Vector3=V,CFrame=CF,Color3=rb.Color3,script={Parent={WaitForChild=function(_,name)return name end}},require=function()return manifest end}})()
local P=luau.load(raw,{environment={Vector3=V,CFrame=CF,script={Parent={WorldConfig="WorldConfig",VisualFrustum="VisualFrustum"}},require=function(name)return if name=="WorldConfig"then W else {} end}})()
local function from(t)return V.new(t[1],t[2],t[3])end
local function arr(v)return {v.X,v.Y,v.Z}end
local function dtSim(spec,cp,ticks)local s=school.new(spec);for i=1,ticks do s:update(1/30,cp,nil)end;return s end
local bodies={GUPPY={Depth=60,Water={Freshwater=true},BodySize=V.new(6.5,6,12)},MANTA={Depth=75,Water={Saltwater=true},BodySize=V.new(11,4.6,14)},TORTOISE={Depth=90,Water={Freshwater=true,Brackish=true},BodySize=V.new(12,8,17)},KRAKEN={Depth=160,Water={Freshwater=true,Saltwater=true},BodySize=V.new(12,8,20),DeepPressure=true}}
local cameras={};local envelopeRows={};local n=0;local groupN=0
for _,view in ipairs(input.Views)do
 local cp,actor=from(view.Camera),from(view.Actor)
 local frame=bodies[view.Frame];local allowed,reason=W.CanOccupy(frame,actor,W.LevelHullExtent(frame));assert(allowed,view.Name.." actual actor not admitted "..tostring(reason))
 local zone=W.RegionAt(cp);assert(zone,view.Name.." actual camera water")
 local candidate={}
 for _,s in ipairs(sites)do
  local model=input.AmbientModelBounds[s.Key];assert(model)
  local size=from(model.SizeRoblox);local desired=s.Scale*(if s.Key=="Fish_Needlefin_A"then 2.5 else 2)
  local scale=desired/size.X;local body=(size*scale).Magnitude*.5
  local spec={id=s.Id,zoneId=s.Zone,species=s.Species,seed=s.Seed,home=s.Home,halfExtents=s.Half,count=6,minDepth=s.DepthMin,maxDepth=s.DepthMax,floorY=s.Floor,stepHz=8,fleeRadius=38}
  local sim=dtSim(spec,cp,135);local radius,h,vv=0,0,0
  for i=1,6 do
   local off,amp=sim.offAt[i],sim.offAmp[i]
   radius=math.max(radius,off.Magnitude+amp*1.03+body);h=math.max(h,math.sqrt(off.X^2+off.Z^2)+amp*.97+body);vv=math.max(vv,math.abs(off.Y)+amp*.35+body)
  end
  local safe,envelope=P.SiteEnvelope(s,h,vv)
  if safe then envelopeRows[s.Id]={Id=s.Id,Home=arr(s.Home),Half=arr(envelope.Half),MinY=envelope.MinY,MaxY=envelope.MaxY,Radius=radius,Scale=scale,Key=s.Key}end
  -- Actual _scan initial new-entry gate is radius14; then measured actual
  -- group envelope and actor distance, no near-capture decoys.
  if safe and s.Water==zone.WaterType and P.CanShow(s.Home,cp,actor,false,14) and P.CanShow(sim:getCenter(),cp,actor,false,radius)then
   table.insert(candidate,{Site=s,Sim=sim,D=(sim:getCenter()-cp).Magnitude,Radius=radius,Scale=scale,Envelope=envelope})
  end
 end
 table.sort(candidate,function(x,y)return x.D<y.D end)
 local out={Name=view.Name,Camera=view.Camera,Actor=view.Actor,Target=view.Target,Frame=view.Frame,ActualActorOccupancy=true,CameraRegion=zone.Id,Groups={},Fish={}}
 for j=1,math.min(3,#candidate)do
  local q=candidate[j];local S=q.Site
  table.insert(out.Groups,{Id=S.Id,OptionalSourcePreviewOnly=S.Optional==true,Center=arr(q.Sim:getCenter()),VisualRadius=q.Radius,ActorDistance=(q.Sim:getCenter()-actor).Magnitude,CameraDistance=q.D,Scale=q.Scale});groupN+=1
  for i=1,6 do
   local c=q.Sim:getFishTransform(i,input.SnapshotSeedTime)*CF.Angles(0,math.pi/2,0)
   table.insert(out.Fish,{Id=S.Id.."_"..i,Template=S.Key,LOD=2,Position=arr(c.Position),Right=arr(c.RightVector),Up=arr(c.UpVector),Z=arr(c.ZVector),Scale=q.Scale,Kind=if S.Optional==true then "ActualOptionalSourceSchoolPreviewOnly" else "ActualSourceBackgroundSchoolVisualOnly"})
   n+=1
  end
 end
 table.insert(cameras,out)
 print(view.Name,"actual ambient groups",#out.Groups,"fish",#out.Fish)
end
fs.writeFile("ocean_art_work/terrain/source/majestic_actual_ambient_final_snapshots.json",serde.encode("json",{Scenes=cameras,ActualSiteEnvelopes=envelopeRows,ActualSchoolGroups=groupN,ActualFishSnapshots=n,SourceStatus="Same byte-identical retained source code, exact simulated six desktop members, original CanShow/SiteEnvelope and caps; optional source-certified decorative data preview-only and never active registered capture data."},true))
print("Actual ambient source snapshots",groupN,"groups",n,"visual fish rows, not simultaneous scene count")
