-- Source-exact manifest + native-shaped fixture. Mesh IDs below are deliberately
-- synthetic in the isolated test only; no imported/published asset is claimed.
local rb=require("@lune/roblox")
local fs=require("@lune/fs"); local luau=require("@lune/luau")
local V,CF=rb.Vector3,rb.CFrame
local Rows=require("../src/subcapture/CreatureArtManifest")
local Art=require("../src/subcapture/CreatureArtTemplates")
local Motion=require("../src/subcapture/CreatureMotion")
local Catalog=require("../src/subcapture/CreatureCatalog")
local Rules=require("../src/subcapture/CreatureRules")
local Reaction=require("../src/subcapture/CreatureReactionVfxRules")
local Boss=require("../src/subcapture/MiremawRules")
local n=0;local function check(b,m)n+=1;assert(b,m or tostring(n))end
local serial=0
local Class={}
Class.__index=function(self,k)
 if k=="WorldCFrame" then
  return if self.Class=="Bone"then ((if self.Parent.Class=="Bone"then self.Parent.WorldCFrame else self.Parent.CFrame)*self.CFrame)else nil
 elseif k=="TransformedWorldCFrame"then
  return if self.Class=="Bone"then ((if self.Parent.Class=="Bone"then self.Parent.TransformedWorldCFrame else self.Parent.CFrame)*self.CFrame*self.Transform)else nil
 end
 return Class[k]
end
function Class:IsA(kind)
 return kind==self.Class or(kind=="BasePart"and self.Class=="MeshPart")
end
function Class:GetAttribute(k)return self.Attr[k]end
function Class:SetAttribute(k,v)self.Attr[k]=v end
local readinessProfiling=false
local childCalls,childRows,descCalls,descRows=0,0,0,0
function Class:GetChildren()
 local out=self.Children
 if readinessProfiling then childCalls+=1;childRows+=#out end
 return out
end
function Class:GetDescendants()
 local out={}
 local function visit(x)for _,y in ipairs(x.Children)do table.insert(out,y);visit(y)end end
 visit(self)
 if readinessProfiling then descCalls+=1;descRows+=#out end
 return out
end
function Class:GetPivot()return self.Pivot end
function Class:PivotTo(cf)
 for _,v in ipairs(self.Children)do if v.Class=="MeshPart"then v.CFrame=cf*self.Pivot:ToObjectSpace(v.CFrame)end end
 self.Pivot=cf
end
function Class:Destroy()self.Parent=nil end
function Class:GetBoundingBox()return self.Pivot*CF.new(self.Source.Center*self.Scale),self.Source.Size*self.Scale end
local function node(kind,name,parent)
 local t=setmetatable({Class=kind,Name=name,Parent=parent,Attr={},Children={},Transform=CF.new()},Class)
 if parent then table.insert(parent.Children,t)end;return t
end
local function build(key,root,scale,parent)
 local expected=assert(Rows[key]);local m=node("Model",key,parent)
 m.Pivot=root;m.Source=expected;m.Scale=scale
 local ids={};local parts={}
 for _,name in ipairs(expected.Meshes)do
  serial+=1
  local leaf=node("MeshPart",name,m);parts[name]=leaf
  leaf.MeshId="rbxassetid://"..(900000000+serial);leaf.HasSkinnedMesh=true
  ids[name]=leaf.MeshId
  local bounds=expected.MeshBounds[name]
  leaf.Size=bounds.Size*scale;leaf.CFrame=root*CF.new(bounds.Center*scale)
  local by={}
  local function add(name2)
   if by[name2]then return by[name2]end
   local spec=expected.Joints[name2];local parentBone=if spec.Parent==""then leaf else add(spec.Parent)
   local b=node("Bone",name2,parentBone);by[name2]=b
   -- Rest world position from the exact GLB. Deliberately arbitrary local
   -- orthonormal rest orientations prove measured axis binding doesn't
   -- depend on a Blender euler heuristic.
   local world=root*CF.new(spec.Position*scale)*CF.Angles(.12,-.31,.22)
   b.CFrame=(if parentBone.Class=="Bone"then parentBone.WorldCFrame else parentBone.CFrame):ToObjectSpace(world)
   return b
  end
  for nm in pairs(expected.Joints)do add(nm)end
  leaf.Joints=by
 end
 return m,ids,parts
end
local function stamp(m,ids,parts)
 m:SetAttribute("TT_CreatureArtVerified",true);m:SetAttribute("TT_CreatureArtSourceSHA256",m.Source.SHA);m:SetAttribute("TT_CreatureArtAxis","AuthorPosX")
 for name,leaf in pairs(parts)do leaf:SetAttribute("TT_CreatureArtMeshId",ids[name])end
end
local registry=node("Folder","CreatureTemplates")
local count=0
for key,row in pairs(Rows)do
 count+=1
 for _,scale in ipairs({.25,1,3.5})do
  local root=CF.new(612,-84,-219)*CF.Angles(.25,1.1,.15)
  local m,ids,parts=build(key,root,scale,if scale==1 then registry else nil)
  local legacy=assert(Art.Validate(m,key));check(legacy.Mode=="Legacy"and not legacy.BossExtras,"unattested historical geometry not promoted")
  local preflight=assert(Art.VerifyNativeImport(m,key,ids));check(preflight.Mode=="Approved"and preflight.Key==key and preflight.SourceSHA==row.SHA,"actual read-only operator proof")
  check(m:GetAttribute("TT_CreatureArtVerified")==nil,"operator preflight does not stamp/publish")
  local wrong=table.clone(ids);wrong[row.Meshes[1]]="rbxassetid://0"
  check(not Art.VerifyNativeImport(m,key,wrong),"not an actual positive native ID")
  stamp(m,ids,parts)
  local verified=assert(Art.Validate(m,key));check(verified.Mode=="Approved"and verified.LeafCount==#row.Meshes and math.abs(verified.NativeLength-row.Size.X*scale)<.005,"actual source-aligned bounds")
  local rig=Motion.Bind(m,verified)
  check(not rig.Overflow and #rig.Entries==12*#row.Meshes and rig.VisualRadius>0,"actual standard body/fin names")
  local extra=if row.Family=="Creature_Miremaw_A"then 4 else 0
  check(#rig.ExtraEntries==extra,"boss-only exact optional joints")
  local ordinary=Motion.Bind(m,legacy);check(#ordinary.ExtraEntries==0,"legacy extras disabled even if coincident names")
  local yes,writes=Motion.Apply(rig,if extra>0 then "MIREMAW"else "PEBBLEFIN",100,1.1,"ACTIVE",1.5,false,false,30,{Mode="ACTIVE",Progress=.5})
  check(yes and writes==#rig.Entries+extra,"bounded pose writes")
  local yes2,writes2=Motion.Apply(rig,if extra>0 then "MIREMAW"else "PEBBLEFIN",100,1.1,"ACTIVE",1.5,false,false,30,{Mode="ACTIVE",Progress=.5})
  check(yes2 and writes2==0,"same-tick duplicate suppression")
  if extra>0 then
   local p=m.Pivot:PointToWorldSpace(row.Joints.PlateAnchor_01.Position*scale)
   check(Motion.BossPlateAligned(rig,0,p,.15),"both actual fixed plate anchors aligned")
   check(not Motion.BossPlateAligned(rig,1,p,.15),"the other plate is not substituted")
   check(not Motion.BossPlateAligned(rig,0,p+V.new(2,0,0),.15),"proxy/incorrect point never verified")
   local jaw={}
   for _,e in ipairs(rig.ExtraEntries)do
    if e.Kind=="Jaw"then table.insert(jaw,e.Bone.Transform)end
   end
   check(#jaw==2 and (jaw[1].RightVector-jaw[2].RightVector).Magnitude<.001,"actual dual leaf synchronized jaw")
   Motion.Apply(rig,"MIREMAW",100,1.1,"ACTIVE",1.5,false,false,30,nil)
   for _,e in ipairs(rig.ExtraEntries)do check(e.Bone.Transform==e.Base or (e.Bone.Transform.RightVector-e.Base.RightVector).Magnitude<.0001,"stale pose resets same tick")end
  end
  check(Motion.Reset(rig)==#rig.Entries+extra,"all cloned transforms restore")
  -- Adversarial actual metadata and measured native shape.
  local leaf=parts[row.Meshes[1]]
  local id=leaf.MeshId;leaf.MeshId="rbxassetid://8888888";check(not Art.Validate(m,key),"native MeshId replacement fails closed");leaf.MeshId=id
  leaf.HasSkinnedMesh=false;check(not Art.Validate(m,key),"actual engine skin flag required");leaf.HasSkinnedMesh=true
  m:SetAttribute("TT_CreatureArtSourceSHA256",string.rep("0",64));check(not Art.Validate(m,key),"wrong source SHA fails closed");m:SetAttribute("TT_CreatureArtSourceSHA256",row.SHA)
  m:SetAttribute("TT_CreatureArtAxis","RuntimeNegZ");check(not Art.Validate(m,key),"wrong axis fails closed");m:SetAttribute("TT_CreatureArtAxis","AuthorPosX")
  local original=leaf.Joints.Head.CFrame;leaf.Joints.Head.CFrame=original*CF.new(.1*row.Size.X*scale,0,0)
  check(not Art.Validate(m,key),"shifted exact source skeleton fails closed");leaf.Joints.Head.CFrame=original
  leaf.Joints.Head.Transform=CF.Angles(.1,0,0);check(not Art.Validate(m,key),"preposed import rejected");leaf.Joints.Head.Transform=CF.new()
  local originalSize=leaf.Size;leaf.Size=originalSize*V.new(1,.65,1);check(not Art.Validate(m,key),"wrong native leaf proportions rejected");leaf.Size=originalSize
  check(Art.Validate(m,key)~=nil,"clean native template recovers after fixture restoration")
 end
end
check(count==24 and #Catalog.TemplateKeys()==21,"eight authored models; only seven existing canonical species")
check(Catalog.Get("ZEBRAANGELFISH")~=nil and not Catalog.IsEncounterEnabled("ZEBRAANGELFISH"),"backward-readable optional extension art does not become a default capture target")
check(Art.Readiness(registry,Catalog.TemplateKeys(),true),"all 21 explicit attested variants")
check(Art.Readiness(registry,Catalog.TemplateKeys(),false),"production structural template readiness")

-- Compare the complete, real native-shaped source fixtures against the
-- old readiness algorithm. Count direct-child and descendant work rather
-- than treating host Lune runtime as native device performance.
local canonicalKeys=Catalog.TemplateKeys()
readinessProfiling=true
local function legacyReadiness(folder,keys,approvedOnly)
 local unavailable,exists,requested={},{},{}
 for _,key in ipairs(keys)do
  requested[key]=true
  local source,capability=Art.Find(folder,key)
  if not source or(approvedOnly and capability.Mode~="Approved")then unavailable[#unavailable+1]=key else exists[key]=true end
 end
 if not approvedOnly then
  local full={}
  for _,key in ipairs(unavailable)do
   local base=key:gsub("_LOD[12]$","")
   if not (requested[base]and requested[base.."_LOD1"]and requested[base.."_LOD2"]and (exists[base]or exists[base.."_LOD1"]or exists[base.."_LOD2"]))then full[#full+1]=key end
  end
  unavailable=full
 end
 return #unavailable==0,unavailable
end
local function resetProfile()childCalls,childRows,descCalls,descRows=0,0,0,0 end
local function parity(folder,keys,approvedOnly)
 resetProfile()
 local before,oldMissing=legacyReadiness(folder,keys,approvedOnly)
 local prior={childCalls,childRows,descCalls,descRows}
 resetProfile()
 local after,newMissing=Art.Readiness(folder,keys,approvedOnly)
 check(before==after and table.concat(oldMissing,",")==table.concat(newMissing,","),"fresh readiness parity and missing-key order")
 check(descCalls==prior[3] and descRows==prior[4],"every native descendant inspection retained")
 return prior,{childCalls,childRows,descCalls,descRows}
end
local prior,after=parity(registry,canonicalKeys,true)
check(prior[1]==21 and prior[2]==504 and after[1]==1 and after[2]==24,"exact full registry lookup budget")
check(prior[3]==45 and prior[4]==756,"all actual native-shaped descendant checks retained")
parity(registry,canonicalKeys,false)
local targetKey=canonicalKeys[1]
local target=assert(Art.Find(registry,targetKey))
local originalSHA=target:GetAttribute("TT_CreatureArtSourceSHA256")
target:SetAttribute("TT_CreatureArtSourceSHA256",string.rep("0",64))
parity(registry,canonicalKeys,true);parity(registry,canonicalKeys,false)
target:SetAttribute("TT_CreatureArtSourceSHA256",originalSHA)
target.Name=string.lower(targetKey);parity(registry,canonicalKeys,true);target.Name=targetKey
local duplicate=node("Model",targetKey,registry)
parity(registry,canonicalKeys,true);parity(registry,canonicalKeys,false)
check(table.remove(registry.Children)==duplicate);duplicate.Parent=nil
parity(registry,canonicalKeys,true)
local leaf
for _,part in ipairs(target:GetChildren())do if part:IsA("MeshPart")then leaf=part;break end end
local originalId=leaf.MeshId;leaf.MeshId="rbxassetid://8888888"
parity(registry,canonicalKeys,true);leaf.MeshId=originalId
local originalSize=leaf.Size;leaf.Size=originalSize*V.new(1,.65,1)
parity(registry,canonicalKeys,true);leaf.Size=originalSize
parity(registry,canonicalKeys,true)
local replacement,newIds,newParts=build(targetKey,CF.new(),1,nil);stamp(replacement,newIds,newParts)
local targetSlot=assert(table.find(registry.Children,target))
registry.Children[targetSlot]=replacement;replacement.Parent=registry;target.Parent=nil
parity(registry,canonicalKeys,true)
check(Art.Find(registry,targetKey)==replacement,"fresh registry replacement selected")
registry.Children[targetSlot]=target;target.Parent=registry;replacement.Parent=nil
local emptyPrior,emptyAfter=parity(registry,{},true)
check(emptyPrior[1]==0 and emptyAfter[1]==0,"empty readiness doesn't scan registry")
parity(registry,{"Unknown","Fish_Pebblefin_A","Unknown"},true)
parity(nil,canonicalKeys,true)
readinessProfiling=false
print("PASS creature readiness registry: 21 scans/504 names -> 1 scan/24 names; identical 45 descendant scans/756 nodes")
local missing=node("Folder","Missing");check(not Art.Readiness(missing,Catalog.TemplateKeys(),true));check(not Art.Resolve(missing,"Fish_Pebblefin_A",0))
local legacyOnly=node("Folder","Legacy")
local lm=build("Fish_Pebblefin_A",CF.new(),1,legacyOnly)
local candidate,meta=Art.Resolve(legacyOnly,"Fish_Pebblefin_A",2);check(candidate==lm and meta.Mode=="Legacy","explicit legacy near fallback for absent LOD")
local low,lowIds,lowParts=build("Fish_Pebblefin_A_LOD1",CF.new(),1,legacyOnly);stamp(low,lowIds,lowParts)
local chosen,cap=Art.Resolve(legacyOnly,"Fish_Pebblefin_A",0);check(chosen==low and cap.Mode=="Approved","approved variant preferred before legacy")
node("Model","Fish_Pebblefin_A_LOD1",legacyOnly);check(not Art.Find(legacyOnly,"Fish_Pebblefin_A_LOD1"),"duplicate exact names rejected")
node("Script","ForbiddenDescendant",lm);check(not Art.Validate(lm,"Fish_Pebblefin_A"),"no executable clone")
-- Actual accepted server boss telegraph / active / private beat validation.
local now=100
local uid=25;local actor={UserId=uid,OwnerUserId=uid,Generation=1,VehicleId="actual-fixture",ExpeditionId="actual-trip",Phase="Flight",Position=V.new(5,-76,-7),WaterType="Freshwater",Speed=1}
local e=Rules.New({Id="boss",SpeciesId="MIREMAW",ZoneId="DeepGrotto",Position=V.new(0,-78,0),Center=V.new(0,-78,0),HalfExtents=V.new(60,20,60),SizeClass="Standard",Seed=51},now-.1)
e.NextAttackAt=now
local cb={Clear=function()return true end,ValidPosition=function()return true end,Damage=function()return true end,Hold=function()return true end,HoldMotion=function()return true end}
Rules.Step(e,now,actor,function()return actor end,cb)
local tel=e.Telegraph;check(tel~=nil and e.State=="TELL")
local snapshot=Rules.Snapshot(e)
local row=assert(Reaction.Describe(snapshot,now+.4,uid,actor.Position,e.Position,actor))
check(Motion.BossPose(snapshot.State,row,true,false).Mode=="TELL","accepted warning articulates")
check(Motion.BossPose(snapshot.State,row,false,false)==nil,"stale warning neutral")
check(Motion.BossPose(snapshot.State,row,true,true)==nil,"retrieval does not fake jaw grabbing")
check(Motion.BossPose("ACTIVE",row,true,false)==nil,"clock can't promote TELL to ACTIVE")
local late=Reaction.Describe(snapshot,tel.ActiveAt+.1,uid,actor.Position,e.Position,actor)
check(late and late.Mode=="TELL"and Motion.BossPose(snapshot.State,late,true,false).Mode=="TELL","no predicted attack despite elapsed clock")
while now<tel.ActiveAt-.1 do now+=.10;Rules.Step(e,now,actor,function()return actor end,cb)end
now=tel.ActiveAt+.02;Rules.Step(e,now,actor,function()return actor end,cb)
local actual=Rules.Snapshot(e);local active=Reaction.Describe(actual,now,uid,actor.Position,e.Position,actor)
check(actual.State=="ACTIVE"and active and Motion.BossPose(actual.State,active,true,false).Mode=="ACTIVE","actual active receipt changes jaw pose")
for _,mode in ipairs({"CRUISE","RECOVERY","STUNNED","TELL","ACTIVE","Clamp","Lift","Roll","Dive","Release"})do
 for i=0,128 do
  local p=i/128;local a,b=Motion.BossAngles(i*.133,1.2,{Mode=mode,Progress=p},false)
  local ar,br=Motion.BossAngles(i*.133,1.2,{Mode=mode,Progress=p},true)
  check(a>=0 and a<=math.rad(6)+.00001 and math.abs(b)<=math.rad(2.5)+.00001,"envelope")
  check(math.abs(ar-.7*a)<.000001 and math.abs(br-.7*b)<.000001,"reduced motion")
 end
end
local a,b=Motion.BossAngles(103,1,nil,false);check(a==0 and b==0,"invalid/stale cue exact neutral")
-- Load the actual client draw method, with the source-derived approved
-- dual-skin fixture and actual authoritative Rules snapshots. The only
-- simulated operations are native shape/camera/part and bone writes.
actor.FrameId="KRAKEN-04";actor.WorldSessionId="actual-world";actor.Pose=CF.new(actor.Position)
local ns={WaitForChild=function(_,k)return k end}
local ws={CurrentCamera={CFrame=CF.new(actor.Position)}}
function ws:GetServerTimeNow()return now end
function ws:GetAttribute(k)return if k=="TT_V12WorldSessionId"then actor.WorldSessionId else nil end
local player={UserId=uid,GetAttribute=function()return nil end}
local services={ReplicatedStorage={WaitForChild=function()return ns end},RunService={},Workspace=ws,UserInputService={},GuiService={ReducedMotionEnabled=false},Players={LocalPlayer=player}}
local modules={
 CaptureRules=require("../src/subcapture/CaptureRules"),CreatureCatalog=Catalog,CreatureArtTemplates=Art,CreatureMotion=Motion,
 AquariumCatalog=require("../src/aquarium/AquariumCatalog"),CreatureVfxClient={},CreatureReactionVfxClient={},CreatureReactionVfxRules=Reaction,
 CreatureVfxTiming=require("../src/subcapture/CreatureVfxTiming"),ArcadeControlRules=require("../src/subcapture/ArcadeControlRules"),
 SubmarinePodPresentation={},VisualFrustum=require("../src/overhaul_world/VisualFrustum")}
local Client=luau.load(fs.readFile("src/subcapture/SubCaptureClient.luau"),{environment={game={GetService=function(_,k)return services[k]end},require=function(k)return assert(modules[k],k)end,
 CFrame=CF,Vector3=V,Vector2=rb.Vector2,Color3=rb.Color3}})()
local folder=node("Folder","ClientPresentation")
local m,ids,parts=build("Creature_Miremaw_A",CF.new(e.Position),60/Rows.Creature_Miremaw_A.Size.X,folder)
stamp(m,ids,parts);local bossCapability=assert(Art.Validate(m,m.Name));local rig=Motion.Bind(m,bossCapability)
local partList={};for _,p in pairs(parts)do p.LocalTransparencyModifier=0;table.insert(partList,p)end
local x={Model=m,Rig=rig,Parts=partList,Template=true,Art=bossCapability,MotionPhase=1.2,LOD=0,Highlight={},Snapshot=actual}
local lastRows={};local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return {}end},
 State={},Folder=folder,Visuals={[e.Id]=x},RemoteRoots={},PodVisuals={},SonarBlips={},SonarRing={},SnapRing={},GuideRing={},Volume={},Anchor={},Tether={},PlateLight={Enabled=false},
 ObservedExpedition=actor.ExpeditionId,ControlVfx={Update=function()end},EncounterVfx={Update=function(_,rows)lastRows=rows end},_syncPods=function()end,_publish=function()end},Client)
local function setSnapshot(s,t)
 x.Snapshot=s
 c.State={SessionId=actor.ExpeditionId,ExpeditionId=actor.ExpeditionId,FrameId=actor.FrameId,WorldSessionId=actor.WorldSessionId,ServerTime=t,Phase="IDLE",Target=s}
end
setSnapshot(actual,now);c:_draw()
check(rig.BossMode=="ACTIVE" and #lastRows>0,"actual client accepted active hit visual pose")
now+=.57;c:_draw();check(rig.BossMode==nil and #lastRows==0,"actual client stale packet clears optional attack cue")
for _,v in ipairs(rig.ExtraEntries)do check((v.Base.RightVector-v.Bone.Transform.RightVector).Magnitude<.0001 and (v.Base.UpVector-v.Bone.Transform.UpVector).Magnitude<.0001,"actual client resets optional transforms")end
-- Advance actual server rules until recovery, no forged capture success.
Rules.Step(e,now,actor,function()return actor end,cb)
while e.State~="RECOVERY"and now<tel.EndsAt+2 do now+=.1;Rules.Step(e,now,actor,function()return actor end,cb)end
check(e.State=="RECOVERY","real accepted recovery")
local recovery=Rules.Snapshot(e);recovery.AnchorPoint=Boss.AnchorPoint(e)
setSnapshot(recovery,now);c:_draw()
check(c.Anchor.CFrame.Position==recovery.AnchorPoint and c.Anchor.Transparency==.25,"exact server plate marker unchanged")
check(c.PlateLight.Enabled==true,"approved visible plate gets optional light")
local fake=table.clone(recovery);fake.AnchorPoint=recovery.AnchorPoint+V.new(2,0,0)
setSnapshot(fake,now);c:_draw();check(not c.PlateLight.Enabled and c.Anchor.CFrame.Position==fake.AnchorPoint,"bad art alignment cannot move server marker or add plate light")
setSnapshot(recovery,now);c:_draw();now+=.60;c:_draw();check(not c.PlateLight.Enabled,"old accepted plate never keeps optional light")
x.Art={Mode="Legacy"};setSnapshot(recovery,now);c:_draw();check(not c.PlateLight.Enabled and c.Anchor.Transparency==.25,"legacy exact server cue without pretending approved material")
print("V12 actual source creature rig contract: "..n.." assertions / 24 exact templates / 3 native fixture scales each")

-- Missing or invalid optional art cannot block the validated family. Strict
-- approval and explicit single-key checks still require all requested names.
local baseKey=canonicalKeys[1];local base=assert(Art.Find(registry,baseKey))
local optional1=assert(Art.Find(registry,baseKey.."_LOD1"));local optional2=assert(Art.Find(registry,baseKey.."_LOD2"))
local old1,old2=optional1.Name,optional2.Name;optional1.Name="NotRequestedLOD1";optional2.Name="NotRequestedLOD2"
check(Art.Readiness(registry,canonicalKeys,false),"validated near covers optional missing LODs")
check(not Art.Readiness(registry,canonicalKeys,true),"strict approved tier bundle remains fail-closed")
check(not Art.Readiness(registry,{baseKey.."_LOD1"},false),"explicit requested individual tier remains strict")
base.Name="NotRequestedNear";check(not Art.Readiness(registry,canonicalKeys,false),"all three family variants absent must block")
optional1.Name=old1;check(Art.Readiness(registry,canonicalKeys,false),"exact validated LOD1 can cover absent near")
base.Name=baseKey;optional2.Name=old2
print("PASS optional creature visual family readiness regression")
