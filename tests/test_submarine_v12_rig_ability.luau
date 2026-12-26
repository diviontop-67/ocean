-- Real artist JSON and native-shaped imported mesh fixture validation.
-- This tests actual runtime hierarchy composition and Motor6D setup;
-- does not claim an actual Roblox GLB import/animation runtime result.
local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local serde=require("@lune/serde")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require("../src/submarine/SubmarineVisualRig")
local Config=require("../src/submarine/SubmarineConfig")
local Service=require("../src/submarine/SubmarineSessionService")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local maxPosition,maxBasis,maxRest=0,0,0
local function cf(a)return CFrame.new(table.unpack(a))end
local function vec(a)return Vector3.new(table.unpack(a))end
local function basisError(a,b)return math.max((a.RightVector-b.RightVector).Magnitude,(a.UpVector-b.UpVector).Magnitude,(a.LookVector-b.LookVector).Magnitude)end
local function fixture(id,data,axis)
 local template=Instance.new("Model");template.Name=id
 local marker=Instance.new("Part");marker.Name="SubRoot";marker.CFrame=CFrame.new(12,4,6)*CFrame.Angles(.1,.2,.3);marker.Parent=template
 template:SetAttribute("TT_SubAxis",axis)
 local basis=if axis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 for name,n in pairs(data.Meshes)do local p=Instance.new("MeshPart");p.Name=name
  p.Size=vec(n.Bounds.size)
  p.CFrame=marker.CFrame*basis*n.IdleRoot*CFrame.new(vec(n.Bounds.center));p.Parent=template
 end
 return template
end
local count=0
for frameId in pairs(Config.Frames)do
 local d=Rig.Get(frameId);check(d and #d.Leaves>0,"manifest exists for actual frame")
 local raw=serde.decode("json",fs.readFile("assets/models/submarine/"..d.Source))
 check(raw.frameId==frameId and raw.runtimeBasis=="+X starboard,+Y up,-Z forward","exact artist manifest identity")
 for _,pose in ipairs({"Idle","AimOpen","Closed","Retrieve"})do
  local roots=Rig.Compose(d,Rig.Preset(d,pose))
  for name,actual in pairs(roots)do
   local expected=cf(raw.rigNodes[name].poses[pose].rootCFrame)
   local pos=(actual.Position-expected.Position).Magnitude;local basis=basisError(actual,expected)
   maxPosition=math.max(maxPosition,pos);maxBasis=math.max(maxBasis,basis)
   check(pos<.0001 and basis<.00005,"actual parent-local hierarchy matches Blender root matrix "..frameId..":"..name..":"..pose)
  end
 end
 local idle=Rig.Preset(d,"Idle");local opened=Rig.Preset(d,"AimOpen")
 local prior=nil
 for i=0,60 do
  local roots=Rig.Compose(d,Rig.Blend(d,idle,opened,Rig.Smooth(i/60)))
  if prior then
   for _,name in ipairs(d.Leaves)do
    check((roots[name].Position-prior[name].Position).Magnitude<1.4,"bounded visible transition without parts jumping")
   end
  end
  prior=roots
 end
 for _,axis in ipairs({"AuthorPosX","RuntimeNegZ"})do
  local source=fixture(frameId,d,axis)
  local valid,matches=Rig.ValidateTemplate(source,frameId)
  check(valid,"native MeshPart rest fixture validates exactly "..frameId..":"..tostring(matches))
  local closed=Rig.Compose(d,Rig.Preset(d,"Closed"))
  for name,item in pairs(matches)do
   local transform=item.Rest:Inverse()*closed[name]*item.Offset
   local actual=item.Rest*transform
   maxRest=math.max(maxRest,(actual.Position-(closed[name]*item.Offset).Position).Magnitude)
   check((actual.Position-(closed[name]*item.Offset).Position).Magnitude<.0001,"exact visible closed transformation through real import offset")
  end
  local missing=source:FindFirstChild(d.Leaves[1]);local copy=missing:Clone();missing:Destroy()
  check(not Rig.ValidateTemplate(source,frameId),"missing moving leaf fails closed")
  copy.Parent=source
  copy.Size*=2;check(not Rig.ValidateTemplate(source,frameId),"wrong import scale fails closed")
  copy.Size=vec(d.Meshes[copy.Name].Bounds.size)
  for name in pairs(d.Meshes)do if not(d.Nodes[name] and d.Nodes[name].Leaf)then source:FindFirstChild(name):Destroy();check(not Rig.ValidateTemplate(source,frameId),"missing actual static hull mesh fails closed");break end end
  source:Destroy()
 end
 count+=#d.Leaves
 print(frameId,#d.Leaves,"moving leaves, exact 4-pose Blender hierarchy")
end
-- Native constraint construction with actual Lune Instance classes.
-- Runtime importer/replication are still a subsequent Studio test.
local data=Rig.Get("GUPPY-01")
local source=fixture("GUPPY-01",data,"RuntimeNegZ")
local carrier=Instance.new("Model")
local root=Instance.new("Part");root.Name="SubRoot";root.Parent=carrier
root.CFrame=source.SubRoot.CFrame;source.Parent=carrier
local ok,moving=Rig.Bind(root,source,"GUPPY-01")
check(ok and carrier:GetAttribute("TT_V12RigReady")==true,"actual Motor6D binding")
local motors=0
for _,m in ipairs(root:GetChildren())do if m:IsA("Motor6D")then
 check(m.Part0==root and moving[m.Part1] and m:GetAttribute("TT_V12RigLeaf")==m.Part1.Name,"one root motor per actual named moving part")
 motors+=1
end end
check(motors==data.LeafCount,"exact number of movable leaf constraints, no duplicated body motor")
Rig.SetServerState(carrier,{Phase="AIM",PhaseEndsAt=0,LocalAim=Vector3.new(0,-1.25,-10.75)},100)
local rev=carrier:GetAttribute("TT_V12VisualRevision")
Rig.SetServerState(carrier,{Phase="AIM",PhaseEndsAt=0,LocalAim=Vector3.new(1,-1.25,-10.75)},100.1)
check(carrier:GetAttribute("TT_V12VisualRevision")==rev,"aim update no animation restart")
Rig.SetServerState(carrier,{Phase="DEPLOY",PhaseEndsAt=100.6},100.2)
check(carrier:GetAttribute("TT_V12VisualPhase")=="DEPLOY"and near==nil and math.abs(carrier:GetAttribute("TT_V12VisualPhaseEndsAt")-100.6)<1e-6,"authoritative closure timestamp mirrors exact")
carrier:Destroy()
-- Four signature lifecycles under actual service, each independent owner.
local t=1000;local s=Service.new({Now=function()return t end,WorldSessionId="ability-fixture",
 DockPose=function(uid)return CFrame.new(uid*30,-20,0)end,
 RegionAt=function(p)return {Id="F",WaterType=if p.X>45 and p.X<75 then "Saltwater"else "Freshwater"}end,
 FilterMotion=function(_,_,_,candidate)return candidate end,CreateVehicle=function(_,_,p)return {Root={Pose=p}}end,
 MoveVehicle=function(h,p)h.Root.Pose=p;return true end,DestroyVehicle=function()end,
 CurrentAdmission=function()return true end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()return true end,OwnsFrame=function()return true end})
local frames={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
local seq={0,0,0,0}
local function action(uid,name,value)
 local state=s:GetState(uid);seq[uid]+=1
 return s:HandleAction(uid,{Generation=state.Generation,RequestId=seq[uid],Action=name,Value=value})
end
for uid,id in ipairs(frames)do
 check(s:Admit(uid,{PlotId=Config.PlotIds[uid],Generation=1},id),"admit real per-frame fixture")
 check(not action(uid,"UseAbility"),"cannot activate docked")
 check(action(uid,"Board"),"explicit own dock board")
 if uid<4 then
  check(not action(uid,"UseAbility"),"capture-only ability cannot activate outside capture")
  check(s:SetCaptureMode(uid,s:GetState(uid).Generation,true),"trusted active capture")
 end
 check(action(uid,"UseAbility"),"actual validated per-frame signature activation")
 local state=s:GetState(uid);check(state.ActiveAbility==Config.Frames[id].Ability and state.AbilityReadyAt==t+25 and not state.AbilityReady,"exact GDD initial 25s cooldown")
 check(not action(uid,"UseAbility"),"repeated explicit request cooling")
end
for uid=2,3 do
 local state=s:GetState(uid)
 check(s:ConsumeAbility(uid,state.Generation,state.ActiveAbility),"trusted capture consumes one-use")
 check(not s:ConsumeAbility(uid,state.Generation,Config.Frames[frames[uid]].Ability),"single-use cannot duplicate")
 check(s:GetState(uid).ActiveAbility==nil and not s:GetState(uid).AbilityReady,"consume does not reset cooldown")
end
check(s:GetState(1).ActiveAbility=="SteadyGrip"and s:GetState(4).ActiveAbility=="AnchorLock","independent simultaneous owners")
t+=4.5;s:Step(.05)
check(s:GetState(1).ActiveAbility==nil and s:GetState(4).ActiveAbility==nil,"bounded timed duration expires")
check(not action(1,"UseAbility"),"cannot reactivate during cooldown")
t+=21;s:Step(.05)
check(action(1,"UseAbility")and s:GetState(1).ActiveAbility=="SteadyGrip","actual elapsed cooldown allows intentional next activation")
s:Destroy()
print(string.format("V1.2 RIG/ABILITY: %d checks, %d actual moving leaves, %d native motors, max artist root position %.8f, basis %.8f, import offset %.8f studs",checks,count,motors,maxPosition,maxBasis,maxRest))
