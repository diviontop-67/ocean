-- Native-shaped import fixture: every actual named GLB leaf, authored
-- rest center/orientation, two import axes, real Motor6D and Attachment
-- instances. Executes actual server Rig + local RigClient + Aim modules.
-- No claim this substitutes for Roblox Studio importing or streaming.
local rb=require("@lune/roblox")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require("../src/submarine/SubmarineVisualRig")
local Aim=require("../src/submarine/SubmarineAimPresentation")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local Client=require("../src/submarine/SubmarineRigClient")
local Rules=require("../src/subcapture/CaptureRules")
local checkCount=0
local function check(v,m)checkCount+=1;assert(v,m)end
local folder=Instance.new("Folder");folder.Name="V12Submarines"
local now=6000
local world={}
function world:FindFirstChild(name)return if name=="V12Submarines"then folder else nil end
function world:GetServerTimeNow()return now end
local disconnected=false
local run={PreSimulation={Connect=function(_,f)return{Disconnect=function()disconnected=true end}end}}
local client=Client.new(world,run)
local frames={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
local contexts={}
local function v(a)return Vector3.new(table.unpack(a))end
local function fixture(id,index,rawAxis)
 local d=Rig.Get(id);check(d and next(d.Meshes),"actual frozen named GLB mesh map")
 local carrier=Instance.new("Model");carrier.Name="Fixture"..index;carrier:SetAttribute("TT_V12FrameId",id)
 local uid=100+index;local vid="actual-native-fixture-"..index;local trip="world/fixture/"..index
 carrier:SetAttribute("TT_V12OwnerUserId",uid);carrier:SetAttribute("TT_V12VehicleId",vid);carrier:SetAttribute("TT_V12Generation",1)
 local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(17*index,-20,index*5)*CFrame.Angles(.16,-.2*index,.12);root.Parent=carrier;carrier.PrimaryPart=root
 local visual=Instance.new("Model");visual.Name="AuthoredVisual";visual:SetAttribute("TT_SubAxis",rawAxis)
 local sourceMarker=Instance.new("Part");sourceMarker.Name="SubRoot";sourceMarker.CFrame=CFrame.new(11,-4,8)*CFrame.Angles(.14,.38,-.07);sourceMarker.Parent=visual
 local raw=if rawAxis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 local parts={sourceMarker}
 -- Every mesh (static + moving), independent of GLTF empty node survival.
 for name,n in pairs(d.Meshes)do
  local p=Instance.new("MeshPart");p.Name=name;p.Size=v(n.Bounds.size)
  p.CFrame=sourceMarker.CFrame*raw*n.IdleRoot*CFrame.new(v(n.Bounds.center));p.Parent=visual;parts[#parts+1]=p
 end
 local ok=Rig.ValidateTemplate(visual,id);check(ok,"actual complete source fixture validates: "..id)
 local delta=Adapter.authorTransform(root.CFrame,sourceMarker.CFrame,rawAxis);check(delta~=nil,"one exact basis conversion")
 for _,p in ipairs(parts)do p.CFrame=delta*p.CFrame end -- same rigid transform as Studio Model:PivotTo
 visual.Parent=carrier;carrier.Parent=folder
 local bound,moving=Rig.Bind(root,visual,id);check(bound,"actual native named motor bind")
 local markers=0
 for name,node in pairs(d.Nodes)do
  if name=="CaptureMount"or name:match("^Hardpoint_[LR]$")or name:match("_SpecimenCenter$")or name:match("_BubbleExit$")or name:match("^Searchlight_")or name=="SonarPivot"or name=="HullStatus"or name=="TetherVisualAnchor"or name=="BossContainmentSocket"then
   local a=root:FindFirstChild(name)
   local e=if a and a:IsA("Attachment")then(a.CFrame.Position-node.IdleRoot.Position).Magnitude else math.huge
   check(e<.00015,"exact regenerated actual art marker "..name.." err="..tostring(e));markers+=1
  end
 end
 local ctx={Model=carrier,Root=root,RootStart=root.CFrame,Data=d,Id=id,MarkerCount=markers,Owner=uid,Vehicle=vid,Trip=trip}
 return ctx
end
for i,id in ipairs(frames)do contexts[i]=fixture(id,i,if i%2==1 then "AuthorPosX"else "RuntimeNegZ")end
local function step(dt,n)
 for _=1,n do now+=dt;client:Update(dt)end
end
local function state(c,phase,p,ending,mode)
 Rig.SetServerState(c.Model,{Phase=phase,PhaseStartedAt=now,PhaseEndsAt=ending or (now+.4),LocalAim=p,ExpeditionId=c.Trip,BossMode=mode},now)
end
for _,c in ipairs(contexts)do state(c,"IDLE",nil)end
step(.21,1)
local maxError,maxStep=0,0
local stepDetail=""
local function record(c,p)
 local diff=(p-c.Last).Magnitude
 if diff>maxStep then maxStep=diff;stepDetail=c.Id.." phase="..tostring(c.Model:GetAttribute("TT_V12VisualPhase")).." now="..tostring(now) end
 c.Last=p
end
local function motorProof(c)
 local x=client.Models[c.Model];check(x~=nil,"client bound actual model")
 local loc=x.Locals
 if x.Aim and (x.AimWeight or 0)>.001 then loc=Aim.Apply(x.Data,loc,x.Aim,x.AimWeight)end
 if loc.SonarPivot then
  if loc==x.Locals then loc=table.clone(loc)end
  loc.SonarPivot=x.Data.Nodes.SonarPivot.Poses.Idle*CFrame.Angles(0,x.SonarAngle or 0,0)
 end
 local composed=Rig.Compose(x.Data,loc)
 for name,e in pairs(x.Entries)do
  local actual=e.Rest*e.Motor.Transform
  local expected=composed[name]*e.Offset
  local err=(actual.Position-expected.Position).Magnitude;maxError=math.max(maxError,err)
  check(err<.00015 and (actual.LookVector-expected.LookVector).Magnitude<.0001,"actual native motor follows verified composed artist pose")
 end
 check((c.Root.CFrame.Position-c.RootStart.Position).Magnitude<1e-6 and (c.Root.CFrame.LookVector-c.RootStart.LookVector).Magnitude<1e-6,"client presentation never moves authoritative carrier")
 local markers=client:GetCaptureMarkers(c.Root,c.Vehicle,c.Owner)
 if x.Revision==c.Model:GetAttribute("TT_V12VisualRevision") then
  check(markers and (markers.CaptureContact.Position-(c.Root.CFrame*composed.CaptureContact).Position).Magnitude<.0002,
   "exact actual world composed device contact provider")
  check(markers.DualNet==false and not markers.NetContact and not markers.NetStow,"current actual rigs cannot claim an unbuilt dual net")
 else check(markers==nil,"new replicated phase before native pose update must not expose stale contact")end
 return composed.CaptureContact.Position
end
for _,c in ipairs(contexts)do
 local d=Rules.Device(c.Id);c.Aim=Vector3.new(2.0,d.NeutralY,-(d.MinForward+d.Reach)*.5)
 check(Rules.ValidateAim(c.Id,c.Aim),"server-approved fixture aim")
 state(c,"AIM",c.Aim,now+.40);c.Last=motorProof(c)
end
for i=1,30 do
 step(1/30,1)
 for _,c in ipairs(contexts)do
  local p=motorProof(c);record(c,p)
 end
end
for _,c in ipairs(contexts)do
 local x=client.Models[c.Model]
 check(x.AimWeight>.99,"actual client aim easing converges")
 local target=c.Aim+Vector3.new(-3,0,0);check(Rules.ValidateAim(c.Id,target),"second real allowed aim")
 local rev=c.Model:GetAttribute("TT_V12VisualRevision")
 state(c,"AIM",target,now+.4);check(c.Model:GetAttribute("TT_V12VisualRevision")==rev,"aim adjustment does not restart phase")
 c.Aim=target
end
for i=1,25 do step(1/30,1);for _,c in ipairs(contexts)do local p=motorProof(c);record(c,p) end end
for _,c in ipairs(contexts)do state(c,"DEPLOY",c.Aim,now+.50)end
for i=1,22 do step(1/30,1);for _,c in ipairs(contexts)do local p=motorProof(c);record(c,p) end end
for _,c in ipairs(contexts)do
 local x=client.Models[c.Model];check(x.Phase=="DEPLOY","actual server phase accepted")
 state(c,"CHALLENGE",c.Aim,now+3)
end
local function poseDistance(a,b)
 local d=0
 for name,cf in pairs(a)do local other=b[name];d+=(cf.Position-other.Position).Magnitude+(cf.LookVector-other.LookVector).Magnitude+(cf.UpVector-other.UpVector).Magnitude end
 return d
end
for i=1,31 do step(1/30,1);for _,c in ipairs(contexts)do local p=motorProof(c);record(c,p)end end
for _,c in ipairs(contexts)do
 local x=client.Models[c.Model]
 check(x.Phase=="CHALLENGE"and x.Grasp==nil,"pre-skill reservation cannot start closing/retrieval")
 check(poseDistance(x.Locals,Rig.Preset(c.Data,"AimOpen"))<.001,"pre-skill retains exact open artist pose")
 check(c.Model:GetAttribute("TT_V12VisualExpeditionId")==c.Trip,"exact current visual expedition identity")
 check(client:GetCaptureMarkers(c.Root,"wrong-vehicle",c.Owner)==nil and client:GetCaptureMarkers(c.Root,c.Vehicle,c.Owner+99)==nil,"foreign vehicle or owner no moving marker")
 state(c,"RETRIEVING",c.Aim,now+Rules.Device(c.Id).Retrieve)
end
local seenGrasp={}
for i=1,70 do
 step(1/60,1)
 for _,c in ipairs(contexts)do
  local p=motorProof(c);record(c,p)
  local x=client.Models[c.Model]
  if x.Progress>=.19 and x.Progress<=.32 and x.Grasp then
   local startDistance=poseDistance(x.From,x.Grasp)
   if startDistance>.001 and poseDistance(x.Locals,x.Grasp)<startDistance*.27 then seenGrasp[c.Id]=true end
  end
 end
end
for _,c in ipairs(contexts)do
 local x=client.Models[c.Model]
 check(seenGrasp[c.Id],"actual capture closure visibly reached only after win: "..c.Id)
 check(poseDistance(x.Locals,Rig.Preset(c.Data,"Retrieve"))<.001,"actual frame-specific retrieve end")
end
for _,c in ipairs(contexts)do
 check(client.Models[c.Model].AimWeight<.001,"retrieval decays cosmetic aim")
 state(c,"IDLE",nil,now+.15)
end
step(1/30,8);for _,c in ipairs(contexts)do motorProof(c)end
print("CONTINUITY MAX",maxStep,stepDetail);check(maxStep<1.35,"visible marker continuity across actual client phases "..tostring(maxStep).." "..stepDetail)
-- Every real imported sonar hinge is quiet until one accepted owner scan.
-- The single turn starts/ends on the authored local pivot; reduced motion
-- stops the displayed angle without replay or a fake spinner.
local function scanActor(c)return {OwnerUserId=c.Owner,VehicleId=c.Vehicle,ExpeditionId=c.Trip,Generation=1,FrameId=c.Id,Phase="Flight"}end
local scanAt=now
for _,c in ipairs(contexts)do local x=client.Models[c.Model];check(x.SonarAngle==0 and not x.SonarScan,"idle sonar does not spin")
 local wrong=scanActor(c);wrong.VehicleId="replaced"
 check(not client:AcceptSonar(c.Root,wrong,scanAt),"stale vehicle cannot spin scanner")
 check(client:AcceptSonar(c.Root,scanActor(c),scanAt),"all four actual mesh-backed sonar rigs accepted")
 check(client:AcceptSonar(c.Root,scanActor(c),scanAt),"same accepted scan idempotent")
end
step(1/30,10)
for _,c in ipairs(contexts)do local x=client.Models[c.Model];check(x.SonarAngle>.30 and x.SonarAngle<math.pi,"actual accepted scanner turn in progress");motorProof(c)end
step(1/30,24)
for _,c in ipairs(contexts)do local x=client.Models[c.Model];check(x.SonarAngle==0 and not x.SonarScan,"one completed actual turn returns to rest");motorProof(c)end
step(1/30,35)
for _,c in ipairs(contexts)do check(client.Models[c.Model].SonarAngle==0,"no continuing idle scanner rotation")end
scanAt=now
for _,c in ipairs(contexts)do check(client:AcceptSonar(c.Root,scanActor(c),scanAt),"next accepted scan")end
step(1/30,7);local last={}
for _,c in ipairs(contexts)do last[c]=client.Models[c.Model].SonarAngle end
client.ReducedMotion=true;step(1/30,12)
for _,c in ipairs(contexts)do local x=client.Models[c.Model];check(x.SonarAngle==last[c]and not x.SonarScan,"reduced motion stops at displayed angle")end
client.ReducedMotion=false;step(1/30,20)
for _,c in ipairs(contexts)do check(client.Models[c.Model].SonarAngle==last[c],"resume does not replay old scan")end
client.ReducedMotion=true;scanAt=now
for _,c in ipairs(contexts)do check(client:AcceptSonar(c.Root,scanActor(c),scanAt),"reduced accepted scan no physical retarget");check(not client.Models[c.Model].SonarScan,"no reduced turn")end
client.ReducedMotion=false
-- Fresh client late join to completed pre-skill stabilization reconstructs
-- canonical open hold pose, without replaying a completed grab.
local late=fixture("GUPPY-01",9,"AuthorPosX")
Rig.SetServerState(late.Model,{Phase="DEPLOY",PhaseEndsAt=now-1,LocalAim=Vector3.new(1,-1.25,-10.5)},now-2)
step(.21,1)
local lx=client.Models[late.Model];check(lx and lx.Phase=="DEPLOY","late join actual bind")
local open=Rig.Preset(lx.Data,"AimOpen")
check(poseDistance(lx.Locals,open)<.001,"late-join completed stabilization exact open pose")
motorProof(late)
-- KRAKEN's earlier long tether never deploys the short containment petals.
local kraken=contexts[4]
state(kraken,"TETHER",Vector3.new(0,-.18,-20),now+.35,"Tether")
step(1/30,16)
local kx=client.Models[kraken.Model]
check(poseDistance(kx.Locals,Rig.Preset(kraken.Data,"Idle"))<.001 and kx.Grasp==nil,"actual long tether leaves short containment unstretched")
-- Subtree lifecycle: when model leaves streamed/live set, no cached
-- entries remain. The real Roblox streaming scenario is Studio-side.
late.Model.Parent=nil;step(.21,1);check(client.Models[late.Model]==nil,"removed model evicted")
client:Destroy();check(disconnected,"client simulation connection cleaned")
for _,c in ipairs(contexts)do
 for _,m in ipairs(c.Root:GetChildren())do if m:IsA("Motor6D")then check(m.Transform==CFrame.new(),"cleanup resets only cosmetic transform")end end
 c.Model:Destroy()
end
late.Model:Destroy();folder:Destroy()
print(string.format("V1.2 NATIVE RIG CLIENT %d checks across four exact art fixtures + late join, max motor error %.8f studs, max animated marker step %.3f studs",checkCount,maxError,maxStep))
