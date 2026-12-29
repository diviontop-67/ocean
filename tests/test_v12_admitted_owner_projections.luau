-- Strict equivalence of the narrow server-only ownership reads. No
-- engine/live network claims; actual production registry and motion service.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local Slots=require("../src/aquarium/PlotRegistry")
local Service=require("../src/submarine/SubmarineSessionService")
local C=require("../src/submarine/SubmarineConfig")
local plots=Slots.new(6)
local uids={106,201,101,45,90,202}
local leases,people,admissions,roots={},{},{},{}
local revisions=0
local function actualAdmission(uid,generation,plotId)
	return people[uid]==true and plots:Owns(uid,plotId,generation)and leases[uid]==true
end
local function previousAdmission(uid,generation,plotId)
	local a=plots:GetAdmission(uid)
	return people[uid]==true and a~=nil and a.Generation==generation and a.PlotId==plotId and leases[uid]==true
end
local checks=0
local function check(v,msg)checks+=1;assert(v,msg)end
local function proveAdmission()
	for _,uid in ipairs({106,201,101,45,90,202,300,400})do
		for _,plotId in ipairs({table.unpack(C.PlotIds)})do
			for gen=0,5 do
				check(actualAdmission(uid,gen,plotId)==previousAdmission(uid,gen,plotId),"identical slot/generation/ready/lease gate")
			end
		end
	end
end
local svc=Service.new({Now=function()return 100 end,WorldSessionId="projection-fixture",
	DockPose=function()return CFrame.new(185,-10,-48)end,
	RegionAt=function()return {Id="Fresh",WaterType="Freshwater"}end,
	CurrentAdmission=actualAdmission,OwnsFrame=function()return true end,
	CanBoard=function()return false,"TooFar"end,OnBoard=function()return false end,OnExit=function()end,
	FilterMotion=function(_,_,_,x)return x end,MoveVehicle=function()return true end,
	CreateVehicle=function(uid,_,_,_,gen)
		local root={Uid=uid,Gen=gen};roots[uid]=root
		return {Root=root}
	end,
	DestroyVehicle=function()end,PublishState=function()revisions+=1 end,
})
for _,uid in ipairs(uids)do
	people[uid]=true;leases[uid]=true
	local ok,a=plots:Reserve(uid);check(ok,"actual reserved slot")
	check(not actualAdmission(uid,a.Generation,a.PlotId),"reservation alone admits no pilot")
	proveAdmission()
	local ready,activated=plots:Activate(uid,a.Generation);check(ready,"exact activation")
	admissions[uid]=activated
	proveAdmission()
	check(svc:Admit(uid,activated),"six distinct admitted carriers")
end
local function compareProjections()
	local all=svc:GetAllStates()
	local expected={}
	for _,s in ipairs(all)do expected[#expected+1]=s.OwnerUserId end
	local originalSnapshots=svc._snapshot
	svc._snapshot=function()error("narrow read must never allocate full DTO")end
	local originalRevisionCount=revisions
	local ids=svc:GetAdmittedOwnerIds()
	check(#ids==#expected,"equal owner membership")
	for i,id in ipairs(ids)do
		check(id==expected[i]and(i==1 or ids[i-1]<id),"identical sorted owner order")
		check(svc:GetCurrentRoot(id)==roots[id]and roots[id].Uid==id,"own root only")
		local s=svc.Owners[id]
		check(svc:GetVehicleRoot(id,s.Generation)==roots[id],"current generation unchanged")
		check(svc:GetVehicleRoot(id,s.Generation+1)==nil,"stale generation denied")
	end
	for _,uid in ipairs(uids)do
		if not table.find(expected,uid)then check(svc:GetCurrentRoot(uid)==nil,"unadmitted owner root denied")end
	end
	check(svc:GetCurrentRoot(999)==nil,"unknown owner root denied")
	check(revisions==originalRevisionCount,"bookkeeping never publishes or mutates revision")
	svc._snapshot=originalSnapshots
end
compareProjections()
leases[106]=false;people[202]=false
proveAdmission();compareProjections()
leases[106]=true;people[202]=true
-- Invalidate one ready plot and immediately reuse it for another owner.
local a=admissions[101]
local oldGen=svc:GetState(101).Generation
local oldRoot=roots[101]
check(plots:Release(101,a.Generation),"old slot retired")
proveAdmission();compareProjections()
check(svc:Remove(101,oldGen),"old carrier removed")
local ok,replacement=plots:Reserve(300);check(ok,"new slot reservation")
people[300]=true;leases[300]=true
check(not actualAdmission(300,replacement.Generation,replacement.PlotId),"replacement pending")
check(plots:Activate(300,replacement.Generation),"replacement activated")
check(svc:Admit(300,plots:GetAdmission(300)),"replacement private carrier")
proveAdmission();compareProjections()
check(svc:GetCurrentRoot(101)==nil and svc:GetCurrentRoot(300)~=oldRoot,"never reuse prior owner's root")
-- Same uid, new generation returns only the replacement's current root.
local oldState=svc:GetState(201);local oldCarrier=roots[201]
check(svc:SetFrame(201,oldState.Generation,C.DefaultFrame),"owned docked frame rebuild")
check(svc:GetCurrentRoot(201)==roots[201]and roots[201]~=oldCarrier,"fresh exact root")
check(svc:GetVehicleRoot(201,oldState.Generation)==nil,"old carrier generation retired")
compareProjections()
svc:Destroy();compareProjections();check(#svc:GetAdmittedOwnerIds()==0,"destroyed registry has no owners")
print(string.format("V1.2 admitted-owner projections: %d checks; exact authority, ordering, generation, privacy and no DTO allocation",checks))
