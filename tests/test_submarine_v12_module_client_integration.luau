-- Native-shaped authored import fixture covering actual server cosmetic
-- equip + replicated accepted cue + both local/observer client renderers.
-- Pure fictional decorative presentation; no gameplay scoring/authority.
local rb=require("@lune/roblox")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Fleet=require("../src/submarine/SubmarineVisualRig")
local Gear=require("../src/submarine/SubmarineCosmeticGear")
local Module=require("../src/submarine/SubmarineModuleRig")
local Client=require("../src/submarine/SubmarineRigClient")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function v(a)return Vector3.new(table.unpack(a))end
local folder=Instance.new("Folder");folder.Name="V12Submarines"
local templates=Instance.new("Folder");templates.Name="Modules"
local carrier=Instance.new("Model");carrier.Name="Submarine_Test";carrier:SetAttribute("TT_V12FrameId","GUPPY-01");carrier:SetAttribute("TT_V12OwnerUserId",17);carrier.Parent=folder
local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(15,-9,6)*CFrame.Angles(.13,.22,-.04);root.Parent=carrier;carrier.PrimaryPart=root
local visual=Instance.new("Model");visual.Name="AuthoredVisual";visual.Parent=carrier
local art=Fleet.Get("GUPPY-01")
for n,m in pairs(art.Meshes)do local p=Instance.new("MeshPart");p.Name=n;p.Size=v(m.Bounds.size);p.CFrame=root.CFrame*m.IdleRoot*CFrame.new(v(m.Bounds.center));p.Parent=visual end
check(Fleet.Bind(root,visual,"GUPPY-01"),"actual fleet root and regenerated mount binding")
local cap1=visual:FindFirstChild("Hardpoint_L_ProtectiveCap",true);local cap2=visual:FindFirstChild("Hardpoint_R_ProtectiveCap",true)
check(cap1 and cap2 and cap1.Transparency==0 and cap2.Transparency==0,"actual two empty caps present")
local ids={"BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance"}
for i,id in ipairs(ids)do
 local d=Module.Get(id);local model=Instance.new("Model");model.Name=id;model:SetAttribute("TT_SubAxis",if i%2==0 then "RuntimeNegZ"else "AuthorPosX")
 local marker=Instance.new("Part");marker.Name="ModuleRoot";marker.CFrame=CFrame.new(3,5,-8)*CFrame.Angles(-.2,.25,.1);marker.Parent=model;model.PrimaryPart=marker
 local axis=if i%2==0 then CFrame.new() else CFrame.Angles(0,-math.pi*.5,0)
 for n,x in pairs(d.Meshes)do local p=Instance.new("MeshPart");p.Name=n;p.Size=v(x.Bounds.size);p.CFrame=marker.CFrame*axis*x.IdleRoot*CFrame.new(v(x.Bounds.center));p.Parent=model end
 model.Parent=templates
end
local ok,why=Gear.ValidateTemplates(templates);check(ok,"all actual decorative template leaves validate "..tostring(why))
local now=1.8e9;local gear=Gear.new(templates,function()return now end)
-- Equip a valid GUPPY cosmetic starter pair (game validates ownership
-- separately). This native fixture invokes only the actual art adapter.
check(gear:Refresh(root,1,{ItemId="FixtureStarter1",WeaponId="BubbleRepeater",Level=1}),"actual server cosmetic equip Slot1")
check(gear:Refresh(root,2,{ItemId="FixtureStarter2",WeaponId="BubbleRepeater",Level=1}),"actual server cosmetic equip Slot2")
check(cap1.Transparency==1 and cap2.Transparency==1,"only occupied caps hidden")
-- A parented native-shaped Instance may get a fresh Lua wrapper after GC.
-- Deterministic allocation pressure between actual server mount and lookup;
-- do not alter accepted mock clock, model geometry or gameplay.
local gcSentinel=setmetatable({},{__mode="k"});do local x={};gcSentinel[x]=true end
for i=1,6 do
 for j=1,80 do local a=table.create(2000);for k=1,2000 do a[k]={i,j,k}end end
 if next(gcSentinel)==nil then break end
end
check(next(gcSentinel)==nil,"allocation stress actually collected an unpinned weak key")
check(Gear.ActiveBindingCount()==2,"both parented cosmetic identities survive allocation/GC")
local clone=carrier:FindFirstChild("TT_EquippedCosmetic1");local clone2=carrier:FindFirstChild("TT_EquippedCosmetic2")
check(clone and clone2 and clone:GetAttribute("TT_ModuleRigReady")==true,"actual module rig bound from equip")
local binding=Module.ClientBinding(root,clone,"BubbleRepeater");check(binding~=nil,"native actual equip binding")
local count=0
for _,e in pairs(binding.Entries)do
 count+=1
 for _,w in ipairs(e.Motor.Part1:GetChildren())do check(not w:IsA("WeldConstraint"),"moving leaves not accidentally root-welded")end
end
check(count==Module.Get("BubbleRepeater").LeafCount,"all exact moving leaves")
local origin=root:FindFirstChild("TT_ControlEffectOrigin1");check(origin and origin:IsA("Attachment"),"exact approved effect origin")
local neutral=binding.Mount*Module.Sample(binding.Id,0).EffectOrigin
check((origin.CFrame.Position-neutral.Position).Magnitude<.0001,"rest effect origin actual authored offset")
local world={}
function world:FindFirstChild(n)return if n=="V12Submarines"then folder else nil end
function world:GetServerTimeNow()return now end
local run={PreSimulation={Connect=function(_,fn)return{Disconnect=function()end}end}}
local localClient=Client.new(world,run);local observer=Client.new(world,run)
local function tick(dt)
 now+=dt;localClient:Update(dt)
 local first={}
 for name,e in pairs(binding.Entries)do first[name]=e.Motor.Transform end
 observer:Update(dt)
 for name,e in pairs(binding.Entries)do check((e.Motor.Transform.Position-first[name].Position).Magnitude<.00001,"local and observer same accepted clock presentation")end
end
tick(.21)
for _,e in pairs(binding.Entries)do check(e.Motor.Transform==CFrame.new(),"no spontaneous cosmetic pulse before accepted cue")end
local fx={Id="session/control/1",Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now,EndsAt=now+.40,OwnerUserId=17}
-- Exact private binding cannot be adopted by a different owner/clone even
-- if it presents the same opaque replicated token and decorative type.
local foreign=Instance.new("Model");foreign.Parent=folder;foreign:SetAttribute("TT_V12OwnerUserId",99)
local foreignRoot=Instance.new("Part");foreignRoot.Name="SubRoot";foreignRoot.Parent=foreign
local copied=clone:Clone();copied.Parent=foreign
Gear.SetControlVisual(foreignRoot,{Effects={fx}})
check(copied:GetAttribute("TT_ModuleCueId")==nil,"copied token cannot adopt actual other-owner cosmetic binding")
foreign:Destroy()
local wrongOwner={Id="wrong-owner",Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now,EndsAt=now+.4,OwnerUserId=99}
Gear.SetControlVisual(root,{Effects={wrongOwner}})
check(clone:GetAttribute("TT_ModuleCueId")==nil,"foreign-owner accepted-looking visual cue ignored")
check(gear:Refresh(root,1,{ItemId="FixtureStarter1",WeaponId="BubbleRepeater",Level=1})and carrier:FindFirstChild("TT_EquippedCosmetic1")==clone,"same item retains exact clone after GC")
Gear.SetControlVisual(root,{Effects={fx}})
check(clone:GetAttribute("TT_ModuleCueId")==fx.Id and clone2:GetAttribute("TT_ModuleCueId")==nil,"only accepted slot receives cue")
local motion,maxOrigin=0,0
for i=1,13 do
 tick(1/30)
 for _,e in pairs(binding.Entries)do motion=math.max(motion,e.Motor.Transform.Position.Magnitude)end
 maxOrigin=math.max(maxOrigin,(origin.CFrame.Position-neutral.Position).Magnitude)
end
check(motion>.04 and motion<.25 and maxOrigin>.04 and maxOrigin<.25,"actual accepted decorative clip plus aligned moving cosmetic effect origin")
for _,e in pairs(binding.Entries)do check(e.Motor.Transform==CFrame.new(),"expiry restores neutral native pose")end
check((origin.CFrame.Position-neutral.Position).Magnitude<.0001,"expiry restores exact origin")
-- Unequip clears clone, origin and only its own cap. Both observer/local
-- caches are updated by the same actual RigClient lifecycle.
check(gear:Refresh(root,1,nil),"actual unequip")
check(carrier:FindFirstChild("TT_EquippedCosmetic1")==nil and root:FindFirstChild("TT_ControlEffectOrigin1")==nil,"clone and cue origin removed")
check(cap1.Transparency==0 and cap2.Transparency==1,"correct cap restored, other slot untouched")
now+=.22;localClient:Update(.22);observer:Update(.22)
check(localClient.Models[carrier].Modules[1]==nil and observer.Models[carrier].Modules[1]==nil,"local/observer stale module caches evicted")
check(gear:Refresh(root,2,nil)and cap2.Transparency==0,"second independent cap cleanup")
-- The other three fantasy visual skins are now mounted singly on a
-- genuine KRAKEN native-shaped fixture (authorized frame capacity >= cost).
local kr=Instance.new("Model");kr.Name="Submarine_Kraken";kr:SetAttribute("TT_V12FrameId","KRAKEN-04");kr:SetAttribute("TT_V12OwnerUserId",29);kr.Parent=folder
local krRoot=Instance.new("Part");krRoot.Name="SubRoot";krRoot.CFrame=CFrame.new(-28,-18,11)*CFrame.Angles(-.15,.7,.04);krRoot.Parent=kr;kr.PrimaryPart=krRoot
local krVisual=Instance.new("Model");krVisual.Name="AuthoredVisual";krVisual.Parent=kr
local kd=Fleet.Get("KRAKEN-04")
for n,m in pairs(kd.Meshes)do local part=Instance.new("MeshPart");part.Name=n;part.Size=v(m.Bounds.size);part.CFrame=krRoot.CFrame*m.IdleRoot*CFrame.new(v(m.Bounds.center));part.Parent=krVisual end
check(Fleet.Bind(krRoot,krVisual,"KRAKEN-04"),"actual heavy artist fixture")
local kinds={SonicDisruptor="Sonic",TetherHarpoon="PaddedTether",ArcLance="Arc"}
for index,id in ipairs({"SonicDisruptor","TetherHarpoon","ArcLance"})do
 check(gear:Refresh(krRoot,1,{ItemId="HeavyFixture_"..id,WeaponId=id,Level=1}),"actual eligible heavy frame visual equips "..id)
 local model=kr:FindFirstChild("TT_EquippedCosmetic1")
 local b=Module.ClientBinding(krRoot,model,id);check(b~=nil,"actual module animation bound "..id)
 local kOrigin=krRoot:FindFirstChild("TT_ControlEffectOrigin1")
 local kNeutral=b.Mount*Module.Sample(id,0).EffectOrigin
 local cue={Id="kraken/control/"..index,Slot=1,Kind=kinds[id],Phase="Impact",StartsAt=now,EndsAt=now+.60,OwnerUserId=29}
 local wrong={Id="other/old-cue/"..index,Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now+.03,EndsAt=now+.60,OwnerUserId=29}
 Gear.SetControlVisual(krRoot,{Effects={wrong}})
 check(model:GetAttribute("TT_ModuleCueId")==nil,"stale wrong type effect cannot animate replacement "..id)
 Gear.SetControlVisual(krRoot,{Effects={wrong,cue}})
 check(model:GetAttribute("TT_ModuleCueId")==cue.Id,"matching accepted type selected even when wrong stale time newer")
 local older={Id="kraken/earlier/"..index,Slot=1,Kind=kinds[id],Phase="Impact",StartsAt=now-.1,EndsAt=now+.70,OwnerUserId=29}
 Gear.SetControlVisual(krRoot,{Effects={older}})
 check(model:GetAttribute("TT_ModuleCueId")==cue.Id,"older long-lived cue cannot replay after newer accepted cue")
 now+=.21;localClient:Update(.21);observer:Update(.21)
 local moved=0;local originMoved=0
 for frame=1,14 do
  now+=1/30;localClient:Update(1/30)
  local prior={};for name,e in pairs(b.Entries)do prior[name]=e.Motor.Transform end
  observer:Update(1/30)
  for name,e in pairs(b.Entries)do
   check((e.Motor.Transform.Position-prior[name].Position).Magnitude<.00001,"both clients identical accepted "..id)
   moved=math.max(moved,e.Motor.Transform.Position.Magnitude)
  end
  originMoved=math.max(originMoved,(kOrigin.CFrame.Position-kNeutral.Position).Magnitude)
 end
 check(moved>.012 and moved<.40 and originMoved>.012 and originMoved<.40,"actual nonzero bounded clip and moving origin "..id)
 check(gear:Refresh(krRoot,1,nil),"clear heavy module "..id)
 now+=.21;localClient:Update(.21);observer:Update(.21)
 check(localClient.Models[kr].Modules[1]==nil and observer.Models[kr].Modules[1]==nil,"both native caches cleared "..id)
end
kr:Destroy()
-- Active cue client teardown and reduced-detail observer alignment.
check(gear:Refresh(root,1,{ItemId="FixtureStarter1",WeaponId="BubbleRepeater",Level=1}),"new cue-cleanup starter art")
local lastClone=carrier:FindFirstChild("TT_EquippedCosmetic1")
local lastBinding=Module.ClientBinding(root,lastClone,"BubbleRepeater")
local lastOrigin=root:FindFirstChild("TT_ControlEffectOrigin1")
local lastNeutral=lastBinding.Mount*Module.Sample(lastBinding.Id,0).EffectOrigin
now+=.21;localClient:Update(.21);observer:Update(.21)
Gear.SetControlVisual(root,{Effects={{Id="teardown/cue",Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now,EndsAt=now+.4}}})
now+=.12;localClient:Update(.12)
local full=(lastOrigin.CFrame.Position-lastNeutral.Position).Magnitude
check(full>.03,"active accepted cleanup cue actually moves marker")
local held=lastOrigin.CFrame
Module.ResetClient(binding) -- original starter clone was destroyed earlier
check((lastOrigin.CFrame.Position-held.Position).Magnitude<1e-6,"stale prior clone reset cannot move new clone same-slot attachment")
observer.ReducedMotion=true;observer:Update(.12)
local reduced=(lastOrigin.CFrame.Position-lastNeutral.Position).Magnitude
check(math.abs(reduced-full*.45)<.0001,"reduced-motion observer effect origin follows actual weighted artwork")
observer:Destroy()
check((lastOrigin.CFrame.Position-lastNeutral.Position).Magnitude<.0001,"observer teardown resets active cosmetic effect origin")
for _,e in pairs(lastBinding.Entries)do check(e.Motor.Transform==CFrame.new(),"active teardown restores visual motor")end
-- Replace with a separate owned item of the same visual type. The stale
-- same-type cue from the previous equip cannot animate the new clone.
now+=.25
local oldCue={Id="prior-item",Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now-.30,EndsAt=now+.50}
check(gear:Refresh(root,1,{ItemId="FixtureStarterReplacement",WeaponId="BubbleRepeater",Level=1}),"actual different same-type item requires replacement")
local replacement=carrier:FindFirstChild("TT_EquippedCosmetic1")
local replacementOrigin=root:FindFirstChild("TT_ControlEffectOrigin1")
local token=replacement:GetAttribute("TT_ModuleBindingToken")
check(replacement~=lastClone and type(token)=="string"and token~=lastBinding.Token and replacementOrigin:GetAttribute("TT_ModuleBindingToken")==token,"distinct exact clone/attachment token")
check(replacement:GetAttribute("TT_ModuleCueId")==nil,"new item clears previous cue")
Gear.SetControlVisual(root,{Effects={oldCue}})
check(replacement:GetAttribute("TT_ModuleCueId")==nil,"prior mounted item's accepted same-type cue cannot replay")
check(gear:Refresh(root,1,{ItemId="FixtureStarterReplacement",WeaponId="BubbleRepeater",Level=2})and carrier:FindFirstChild("TT_EquippedCosmetic1")==replacement,"same item level update preserves exact clone")
-- Emulate delayed replication: new cloned rig arrives with old named
-- origin still present, then its own attachment arrives later.
local lateObserver=Client.new(world,run)
replacementOrigin.Parent=nil
local lingering=Instance.new("Attachment");lingering.Name="TT_ControlEffectOrigin1";lingering:SetAttribute("TT_ModuleBindingToken",lastBinding.Token)
lingering.CFrame=CFrame.new(3,4,5);lingering.Parent=root
local stalePose=lingering.CFrame
local newCue={Id="replacement-item",Slot=1,Kind="Bubble",Phase="Impact",StartsAt=now,EndsAt=now+.65}
Gear.SetControlVisual(root,{Effects={newCue}})
now+=.21;lateObserver:Update(.21)
local newest=lateObserver.Models[carrier].Modules[1]
check(newest and newest.Token==token and newest.Origin==nil and lingering.CFrame==stalePose,"new clone does not capture wrong-token same-name attachment")
check(Module.FindOrigin(root,replacement,1)==nil,"event renderer refuses wrong equipped origin")
replacementOrigin.Parent=root
now+=.06;lateObserver:Update(.06)
check(newest.Origin==replacementOrigin and lingering.CFrame==stalePose,"late matching origin reacquired despite wrong-name incumbent")
check(Module.FindOrigin(root,replacement,1)==replacementOrigin and Module.FindOrigin(root,replacement,2)==nil,"event renderer uses matching slot+token only")
local newPose=replacementOrigin.CFrame
check((newPose.Position-(newest.Mount*Module.Sample(newest.Id,0).EffectOrigin).Position).Magnitude>.02,"matching late origin follows actual active motion")
Module.ResetClient(lastBinding)
check(replacementOrigin.CFrame==newPose,"retired clone reset never touches current token")
-- Exact current attachment can be destroyed and replicated anew.
replacementOrigin:Destroy()
local newOrigin=Instance.new("Attachment");newOrigin.Name="TT_ControlEffectOrigin1";newOrigin.CFrame=newest.Mount*Module.Sample(newest.Id,0).EffectOrigin;newOrigin.Parent=root
now+=.02;lateObserver:Update(.02);check(newest.Origin==nil,"no adoption before matching token replicates")
newOrigin:SetAttribute("TT_ModuleBindingToken",token)
now+=.02;lateObserver:Update(.02);check(newest.Origin==newOrigin and lingering.CFrame==stalePose,"valid replacement exact origin rebinds after token replication")
check(Module.FindOrigin(root,replacement,1)==newOrigin,"event renderer recognizes newly replicated token")
lateObserver:Destroy()
check((newOrigin.CFrame.Position-(newest.Mount*Module.Sample(newest.Id,0).EffectOrigin).Position).Magnitude<.0001,"current exact origin reset")
lingering:Destroy()
localClient:Destroy()
check(gear:Refresh(root,1,nil)and cap1.Transparency==0,"last equipped slot cleanup restores exact cap")
check(Gear.ActiveBindingCount()==0,"all exact earlier bindings released")
-- Repeated same-slot replacement never leaks the prior strong binding; an
-- externally destroyed clone/whole carrier is also retired without a Refresh.
for i=1,27 do
 check(gear:Refresh(root,1,{ItemId="GC_Lifecycle_"..i,WeaponId="BubbleRepeater",Level=1}),"bounded visual identity replacement")
 check(Gear.ActiveBindingCount()==1,"no retained retired same-slot record")
end
check(gear:Refresh(root,2,{ItemId="LifecycleOther",WeaponId="BubbleRepeater",Level=1}),"independent second visual identity")
local destroyOne=carrier:FindFirstChild("TT_EquippedCosmetic1");destroyOne:Destroy()
check(Gear.ActiveBindingCount()==1,"external clone destruction retires exact stale binding")
local second=carrier:FindFirstChild("TT_EquippedCosmetic2");Gear.SetControlVisual(root,{Effects={{Id="after-external-destroy",Slot=2,Kind="Bubble",StartsAt=now,EndsAt=now+.4,OwnerUserId=17}}})
check(second:GetAttribute("TT_ModuleCueId")=="after-external-destroy","unrelated live slot retained after external destroy")
carrier:Destroy()
check(Gear.ActiveBindingCount()==0,"whole carrier destruction releases every remaining private binding")
carrier:Destroy();templates:Destroy();folder:Destroy()
print(string.format("V1.2 ACTUAL EQUIPPED MODULE CLIENT %d checks, accepted visual motion %.3f and matching origin %.3f studs, both local and observer deterministic",checks,motion,maxOrigin))
