-- Pure Lune + real Aquarium/ProfileStore memory backend. All effects are
-- fictional Guard/Stagger game values. No client supplied outcomes.
local R=require("@lune/roblox");local V,C=R.Vector3,R.CFrame
local Rules=require("../src/subcapture/ArcadeControlRules")
local Vfx=require("../src/subcapture/CreatureVfxTiming")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local Gear=require("../src/aquarium/GearCatalog")
local Aquarium=require("../src/aquarium/AquariumService")
local Store=require("../src/aquarium/ProfileStore")
local Profile=require("../src/aquarium/AquariumProfile")
local n=0;local function check(x,l) assert(x,l);n+=1 end
for _,id in ipairs(Gear.Order) do
	check(Rules.Get(id) and Rules.Get(id).Energy==Gear.Items[id].EnergyCost,"canonical energy parity "..id)
end
check(not Rules.ValidGear(nil) and not Rules.ValidGear({WeaponId="ArcLance",ItemId="x",Level=1,EnergyCost=1}),"empty/over-capacity spoofed gear")
local function fixture(weapon,real)
	local now=1000
	local actor={OwnerUserId=44,WorldSessionId="world-unique",VehicleId="sub-44",Generation=1,FrameId="GUPPY-01",Phase="Flight",Pose=C.new(0,-12,0),WaterType="Freshwater",RegionId="StormglassBasin",Velocity=V.zero}
	local vehicle={};function vehicle:GetState(uid)return uid==44 and actor or nil end
	function vehicle:SetCaptureMode(uid,gen,on) if gen~=1 then return false end;actor.Phase=on and "Capture" or "Flight";return true end
	local clear=true
	local enc=Encounter.new({Now=function() return now end,WorldId="gear-tests",ClearPath=function() return clear end})
	enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-12,0),HalfExtents=V.new(100,10,100)})
	enc:SetActors({actor})
	local fish=enc:Spawn({SpeciesId="DARTFIN",ZoneId="SunlitShelf",Position=V.new(0,-12,-9),SizeClass="Standard",Seed=9})
	local target2=enc:Spawn({SpeciesId="DARTFIN",ZoneId="SunlitShelf",Position=V.new(3,-12,-9),SizeClass="Standard",Seed=10})
	local service;local aquarium;local db=nil;local gearId="Gear_44_1"
	if real then
		db={Rows={},FailAfter=false}
		function db:GetAsync(k)return Profile.Copy(self.Rows[k])end
		function db:UpdateAsync(k,f)local result=f(Profile.Copy(self.Rows[k]));if result then self.Rows[k]=Profile.Copy(result)end;if self.FailAfter then self.FailAfter=false;error("reply lost")end;return Profile.Copy(result)end
		local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return math.floor(now)end,Token=function()return "lease" end,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
		aquarium=Aquarium.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function()return true end,IsDocked=function()return actor.Phase=="Docked"end,CanCapture=function()return actor.Phase=="Capture"end,
			VerifyGearUse=function(uid,gen,item,count,proof)return service:VerifyAcceptedGearUse(uid,gen,item,count,proof)end})
		check(aquarium:Admit(44),"real owner admission/default gear")
	else
		local definition=Rules.Get(weapon)
		local item={ItemId=gearId,WeaponId=weapon,EnergyCost=definition.Energy,Level=1}
		aquarium={}
		function aquarium:GetAdmission()return {Generation=5}end
		function aquarium:GetOwnerState()return {Generation=5,ActiveFrame=actor.FrameId,PodCount=0,PodCapacity=3,Gear={Inventory={[gearId]=item},Loadouts={[actor.FrameId]={Slot1=gearId,Valid=true}}}}end
		function aquarium:GetEquippedGear(uid,gen,frame,slot)return uid==44 and gen==5 and frame==actor.FrameId and slot==1 and item or nil end
	end
	service=Capture.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,ClearPath=function()return clear end,Spawn=function(f)f()end})
	local seq=0
	local function req(action,p)
		seq+=1;local payload={Action=action,SessionId=service:Snapshot(44).SessionId,Sequence=seq}
		for key,v in pairs(p or {})do payload[key]=v end
		return service:Handle(44,payload)
	end
	local function control(intent,target,slot)
		return req("Control",{Intent=intent,Slot=slot or 1,TargetId=target or fish.Id})
	end
	local function step(dt)now+=dt;enc:SetActors({actor});service:Step({44})end
	return {A=aquarium,DB=db,Actor=actor,Enc=enc,Fish=fish,Other=target2,Service=service,Req=req,Control=control,Step=step,SetClear=function(x)clear=x end,Now=function()return now end}
end
do
	local f=fixture("BubbleRepeater",true)
	local view=f.Service:Snapshot(44)
	check(view.Control.Slots[1].WeaponId=="BubbleRepeater" and view.Control.Slots[2].WeaponId=="BubbleRepeater" and view.Control.Slots[1].ItemId~=view.Control.Slots[2].ItemId,"actual starter two distinct fixed included slots")
	check(not f.Control("Tap",nil,3),"invalid slot cannot act")
	check(not f.Req("Control",{Intent="Tap",Slot=1,TargetId=f.Fish.Id,Guard=999}),"client outcome field rejected")
	check(not f.Req("Control",{Intent="Tap",Slot=0/0,TargetId=f.Fish.Id}),"NaN rejected")
	check(not f.Req("Control",{Intent="Tap",Slot=1,TargetId=string.rep("x",200)}),"oversized id rejected")
	local function fx()local list=f.Service:Snapshot(44).Control.Effects;return list[#list]end
	local g=f.Fish.Guard
	f.Actor.Velocity=V.new(0,0,-24)
	check(f.Control("Tap"),"actual equipped Bubble accepted")
	local first=fx();check(first.BubbleBurstTotal==7 and first.BubblePulseIndex==1 and first.BubblePulseCount==2,"actual first accepted speed freezes seven visual beads")
	check(f.Fish.Guard==g-Rules.Get("BubbleRepeater").Guard,"server-owned guard delta")
	check(not f.Control("Tap"),"burst interval bounded")
	f.Actor.Velocity=V.zero
	f.Step(.34);check(f.Control("Tap"),"second deliberate pulse")
	local second=fx();check(second.BubbleBurstTotal==7 and second.BubblePulseIndex==2 and second.BubblePulseCount==2,"slower accepted carrier does not alter active burst count")
	f.Actor.Velocity=V.new(0,0,-6)
	f.Step(.34);check(f.Control("Tap"),"third deliberate pulse")
	local third=fx();check(third.BubbleBurstTotal==7 and third.BubblePulseIndex==3 and third.BubblePulseCount==3 and first.BubblePulseCount+second.BubblePulseCount+third.BubblePulseCount==7,"three original deliberate pulses total exactly seven visual beads")
	check(f.Fish.Guard==g-Rules.Get("BubbleRepeater").Guard*3,"unchanged three original Guard deltas")

	check(not f.Control("Tap"),"real burst reset cooldown")
	check(f.A:GetOwnerState(44).PodCount==0,"no auto specimen from control")
	-- Persist one legitimate accumulated actual-use batch even if response lost.
	f.DB.FailAfter=true;f.Step(4.1)
	check(f.A:GetOwnerState(44).Gear.Inventory["Gear_44_1"].Proficiency==0,"ambiguous reply not falsely presented")
	f.Step(3.1)
	check(f.A:GetOwnerState(44).Gear.Inventory["Gear_44_1"].Proficiency==3,"actual accepted proficiency exactly once")
	check(not f.A:RecordGearUse(44,f.A:GetAdmission(44).Generation,"forged-use","Gear_44_1",10,"fake"),"forged proficiency rejected")
end
do
	-- Recompleted genuine burst: speed pinned once per actual accepted
	-- three-pulse cycle, visual fields never client inputs.
	local f=fixture("BubbleRepeater",false)
	check(not f.Control("Tap",nil,2),"missing actual equipped proof fails closed")
	for total=3,7 do
		f.Actor.Velocity=V.new((total-3)*6,0,0)
		local sum=0
		for i=1,3 do
			f.Fish.Guard=f.Fish.GuardMax;f.Fish.State="IDLE";f.Fish.Stagger=0
			check(f.Control("Tap"),"actual deliberate pulse for each bead speed bin")
			local effects=f.Service:Snapshot(44).Control.Effects;local cue=effects[#effects]
			check(cue.BubbleBurstTotal==total and cue.BubblePulseIndex==i and cue.BubblePulseCount==Vfx.BubbleBeadsForPulse(total,i),"canonical accepted visual metadata")
			sum+=cue.BubblePulseCount
			f.Actor.Velocity=V.new((7-total)*6,0,0)
			f.Step(if i==3 then 1.31 else .33)
		end
		check(sum==total,"exact cosmetic count per completed three-pulse cycle")
	end
	check(not f.Req("Control",{Intent="Tap",Slot=1,TargetId=f.Fish.Id,BubbleBurstTotal=7}),"cosmetic bead spoof rejected as extra gameplay request")
end
do
	local f=fixture("SonicDisruptor",false);local e=f.Fish
	e.State="TELL";e.StateEndsAt=f.Now()+2
	check(f.Control("Tap") and e.Guard==e.GuardMax,"visible charge before effect")
	local effects=f.Service:Snapshot(44).Control.Effects;check(effects[#effects].BubbleBurstTotal==nil,"non-bubble cue cannot carry bead metadata")
	f.Step(.15);check(e.Guard==e.GuardMax,"no early hit")
	f.Step(.2)
	check(e.State=="RECOVERY" and e.Guard>0 and e.Guard<e.GuardMax,"stagger interrupts wind-up without full exposure")
	check(f.Other.Guard<f.Other.GuardMax,"actual bounded nearby pulse affected genuine target")
end
do
	local f=fixture("TetherHarpoon",false)
	check(f.Control("Tap"),"padded fictional control accepted")
	f.SetClear(false);f.Step(.5)
	check(f.Fish.Guard==f.Fish.GuardMax,"obstruction appeared during charge: no effect")
	f.SetClear(true);f.Step(4.6)
	check(f.Control("Tap"),"retry after cooldown")
	f.Step(.5)
	check(f.Fish.SlowUntil>f.Now() and f.Fish.Guard<f.Fish.GuardMax,"bounded fictional movement modifier")
end
do
	local f=fixture("ArcLance",false)
	check(not f.Control("Tap"),"Arc requires deliberate hold")
	check(f.Control("Hold"),"Arc begin")
	f.Step(.1)
	local g=f.Fish.Guard
	f.Step(.5) -- no refresh, automatic stop
	check(f.Service:Snapshot(44).Control.Slots[1].Phase=="Cooling" and f.Fish.Guard==g,"no AFK channel pressure")
	f.Step(3);check(f.Control("Hold"),"ready after cooling")
	for _=1,18 do f.Step(.10);f.Control("Hold") end
	check(f.Fish.Guard<g,"actual repeated manual hold applies bounded pressure")
	check(f.A:GetOwnerState(44).PodCount==0,"zero guard never auto grants")
	check(f.Control("Release"),"explicit release")
end
do
	local f=fixture("BubbleRepeater",false)
	f.Fish.Position=V.new(0,-12,9)
	check(not f.Control("Tap"),"rear target requires manual turn")
	f.Fish.Position=V.new(0,-12,-80)
	check(not f.Control("Tap"),"out of fictional range")
	f.Fish.Position=V.new(0,-12,-9)
	f.SetClear(false);check(not f.Control("Tap"),"clear-path required")
	f.SetClear(true)
	for i=1,150 do f.Req("Control",{Intent="Tap",Slot=1,TargetId=f.Fish.Id}) end
	check(f.Fish.Guard>=0 and f.Fish.Guard<f.Fish.GuardMax,"rate/cooldown limits, no negative Guard")
end
print("V12 fictional arcade control checks: "..n)
