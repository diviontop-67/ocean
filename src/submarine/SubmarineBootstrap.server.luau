--!nonstrict
-- One ownership root for the V1.2 experience. The old experience remains
-- the default; no V1.2 data acquisition occurs in menu/lobby servers.
local Workspace=game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"then return end
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local ServerScriptService=game:GetService("ServerScriptService")
local Run=game:GetService("RunService")
local Http=game:GetService("HttpService")
local DataStore=game:GetService("DataStoreService")
local Text=game:GetService("TextService")
local QA=Run:IsStudio()and Workspace:GetAttribute("TT_SubmarineQA")==true
local function mod(parent,folder,name)return require(parent:WaitForChild(folder):WaitForChild(name))end
local C=mod(ReplicatedStorage,"SubmarineShared","SubmarineConfig")
local Context=mod(ReplicatedStorage,"SubmarineShared","SubmarineInteractionContext")
local WorldConfig=mod(ReplicatedStorage,"OverhaulWorldShared","WorldConfig")
local WorldBuilder=mod(ServerScriptService,"OverhaulWorldServer","WorldBuilder")
local Service=mod(ServerScriptService,"SubmarineServer","SubmarineSessionService")
local Adapter=mod(ServerScriptService,"SubmarineServer","SubmarineWorldAdapter")
local Store=mod(ServerScriptService,"AquariumServer","ProfileStore")
local Aquarium=mod(ServerScriptService,"AquariumServer","AquariumService")
local Migration=mod(ServerScriptService,"AquariumServer","LegacyMigration")
local Encounter=mod(ServerScriptService,"SubcaptureServer","CreatureEncounterService")
local Capture=mod(ServerScriptService,"SubcaptureServer","SubCaptureService")
local function accepted(p)
	if p.Parent~=Players then return false end
	if QA then return true end
	local sid=p:GetAttribute("VoyageSessionId")
	return Workspace:GetAttribute("VoyageRuntimeMode")=="Game"and p:GetAttribute("VoyageMode")=="Game"and type(sid)=="string"and #sid>0
end
-- Only the existing authoritative game validator can admit actual players.
-- QA direct entry is an explicit Studio-only fixture with an in-memory store.
while true do
	local ready=false
	for _,p in ipairs(Players:GetPlayers())do if accepted(p)then ready=true;break end end
	if ready then break end
	task.wait(.2)
end
local function fail(reason)
	Workspace:SetAttribute("TT_SubmarineRuntimeError",tostring(reason):sub(1,180))
	warn("[SubmarineV12] "..tostring(reason))
end
local function folder(parent,name)
	local found=parent:FindFirstChild(name)
	if found then assert(found:IsA("Folder"),"Unexpected namespace "..name);return found end
	local f=Instance.new("Folder");f.Name=name;f.Parent=parent;return f
end
local namespace=folder(folder(ReplicatedStorage,"TempestTide"),"V12")
local templates=namespace:FindFirstChild("Templates")
local submarineTemplates=templates and templates:FindFirstChild("Submarines")
-- Template registry is source-owned; no fabricated asset IDs or published
-- upload. Explicit Studio QA alone permits transparent native blockouts.
if not QA then
	if not templates or not submarineTemplates then fail("Missing imported V1.2 templates");return end
	for id in pairs(C.Frames)do
		local t=submarineTemplates:FindFirstChild(id)
		local marker=t and t:FindFirstChild("SubRoot",true)
		local axis=t and t:GetAttribute("TT_SubAxis")
		if not t or not t:IsA("Model")or not marker or (not marker:IsA("BasePart")and not marker:IsA("Attachment"))
			or (axis~="AuthorPosX"and axis~="RuntimeNegZ")then fail("Missing verified submarine template "..id);return end
	end
end
local world,why=WorldBuilder.Build(Workspace,{templates=templates and templates:FindFirstChild("World"),allowFallback=QA})
if not world then fail(why or "WorldBuildFailed");return end
local sid=Http:GenerateGUID(false)
Workspace:SetAttribute("TT_V12WorldSessionId",sid)
Workspace:SetAttribute("TT_SubmarineRuntimeReady",false)
local remotes=folder(namespace,"Remotes")
local R={}
for _,name in ipairs({"SubInput","SubRelease","SubAction","SubState","SubResult","SubCaptureRequest","SubCaptureState","SubCaptureResult","AquariumAction","AquariumOwnerState","AquariumOwnerResult","AquariumPlotsRequest","AquariumPlotsState"})do
	local class=if name=="SubInput"then "UnreliableRemoteEvent"else "RemoteEvent"
	local existing=remotes:FindFirstChild(name)
	if existing and not existing:IsA(class)then fail("Incorrect remote type "..name);return end
	local r=existing or Instance.new(class);r.Name=name;r.Parent=remotes;R[name]=r
end
local function now()return Workspace:GetServerTimeNow()end
local people,arrivalIds,admitting,nextAdmission,releasing,budgets={},{},{},{},{},{}
local function uidOf(p)
	return if QA and p.UserId<0 then 1000000000-p.UserId else p.UserId
end
local function getPlayer(uid)local p=people[uid];return if p and p.Parent==Players then p else nil end
local function currentPlayer(uid)
	local p=getPlayer(uid);if not p or not accepted(p)then return nil end
	if not QA and arrivalIds[uid]~=p:GetAttribute("VoyageSessionId")then return nil end
	return p
end
local function send(remote,uid,dto)
	local p=currentPlayer(uid);if p then remote:FireClient(p,dto)end
end
local backend,legacy
if QA then
	local values={}
	backend={GetAsync=function(_,k)return values[k]end,UpdateAsync=function(_,k,fn)local v=fn(values[k]);if v~=nil then values[k]=v end;return v end}
	legacy=function()return true,{Version=1,Status="Complete",MigratedAt=os.time(),LegacyProfileFound=false,LegacyFishingFound=false}end
else
	backend=DataStore:GetDataStore(Store.StoreName)
	legacy=Migration.new(DataStore:GetDataStore(Migration.ProfileStoreName),DataStore:GetDataStore(Migration.FishingStoreName),os.time)
end
local store=Store.new({StoreName=Store.StoreName,Backend=backend,LegacyReader=legacy,Clock=os.time,Token=function()return Http:GenerateGUID(false)end,JobId=game.JobId})
local vehicle,encounter,capture
local adapter=Adapter.new({World=world,Workspace=Workspace,WorldConfig=WorldConfig,PlayerForUid=getPlayer,Templates=submarineTemplates,AllowFallback=QA})
local function actorPosition(uid)
	local p=currentPlayer(uid);local char=p and p.Character
	local h=char and char:FindFirstChildOfClass("Humanoid")
	local root=char and char:FindFirstChild("HumanoidRootPart")
	if not h or h.Health<=0 or h.SeatPart or not root or not root:IsA("BasePart")then return nil end
	local assembly=root.AssemblyRootPart
	return if assembly and assembly:IsDescendantOf(char)then root.Position else nil
end
local function isDocked(uid,gen)
	local s=vehicle and vehicle:GetState(uid)
	return s~=nil and vehicle:GetPlotGeneration(uid,s.Generation)==gen and vehicle:IsDocked(uid,s.Generation)
end
local function canCapture(uid,gen,frameId)
	local s=vehicle and vehicle:GetState(uid)
	return s~=nil and s.FrameId==frameId and vehicle:GetPlotGeneration(uid,s.Generation)==gen and vehicle:CanCapture(uid,s.Generation)
end
local aquarium
local function authorize(uid,action,payload,admission)
	local pos=actorPosition(uid)
	if not pos or not isDocked(uid,admission.Generation)then return false end
	local ctx=Context.Resolve(world,WorldConfig,pos,uid,admission.PlotId,admission.Generation)
	return Context.Authorize(ctx,action,payload,aquarium:GetOwnerState(uid))
end
aquarium=Aquarium.new({Store=store,Clock=os.time,Capacity=6,AuthorizeOwner=authorize,IsDocked=isDocked,CanCapture=canCapture,
	FilterName=function(uid,name)local p=currentPlayer(uid);if not p or p.UserId<=0 then return if QA then "QA Aquarium"else nil end
		local result=Text:FilterStringAsync(name,p.UserId,Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end})
local function publishPlots()
	local rows=aquarium:GetPublicPlotList()
	for _,p in pairs(people)do if currentPlayer(uidOf(p))==p then R.AquariumPlotsState:FireClient(p,rows)end end
end
local plotRevisions={}
local function updatePlot(plotId)
	local dto=aquarium:GetPublicPlot(plotId)
	if not dto then return end
	dto.Revision=dto.Revision or 0
	local old=plotRevisions[plotId]
	-- Dirty visual/forecast changes are handled by the builder, not client input.
	if not old or old.Generation~=dto.Generation or old.Revision~=dto.Revision or old.VisibleVisitorTarget~=dto.VisibleVisitorTarget then
		local ok=WorldBuilder.SetPlotState(world,dto)
		if ok then plotRevisions[plotId]=dto end
	end
end
local function profileChanged(uid)
	local p=aquarium:GetOwnerState(uid)
	if p then send(R.AquariumOwnerState,uid,p);updatePlot(p.PlotId);publishPlots()end
end
local function onDock(uid,gen,plotGen,receipt)
	task.spawn(function()
		while currentPlayer(uid)and isDocked(uid,plotGen)do
			local state=vehicle:GetState(uid)
			if not state or state.Generation~=gen then return end
			local ok,reason=aquarium:Unload(uid,plotGen,receipt)
			if ok then profileChanged(uid);vehicle:CompleteDockTransaction(uid,gen,receipt,true);return end
			vehicle:CompleteDockTransaction(uid,gen,receipt,false)
			if reason~="SavePending"and reason~="ProfileBusy"and reason~="ProfileUnavailable"then
				local p=getPlayer(uid);if p then p:SetAttribute("TT_V12AdmissionError",tostring(reason))end
			end
			task.wait(2)
		end
	end)
	return true
end
local function bound(method)return function(...)return adapter[method](adapter,...)end end
vehicle=Service.new({Now=now,WorldSessionId=sid,DockPose=bound("DockPose"),RegionAt=bound("RegionAt"),FilterMotion=bound("FilterMotion"),
	CreateVehicle=bound("CreateVehicle"),MoveVehicle=bound("MoveVehicle"),DestroyVehicle=bound("DestroyVehicle"),
	CanBoard=function(uid,plotId,pose,id)local owner=aquarium:GetOwnerState(uid);return owner~=nil and owner.ActiveFrame==id and adapter:CanBoard(uid,plotId,pose,id)end,OnBoard=bound("OnBoard"),OnExit=bound("OnExit"),IsLiving=bound("IsLiving"),
	CurrentAdmission=function(uid,gen,plotId)
		local a=aquarium:GetAdmission(uid)
		return currentPlayer(uid)~=nil and a~=nil and a.Generation==gen and a.PlotId==plotId and store:HasActiveLease(uid)
	end,
	OwnsFrame=function(uid,gen,id)local p=aquarium:GetOwnerState(uid);return p~=nil and p.Generation==gen and p.OwnedFrames[id]~=nil end,
	OnDocked=onDock,
	PublishState=function(uid,state)
		local p=currentPlayer(uid);if not p then return end
		p:SetAttribute("TT_SubmarinePhase",state.Phase);p:SetAttribute("TT_V12VehicleId",state.VehicleId)
		p:SetAttribute("TT_V12Generation",state.Generation)
		R.SubState:FireClient(p,state)
	end,
	PublishResult=function(uid,result)send(R.SubResult,uid,result)end,
	OnRemoved=function(uid,gen,_,reason)
		if reason~="AdmissionLost"then return end
		task.spawn(function()
			local a=aquarium:GetAdmission(uid)
			if a and a.Generation==gen then aquarium:Release(uid,gen);updatePlot(a.PlotId);publishPlots()end
			local p=getPlayer(uid);if p then p:SetAttribute("TT_SubmarinePhase",nil);p:SetAttribute("TT_V12AdmissionError","ProfileUnavailable")end
		end)
	end})
local function clearPath(a,b)
	if typeof(a)~="Vector3"or typeof(b)~="Vector3"then return false end
	local d=b-a;if d.Magnitude<.01 then return true end
	return Workspace:Raycast(a,d,adapter.Raycast)==nil
end
encounter=Encounter.new({Now=now,WorldId=sid,ClearPath=clearPath,
	ValidPosition=function(p,r,zone)
		local region=WorldConfig.RegionAt(p)
		if not region or not zone or region.WaterType~=zone.WaterType then return false end
		local diameter=math.max(.2,math.min(24,r*2))
		return not adapter:_solidOverlap(CFrame.new(p),Vector3.one*diameter)
	end,
	Damage=function(uid,gen,amount,reason)vehicle:ApplyDamage(uid,gen,amount,reason)end,
	Hold=function(uid,gen,untilTime)vehicle:ApplyMovementModifier(uid,gen,"CreatureHold",.55,math.min(untilTime,now()+10))end})
encounter:ConfigureWorld(WorldConfig)
capture=Capture.new({Now=now,ClearPath=clearPath,Vehicle=vehicle,Encounter=encounter,Aquarium=aquarium,OnSecured=function(uid)profileChanged(uid)end})
local function authenticated(p)
	local uid=uidOf(p)
	return if currentPlayer(uid)==p and aquarium:GetAdmission(uid)then uid else nil
end
local function budget(uid,key,rate,burst)
	local k=tostring(uid)..":"..key;local t=now();local b=budgets[k]or{At=t,Tokens=burst}
	b.Tokens=math.min(burst,b.Tokens+math.max(0,t-b.At)*rate);b.At=t;budgets[k]=b
	if b.Tokens<1 then return false end;b.Tokens-=1;return true
end
R.SubInput.OnServerEvent:Connect(function(p,payload)local uid=authenticated(p);if uid then vehicle:HandleInput(uid,payload)end end)
R.SubRelease.OnServerEvent:Connect(function(p,gen,epoch)local uid=authenticated(p);if uid then vehicle:HandleRelease(uid,gen,epoch)end end)
R.SubAction.OnServerEvent:Connect(function(p,payload)local uid=authenticated(p);if uid then vehicle:HandleAction(uid,payload)end end)
R.SubCaptureRequest.OnServerEvent:Connect(function(p,payload)
	local uid=authenticated(p);if not uid then return end
	local ok,reason=capture:Handle(uid,payload)
	if type(payload)=="table"and type(payload.SessionId)=="string"and #payload.SessionId<=128 and type(payload.Sequence)=="number"and payload.Sequence==payload.Sequence then
		send(R.SubCaptureResult,uid,{SessionId=payload.SessionId,Sequence=payload.Sequence,Accepted=ok==true,Reason=reason})
	end
end)
R.AquariumAction.OnServerEvent:Connect(function(p,command)
	local uid=authenticated(p);if not uid or not budget(uid,"Owner",4,6)then return end
	local result=aquarium:ApplyOwner(uid,command)
	if result.Ok then
		local state=vehicle:GetState(uid);local profile=result.State
		if profile and state and profile.ActiveFrame~=state.FrameId then
			local selected,why=vehicle:SetFrame(uid,state.Generation,profile.ActiveFrame)
			if not selected then p:SetAttribute("TT_V12AdmissionError","FramePlacement:"..tostring(why))end
		end
		profileChanged(uid)
	end
	send(R.AquariumOwnerResult,uid,result)
end)
R.AquariumPlotsRequest.OnServerEvent:Connect(function(p)
	local uid=authenticated(p);if uid and budget(uid,"Read",1,3)then
		send(R.AquariumPlotsState,uid,aquarium:GetPublicPlotList());local state=aquarium:GetOwnerState(uid);if state then send(R.AquariumOwnerState,uid,state)end
	end
end)
local function placeAvatar(p,uid,plot)
	task.spawn(function()
		for _=1,60 do
			if currentPlayer(uid)~=p then return end
			local state=vehicle:GetState(uid)
			if state and state.Phase=="Docked"and adapter:PlaceAvatar(uid,plot)then return end
			task.wait(.1)
		end
	end)
end
local function admit(p)
	if not accepted(p)then return end
	local uid=uidOf(p);if uid<=0 or admitting[uid]or releasing[uid]or (nextAdmission[uid]or 0)>now()then return end
	if people[uid] and people[uid]~=p then return end
	if QA then
		Workspace:SetAttribute("VoyageRuntimeMode","Game");p:SetAttribute("VoyageMode","Game");p:SetAttribute("VoyageSessionId",sid)
	end
	people[uid]=p;arrivalIds[uid]=p:GetAttribute("VoyageSessionId");p:SetAttribute("TT_V12OwnerKey",uid)
	local old=vehicle:GetState(uid)
	if old then
		if old.Phase=="Docked"and not old.DockBusy then
			local owner=aquarium:GetOwnerState(uid)
			if owner and owner.ActiveFrame~=old.FrameId then
				local ok,reason=vehicle:SetFrame(uid,old.Generation,owner.ActiveFrame)
				p:SetAttribute("TT_V12AdmissionError",if ok then nil else "FramePlacement:"..tostring(reason));nextAdmission[uid]=now()+3
			end
		end
		return
	end
	admitting[uid]=true
	task.spawn(function()
		local ok,a=aquarium:Admit(uid)
		if currentPlayer(uid)~=p then aquarium:CancelAdmission(uid);admitting[uid]=nil;return end
		if ok then
			local owner=aquarium:GetOwnerState(uid)
			local made,reason=vehicle:Admit(uid,a,owner and owner.ActiveFrame)
			if made then
				p:SetAttribute("TT_V12AdmissionError",nil);p:SetAttribute("TT_V12PlotId",a.PlotId)
				profileChanged(uid);placeAvatar(p,uid,a.PlotId)
				if owner and (owner.PodCount+owner.LargePodCount)>0 then local s=vehicle:GetState(uid);vehicle:RecoverDockPods(uid,s.Generation)end
				if not p:GetAttribute("TT_V12CharacterHook")then
					p:SetAttribute("TT_V12CharacterHook",true)
					p.CharacterAdded:Connect(function()local state=aquarium:GetAdmission(uid);if state then placeAvatar(p,uid,state.PlotId)end end)
				end
			else
				p:SetAttribute("TT_V12AdmissionError",tostring(reason))
				aquarium:Release(uid,a.Generation);updatePlot(a.PlotId)
			end
		else p:SetAttribute("TT_V12AdmissionError",tostring(a))end
		admitting[uid]=nil;nextAdmission[uid]=now()+3
	end)
end
Players.PlayerRemoving:Connect(function(p)
	local uid=uidOf(p);if people[uid]~=p then return end
	local s=vehicle:GetState(uid);local a=aquarium:GetAdmission(uid)
	-- Explicit owner departure: scoped model/avatar cleanup before profile release.
	if s then vehicle:Remove(uid,s.Generation,"Leave")else local live=vehicle.Owners[uid];if live then vehicle:Remove(uid,live.Generation,"Leave")end end
	capture:RemovePlayer(uid);people[uid]=nil;arrivalIds[uid]=nil;releasing[uid]=true
	task.spawn(function()
		if a then aquarium:Release(uid,a.Generation);updatePlot(a.PlotId);publishPlots()else aquarium:CancelAdmission(uid)end
		for _=1,8 do if aquarium:RetryRelease(uid)then break end;task.wait(2)end
		releasing[uid]=nil;nextAdmission[uid]=nil
	end)
	for k in pairs(budgets)do if k:sub(1,#tostring(uid)+1)==tostring(uid)..":"then budgets[k]=nil end end
end)
local accum,poll,checkpoint=0,0,0
Run.Heartbeat:Connect(function(dt)
	vehicle:Step(dt)
	accum+=dt;poll+=dt;checkpoint+=dt
	if accum>=.1 then
		accum%=.1
		local states=vehicle:GetAllStates();local ids={}
		for _,s in ipairs(states)do ids[#ids+1]=s.OwnerUserId end
		encounter:SetActors(states);encounter:Step();capture:Step(ids)
		for _,uid in ipairs(ids)do send(R.SubCaptureState,uid,capture:Snapshot(uid))end
	end
	if poll>=1 then poll=0;for _,p in ipairs(Players:GetPlayers())do admit(p)end end
	if checkpoint>=55 then
		checkpoint=0
		for uid in pairs(people)do task.spawn(function()if aquarium:Checkpoint(uid)then profileChanged(uid)end end)end
	end
end)
game:BindToClose(function()
	vehicle:Destroy()
	local pending=0
	for uid in pairs(people)do
		pending+=1;task.spawn(function()aquarium:CancelAdmission(uid);aquarium:RetryRelease(uid);pending-=1 end)
	end
	local deadline=os.clock()+20
	while pending>0 and os.clock()<deadline do task.wait(.1)end
end)
Workspace:SetAttribute("TT_SubmarineRuntimeError",nil)
Workspace:SetAttribute("TT_SubmarineRuntimeReady",true)
for _,p in ipairs(Players:GetPlayers())do admit(p)end
