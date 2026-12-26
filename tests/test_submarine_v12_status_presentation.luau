-- Documented local cosmetic feedback from genuine replicated-state attrs
-- and exact authored marker positions. Native-shaped Lune fixture; no
-- gameplay damage/ability/utility grant or fake source position.
local rb=require("@lune/roblox")
CFrame,Vector3,Color3,Instance,Enum=rb.CFrame,rb.Vector3,rb.Color3,rb.Instance,rb.Enum
local Rig=require("../src/submarine/SubmarineVisualRig")
local Status=require("../src/submarine/SubmarineStatusPresentation")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local folder=Instance.new("Folder");folder.Name="V12Submarines"
local world={}
function world:FindFirstChild(name)return if name=="V12Submarines"then folder else nil end
local reduced=false;local cameraPos=Vector3.new(22,-18,7);local client=Status.new(world,function()return reduced end,{cameraPosition=function()return cameraPos end})
-- GetServerTimeNow returns Unix-scale seconds in native Roblox.
local now=1.8e9
local kits={
 {"GUPPY-01","HullStatusLamp","SteadyGrip",3,{"Claw_Palm_AquaReady"}},
 {"MANTA-02","MantaStatusLamp","FlashSnap",3.5,{"SnapperReady_L","SnapperReady_R"}},
 {"TORTOISE-03","TortoiseStatusLamp","WideSweep",4,{"ScoopPivot_RigidArt_Aqua"}},
 {"KRAKEN-04","Kraken_StatusLamp","AnchorLock",4,{"Kraken_TetherFictionalGlowPad"}},
}
local original=Color3.fromRGB(45,105,110)
local function fixture(k,i,explicitTrim,missingMarker)
 local id=k[1];local d=Rig.Get(id);local model=Instance.new("Model");model.Name="Sub_"..i
 model:SetAttribute("TT_V12FrameId",id);model:SetAttribute("TT_V12RigReady",true)
 model:SetAttribute("TT_V12VehicleId","fixture:vehicle:"..i);model:SetAttribute("TT_V12Generation",2)
 model:SetAttribute("TT_V12Hull",100);model:SetAttribute("TT_V12HullMax",100);model:SetAttribute("TT_V12Shield",50);model:SetAttribute("TT_V12ShieldMax",50);model:SetAttribute("TT_V12FrameRank",1)
 model:SetAttribute("TT_V12Phase",if id=="KRAKEN-04"then "Flight"else "Capture")
 local root=Instance.new("Part");root.Name="SubRoot";root.Size=Vector3.new(7,6,13);root.CFrame=CFrame.new(12*i,-18,7)*CFrame.Angles(.1,.3,.04);root.Parent=model;model.PrimaryPart=root
 for _,name in ipairs({"HullStatus","CaptureMount","TetherVisualAnchor"})do
  if d.Nodes[name]and not(missingMarker and name=="HullStatus")then
   local a=Instance.new("Attachment");a.Name=name;a.CFrame=d.Nodes[name].IdleRoot;a.Parent=root
  end
 end
 local art=Instance.new("Model");art.Name="AuthoredVisual";art.Parent=model
 local function leaf(name)
  check(d.Meshes[name]~=nil,"status/tool mesh actually exists in artist manifest "..name)
  local p=Instance.new("MeshPart");p.Name=name;p.Color=original;p.Material=Enum.Material.SmoothPlastic;p.Parent=art;return p
 end
 local lamp=leaf(k[2]);local tools={}
 for _,name in ipairs(k[5])do tools[#tools+1]=leaf(name)end
 local trim=nil
 if explicitTrim then
  trim=Instance.new("MeshPart");trim.Name="RankIIITrim_ApprovedFutureLeaf";trim.Transparency=1;trim.Parent=art
  -- Future approved art can provide explicit separate utility socket.
  local a=Instance.new("Attachment");a.Name="UtilitySocket_DriveFin";a.CFrame=root.HullStatus.CFrame*CFrame.new(.4,0,0);a.Parent=root
 end
 model.Parent=folder
 return {Model=model,Root=root,Lamp=lamp,Tools=tools,Trim=trim,Kit=k,RootPose=root.CFrame}
end
local contexts={}
for i,k in ipairs(kits)do contexts[i]=fixture(k,i,i==2,false)end
local function update(dt)now+=dt;client:Update(now,dt)end
update(.21)
local function visible(parts)
 if not parts then return 0 end
 local n=0;for _,p in ipairs(parts)do if p.Transparency<.98 then n+=1 end end
 return n
end
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(b~=nil,"bind each actual authored status marker")
 check(Status.Sample(c.Model,now).HullClass=="Green"and b.HullLight.Enabled and b.Lens.Transparency<.1,"full hull actual green visible")
 check(c.Lamp.Color~=original,"actual status mesh tinted")
 check(b.ShieldRing==nil,"initial shield snapshot no fake impact")
 check(c.Root.CFrame==c.RootPose,"no authority transform")
 c.Model:SetAttribute("TT_V12Hull",48)
end
update(.10)
for _,c in ipairs(contexts)do check(Status.Sample(c.Model,now).HullClass=="Amber","half hull amber");local b=client.Models[c.Model];check(visible(b.HullStreaks)==6 and b.HullDamageLight.Enabled,"true active hull loss displays short warm stress cue");c.Model:SetAttribute("TT_V12Hull",14)end
update(.10)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(Status.Sample(c.Model,now).HullClass=="Red"and b.HullLight.Color==c.Lamp.Color,"critical red true visible")
 c.Model:SetAttribute("TT_V12Hull",90)
 c.Model:SetAttribute("TT_V12ActiveAbility",c.Kit[3]);c.Model:SetAttribute("TT_V12AbilityEndsAt",now+c.Kit[4])
 c.Model:SetAttribute("TT_V12FrameRank",3)
 c.Model:SetAttribute("TT_V12UtilityDriveFin",3);c.Model:SetAttribute("TT_V12UtilitySonarLens",1)
end
update(.10)
local colors={}
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model]
 check(b.AbilityLight and b.AbilityLight.Enabled and visible(b.AbilityRing)==8,"distinct accepted ability activation cue visible")
 check(c.Tools[1].Color~=original,"actual capture tool indicator activation")
 colors[tostring(b.AbilityLight.Color)]=true
 check(b.UtilityDots.DriveFin and b.UtilityDots.DriveFin.Transparency<.2 and b.UtilityDots.SonarLens and b.UtilityDots.SonarLens.Transparency<.2,"real installed utility grades visible")
 check(b.UtilityDots.DriveFin.Size.Magnitude>b.UtilityDots.SonarLens.Size.Magnitude,"actual grade cue distinction")
 if c.Trim then check(c.Trim.Transparency<.2 and b.RankRing==nil,"approved explicit rank trim shown, no fallback duplicate")
 else check(visible(b.RankRing)==8,"provisional authored-console RankIII trim only")end
 c.Model:SetAttribute("TT_V12Shield",32)
end
check(Status.Sample(contexts[1].Model,math.huge)==nil and Status.Sample(contexts[1].Model,0/0)==nil and Status.Sample(contexts[1].Model,1e13)==nil,"reject invalid/unbounded timestamps")
local probe=contexts[1];local ends=probe.Model:GetAttribute("TT_V12AbilityEndsAt")
probe.Model:SetAttribute("TT_V12AbilityEndsAt",now+1000);check(Status.Sample(probe.Model,now).Ability==nil,"far-future ability cannot display")
probe.Model:SetAttribute("TT_V12AbilityEndsAt",now-1);check(Status.Sample(probe.Model,now).Ability==nil,"expired Unix-epoch ability cannot display")
probe.Model:SetAttribute("TT_V12AbilityEndsAt",ends)
local n=0;for _ in pairs(colors)do n+=1 end;check(n==4,"four distinct ability color identities")
update(.05)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(visible(b.ShieldRing)==10,"actual shield decrease visible cyan ripple")
 c.Model:SetAttribute("TT_V12UtilityDriveFin",0)
end
update(.6)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(visible(b.ShieldRing)==0,"short shield effect expires")
 check(b.UtilityDots.DriveFin.Transparency==1,"removed utility no visible status")
 c.Model:SetAttribute("TT_V12ShieldMax",80);c.Model:SetAttribute("TT_V12Shield",40)
end
update(.1)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(visible(b.ShieldRing)==0,"shield max change / upgrade no fake absorption")
end
-- No synthesized impact from upgrading/repair/replacing an identity,
-- invalid state, or a dock->active transition. Distance hides transients.
local c=contexts[1];local b=client.Models[c.Model]
update(.65);check(visible(b.HullStreaks)==0 and not b.HullDamageLight.Enabled,"hull stress expires")
c.Model:SetAttribute("TT_V12HullMax",120);c.Model:SetAttribute("TT_V12Hull",80);update(.1)
check(visible(b.HullStreaks)==0,"hull max change cannot fake impact")
c.Model:SetAttribute("TT_V12Hull",100);update(.1);check(visible(b.HullStreaks)==0,"repair cannot fake impact")
c.Model:SetAttribute("TT_V12Generation",3);c.Model:SetAttribute("TT_V12Hull",72);update(.1);check(visible(b.HullStreaks)==0,"replacement generation cannot fake impact")
c.Model:SetAttribute("TT_V12Phase","Docked");c.Model:SetAttribute("TT_V12Hull",64);update(.1);check(visible(b.HullStreaks)==0,"dock never impact")
c.Model:SetAttribute("TT_V12Phase","Flight");c.Model:SetAttribute("TT_V12Hull",58);update(.1);check(visible(b.HullStreaks)==0,"first active state no impact")
check(Status.Sample(c.Model,now).Ability==nil,"capture-only ability cannot display in Flight")
c.Model:SetAttribute("TT_V12Phase","Capture");c.Model:SetAttribute("TT_V12Hull",51);cameraPos=Vector3.new(1000,-18,7);update(.1)
check(visible(b.HullStreaks)==0 and not b.HullDamageLight.Enabled,"far actual damage no expensive transient")
cameraPos=Vector3.new(22,-18,7);update(.60)
c.Model:SetAttribute("TT_V12HullMax",100);c.Model:SetAttribute("TT_V12Hull",90);update(.1)
-- Reduced-motion keeps readable actual tool status and light, but not
-- expanding bright ring or shield motion.
reduced=true
for _,c in ipairs(contexts)do
 c.Model:SetAttribute("TT_V12ActiveAbility",c.Kit[3]);c.Model:SetAttribute("TT_V12AbilityEndsAt",now+c.Kit[4])
 c.Model:SetAttribute("TT_V12Shield",29);c.Model:SetAttribute("TT_V12Hull",83)
end
update(.10)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(b.AbilityLight.Enabled and visible(b.AbilityRing)==0 and visible(b.ShieldRing)==0 and b.ShieldLight and b.ShieldLight.Enabled,"reduced motion no expanding effects, readable static shield/ability light retained");check(visible(b.HullStreaks)==0 and b.HullDamageLight and b.HullDamageLight.Enabled,"reduced motion static warm hull cue")
 c.Model:SetAttribute("TT_V12ActiveAbility","WrongAbility");c.Model:SetAttribute("TT_V12AbilityEndsAt",now+1);c.Model:SetAttribute("TT_V12FrameRank",1)
end
update(.1)
for _,c in ipairs(contexts)do
 local b=client.Models[c.Model];check(not b.AbilityLight.Enabled and c.Tools[1].Color==original,"wrong/no ability cannot produce cue, exact art restored")
 if c.Trim then check(c.Trim.Transparency==1,"rank trim off outside RankIII")else check(visible(b.RankRing)==0,"rank collar off outside RankIII")end
end
-- Never invent marker position on an incomplete import.
local missing=fixture(kits[1],8,false,true);update(.21);check(client.Models[missing.Model]==nil,"missing exact hull marker no guessed cue")
local additional={}
for i=1,4 do additional[i]=fixture(kits[1],9+i,false,false)end
update(.21);local bound=0;for _ in pairs(client.Models)do bound+=1 end;check(bound==6,"hard cap six cosmetic replicas")
-- Removal/teardown destroys local parts/lights, restores actual mesh state.
local removed=contexts[1];removed.Model.Parent=nil;update(.21)
check(client.Models[removed.Model]==nil and removed.Model:FindFirstChild("TT_V12LocalStatusPresentation")==nil and removed.Lamp.Color==original,"removed replica clears visuals and restores art")
client:Destroy()
for _,c in ipairs(contexts)do
 check(c.Model:FindFirstChild("TT_V12LocalStatusPresentation")==nil and c.Lamp.Color==original,"teardown removes local folder, original lamp")
 check(c.Model.SubRoot:FindFirstChild("HullStatus"):FindFirstChild("ClientHullStatusLight")==nil,"teardown exact light cleanup")
 check(c.Root.CFrame==c.RootPose,"never moves authoritative root")
end
folder:Destroy();removed.Model:Destroy()
print(string.format("V1.2 ACTUAL SUBMARINE STATUS PRESENTATION %d checks; four distinct accepted ability cue silhouettes, shield and hull absorption, RankIII and utility installed markers, reduced-motion and six-model lifecycle",checks))
