-- The actual capture->specimen->unload->exhibit route; only engine movement and
-- the persistent DataStore backend are test doubles. Six simultaneous owners.
local R=require("@lune/roblox")
local V,C=R.Vector3,R.CFrame
local Catalog=require("../src/subcapture/CreatureCatalog")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local Aquarium=require("../src/aquarium/AquariumService")
local ProfileStore=require("../src/aquarium/ProfileStore")
local Profile=require("../src/aquarium/AquariumProfile")
local AquaCatalog=require("../src/aquarium/AquariumCatalog")
local CompleteChallenge=require('./helpers/CompleteCaptureChallenge')
local now=10000
local token=0
local function clock() return math.floor(now) end
local db={Rows={},FailAfter=false}
function db:GetAsync(key) return Profile.Copy(self.Rows[key]) end
function db:UpdateAsync(key,fn)
	local next=fn(Profile.Copy(self.Rows[key]))
	if next then self.Rows[key]=Profile.Copy(next) end
	if self.FailAfter then self.FailAfter=false;error("induced response lost after write") end
	return Profile.Copy(next)
end
local store=ProfileStore.new({Backend=db,Clock=clock,Token=function() token+=1;return "test-"..token end,
	StoreName=ProfileStore.StoreName,LegacyReader=function() return true,{Version=1,Status="Complete"} end})
local actors={}
local vehicle={}
function vehicle:GetState(uid) return actors[uid] end
function vehicle:SetCaptureMode(uid,generation,on)
	if not actors[uid] or actors[uid].Generation~=generation then return false end
	actors[uid].Phase=on and "Capture" or "Flight";return true
end
local aquarium=Aquarium.new({Store=store,Clock=clock,Capacity=6,AuthorizeOwner=function() return true end,
	VerifyExpedition=function(uid,generation,id)local a=actors[uid];return a and a.PlotGeneration==generation and a.ExpeditionId==id end,
	IsDocked=function(uid) return actors[uid] and actors[uid].Phase=="Docked" end,
	CanCapture=function(uid,gen,frame)
		local a=actors[uid];return a and a.Phase=="Capture" and a.FrameId==frame and aquarium:GetAdmission(uid).Generation==gen
	end})
-- Lua locals are not captured by closures in their own initializer:
aquarium.CanCapture=function(uid,gen,frame)
	local a=actors[uid];local admission=aquarium:GetAdmission(uid)
	return a and a.Phase=="Capture" and a.FrameId==frame and admission and admission.Generation==gen
end
local count=0
local function check(value,label) assert(value,label);count+=1 end
for _,id in ipairs(Catalog.Order) do
	local c,a=Catalog.Get(id),AquaCatalog.Species[id]
	check(a and a.Coins==c.Sell and a.Attraction==c.Attraction,id.." canonical price/appeal")
end
local enc=Encounter.new({Now=function() return now end,WorldId="test-world-unique-1",ClearPath=function() return true end})
enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-10,0),HalfExtents=V.new(80,8,80)})
local secured={}
local capture=Capture.new({Now=function() return now end,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,
	ClearPath=function() return true end,Spawn=function(f) f() end,OnSecured=function(uid,public,durable)
		table.insert(secured,{Uid=uid,Public=Profile.Copy(public),Durable=Profile.Copy(durable)})
	end})
local userIds={101,102,103,104,105,106}
local sequences={}
for _,uid in ipairs(userIds) do
	local ok,admission=aquarium:Admit(uid)
	check(ok and admission.Generation>0,"actual admitted plot")
	actors[uid]={OwnerUserId=uid,WorldSessionId="world",VehicleId="vehicle-"..uid,Generation=1,
		FrameId="GUPPY-01",Phase="Flight",Pose=C.new(0,-10,0),WaterType="Freshwater",Velocity=V.zero,
		PlotGeneration=admission.Generation,ExpeditionId="world:"..uid..":1:trip:1"}
	sequences[uid]=0
end
local function req(uid,action,p)
	sequences[uid]+=1
	local args={Action=action,SessionId=capture:Snapshot(uid).SessionId,Sequence=sequences[uid]}
	for k,val in pairs(p or {}) do args[k]=val end
	return capture:Handle(uid,args)
end
local function advance(dt) now+=dt;capture:Step(userIds) end
local fish=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(0,-11.25,-10.75),SizeClass="Standard",Seed=99})
for _,uid in ipairs(userIds) do
	check(req(uid,"Enter",{TargetId=fish.Id}),"six simultaneous explicit targets")
	check(req(uid,"Grab"),"six manual deploys")
end
advance(.5)
check(fish.Claim~=nil,"exactly one exclusive claim")
local skilled=assert(fish.ClaimOwner)
check(fish.ClaimStage=='Stabilizing' and capture:Snapshot(skilled).Phase=='CHALLENGE' and #secured==0,'physical contact reserves, not a secured reward')
for _,uid in ipairs(userIds)do check(aquarium:GetOwnerState(uid).PodCount==0,'no durable pod before timing challenge')end
local skillOk,skillWhy=CompleteChallenge(function()return capture:Snapshot(skilled)end,function(action,params)return req(skilled,action,params)end,advance)
check(skillOk,tostring(skillWhy));check(fish.ClaimStage=='Retrieving'and not capture.Pending[skilled]and #secured==0,'legal skill victory starts actual retrieval without receipt')
db.FailAfter=true
advance(.7)
local waiting=nil
for _,uid in ipairs(userIds) do if capture:Snapshot(uid).Saving then check(not waiting,"single owner pending");waiting=uid end end
check(waiting~=nil and fish.Claim~=nil,"durable response lost holds target")
local receipt="capture/"..fish.Id
check(Profile.Id(receipt) and #receipt<=88,"actual receipt sanitizer")
advance(2.1)
local sum=0
local winner=nil
for _,uid in ipairs(userIds) do
	local p=aquarium:GetOwnerState(uid)
	sum+=p.PodCount
	if p.PodCount==1 then winner=uid end
end
check(sum==1 and winner==waiting,"one actual durable award after ambiguous retry")
check(#secured==1 and secured[1].Uid==winner,"one server observer callback after confirmed receipt only")
local proof=secured[1];local exp=actors[winner].ExpeditionId
check(proof.Durable and proof.Durable.Location=="Pod" and proof.Durable.ExpeditionId==exp and proof.Durable.ReceiptId==receipt,"exact durable provenance survives ambiguous reconciliation")
check(proof.Public.Outcome=="Secured" and proof.Public.ReceiptId==receipt and proof.Public.Location==nil and proof.Public.ExpeditionId==nil,"public projection remains separate")
local visible=capture:Snapshot(winner).Result
check(visible and visible.ReceiptId==receipt and visible.ExpeditionId==nil and visible.Location==nil,"private receipt absent from actual client snapshot")
check(fish.State=="CAPTURED","secured authoritative registry state")
local state=aquarium:GetOwnerState(winner)
local specimenId
for id,s in pairs(state.Specimens) do specimenId=id;check(s.Location=="Pod" and s.Quality=="Perfect" and s.SpeciesId=="PEBBLEFIN","actual pod ledger") end
check(state.FishIndex.PEBBLEFIN~=nil and state.ResearchStars==1,"actual discovery and stars once")
local gen=aquarium:GetAdmission(winner).Generation
local replay,r=aquarium:SecureSpecimen(winner,gen,receipt,"PEBBLEFIN","Standard","GUPPY-01",1,"Perfect",nil,exp)
check(replay and r.SpecimenId==specimenId and aquarium:GetOwnerState(winner).PodCount==1,"actual durable receipt replay")
local loser=userIds[1]==winner and userIds[2] or userIds[1]
check(not aquarium:SecureSpecimen(loser,aquarium:GetAdmission(loser).Generation,receipt,"PEBBLEFIN","Standard","GUPPY-01",1,"Perfect",nil,actors[loser].ExpeditionId),"foreign immutable receipt rejected")
actors[winner].Phase="Docked"
local ok,unload=aquarium:Unload(winner,gen,"dock/world/"..winner.."/return",exp)
check(ok,"actual dock unload")
state=aquarium:GetOwnerState(winner)
check(state.PodCount==0 and state.Specimens[specimenId].Location=="Stored","unloaded to unique storage")
local tankId
for id,t in pairs(state.Aquarium.Tanks) do if t.WaterType=="Freshwater" then tankId=id;break end end
local result=aquarium:ApplyOwner(winner,{Sequence=state.NextSequence,RequestId="exhibit-first",Generation=gen,Action="Exhibit",Payload={SpecimenId=specimenId,TankId=tankId}})
check(result.Ok,"actual compatible exhibit")
state=aquarium:GetOwnerState(winner)
check(state.Specimens[specimenId].Location=="Exhibited" and state.Aquarium.Tanks[tankId].SpecimenId==specimenId,"unique exhibit placement")
check(state.Aquarium.VisitorsPerMin>=1,"living exhibit contributes actual forecast")
-- Also verify the ordinary immediate-confirmation path, not just a repaired
-- lost response. The old public result remains untouched and a true new trip
-- has its own exact immutable durable Location/Expedition identity.
actors[winner].ExpeditionId="world:"..winner..":1:trip:2";actors[winner].Phase="Flight"
local nextFish=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(0,-11.25,-10.75),SizeClass="Standard",Seed=100})
check(req(winner,"Enter",{TargetId=nextFish.Id})and req(winner,"Grab"),"new accepted expedition")
advance(.5);skillOk,skillWhy=CompleteChallenge(function()return capture:Snapshot(winner)end,function(action,params)return req(winner,action,params)end,advance);check(skillOk,tostring(skillWhy));advance(.7)
check(#secured==2 and secured[2].Uid==winner,"one fresh confirmed observer callback")
local fresh=secured[2]
check(fresh.Durable.Location=="Pod" and fresh.Durable.ExpeditionId==actors[winner].ExpeditionId and fresh.Durable.ReceiptId=="capture/"..nextFish.Id,"fresh exact durable provenance")
check(fresh.Public.ReceiptId==fresh.Durable.ReceiptId and fresh.Public.ExpeditionId==nil and fresh.Public.Location==nil,"fresh public result unchanged")

for _,uid in ipairs(userIds) do
	local p=aquarium:GetOwnerState(uid)
	check(Profile.Validate(store:Get(uid),uid),"six owner ledger valid")
end
print("Actual V12 capture-aquarium integration checks: "..count)
