--!nonstrict
-- One ownership root for the V1.2 experience. The old experience remains
-- the default; no V1.2 data acquisition occurs in menu/lobby servers.
local Workspace=game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"or game.PlaceId==98704929584390 or game.GameId==10791409101
	or (game.PlaceId==0)~=(game.GameId==0) then return end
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
local VisualRig=mod(ReplicatedStorage,"SubmarineShared","SubmarineVisualRig")
local WorldConfig=mod(ReplicatedStorage,"OverhaulWorldShared","WorldConfig")
local WorldBuilder=mod(ReplicatedStorage,"OverhaulWorldShared","WorldBuilder")
local VisitorFactory=mod(ServerScriptService,"OverhaulWorldServer","VisitorAvatarFactory")
local Service=mod(ServerScriptService,"SubmarineServer","SubmarineSessionService")
local Adapter=mod(ServerScriptService,"SubmarineServer","SubmarineWorldAdapter")
local CosmeticGear=mod(ServerScriptService,"SubmarineServer","SubmarineCosmeticGear")
local AquariumCatalog=mod(ReplicatedStorage,"AquariumShared","AquariumCatalog")
local MerchantCatalog=mod(ReplicatedStorage,"AquariumShared","MerchantCatalog")
local MerchantAccessService=mod(ServerScriptService,"AquariumServer","MerchantAccessService")
local Monetization=mod(ReplicatedStorage,"AquariumShared","MonetizationCatalog")
local PassEntitlement=mod(ServerScriptService,"AquariumServer","PassEntitlementService")
local Store=mod(ServerScriptService,"AquariumServer","ProfileStore")
local Aquarium=mod(ServerScriptService,"AquariumServer","AquariumService")
local Migration=mod(ServerScriptService,"AquariumServer","LegacyMigration")
local Research=mod(ServerScriptService,"AquariumServer","ResearchProgressionService")
local Environment=mod(ServerScriptService,"AquariumServer","EnvironmentalEventService")
local Metrics=mod(ServerScriptService,"AquariumServer","GameplayMetrics")
local Encounter=mod(ServerScriptService,"SubcaptureServer","CreatureEncounterService")
local Capture=mod(ServerScriptService,"SubcaptureServer","SubCaptureService")
local CapturePresentation=mod(ReplicatedStorage,"SubcaptureShared","SubCaptureClient")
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
local moduleTemplates=templates and templates:FindFirstChild("Modules")
-- Template registry is source-owned; no fabricated asset IDs or published
-- upload. Explicit Studio QA alone permits transparent native blockouts.
if not QA then
	local valid,missing=CapturePresentation.ValidateTemplates(templates and templates:FindFirstChild("Creatures"))
	if not valid then fail("Creature templates unavailable: "..table.concat(missing,", "));return end
	local modulesReady,moduleReason=CosmeticGear.ValidateTemplates(moduleTemplates)
	if not modulesReady then fail(moduleReason);return end
	if not templates or not submarineTemplates then fail("Missing imported V1.2 templates");return end
	for id in pairs(C.Frames)do
		local t=VisualRig.SelectTemplate(submarineTemplates,id)
		local marker=t and t:FindFirstChild("SubRoot",true)
		local axis=t and t:GetAttribute("TT_SubAxis")
		if not t or not t:IsA("Model")or not marker or (not marker:IsA("BasePart")and not marker:IsA("Attachment"))
			or (axis~="AuthorPosX"and axis~="RuntimeNegZ")then fail("Missing verified submarine template "..id);return end
		local rigValid,reason=VisualRig.ValidateTemplate(t,id)
		if not rigValid then fail(id..":"..tostring(reason));return end
	end
end
-- Explicit server-only native construction opt-in. A bad enabled receipt
-- stops before world creation or opening any persisted profile; never
-- silently roll a schema4 save back into the old free-room builder.
local constructionDomain,constructionRuntime
local aquariumServer=ServerScriptService:FindFirstChild("AquariumServer")
local constructionConfig=aquariumServer and aquariumServer:FindFirstChild("AquariumConstructionNativeConfig")
if constructionConfig then
 local ok,cfg=pcall(require,constructionConfig)
 if not ok or type(cfg)~="table"then fail("Construction configuration unavailable");return end
 if cfg.Enabled==true then
  local ready,domain,runtime=pcall(function()
   local Domain=mod(ServerScriptService,"AquariumServer","AquariumConstructionDomain")
   local Runtime=mod(ServerScriptService,"AquariumServer","AquariumConstructionNativeRuntime")
   local d=Domain.new({PricingApprovalSHA256=cfg.PricingApprovalSHA256})
   local r,why=Runtime.new({Domain=d,Receipt=cfg.Receipt,NativeTemplates=cfg.NativeTemplates,VerifyPlacementReceipt=cfg.VerifyPlacementReceipt,
    ApplyVerifiedPlotPresentation=cfg.ApplyVerifiedPlotPresentation,ReadInstalledNativeReadiness=cfg.ReadInstalledNativeReadiness,ClearVerifiedPlotPresentation=cfg.ClearVerifiedPlotPresentation})
   assert(r and r:IsReady(),why or "Native construction receipt required");return d,r
  end)
  if not ready then fail("Construction world unavailable: "..tostring(domain));return end
  constructionDomain,constructionRuntime=domain,runtime
 end
end
local world,why=WorldBuilder.Build(Workspace,{templates=templates and templates:FindFirstChild("World"),allowFallback=QA,catalog=AquariumCatalog,constructionRuntime=constructionRuntime})
if not world then fail(why or "WorldBuildFailed");return end
-- Stage-1 authored terrain preflight is deliberately private, explicit and
-- non-admitting. The actual canonical floor/region/physics and current art
-- remain exactly as built even when native templates pass this source gate.
if QA and Workspace:GetAttribute("TT_TerrainPreflightRequested")==true then
 -- Optional server-only source never replicates to a client. A partial
 -- private Studio sync cannot wait indefinitely or block the old world.
 local terrainFolder=ServerScriptService:FindFirstChild("OverhaulWorldServer")
 local source=terrainFolder and terrainFolder:FindFirstChild("TerrainAdmission")
 local available=source~=nil and source:IsA("ModuleScript")
 local checked,result=false,nil
 if available then
  checked,result=pcall(function()
   local Admission=require(source)
   return Admission.Preflight({Requested=true,PrivateStudio=true,Templates=templates,WorldConfig=WorldConfig,Frames=C.Frames})
  end)
 end
 world:SetAttribute("TT_TerrainAdmissionActive",false)
 world:SetAttribute("TT_TerrainPreflightStatus",if not available then "MissingTerrainPreflightModule" elseif checked and result then result.Status else "PreflightError")
 -- All requested-run diagnostics belong to this exact result; never
 -- retain stale positive counts or a previous candidate on a partial sync.
 local proof=if checked and type(result)=="table"then result else nil
 world:SetAttribute("TT_TerrainCandidateDigest",if proof then proof.CandidateDigest else nil)
 world:SetAttribute("TT_TerrainPreflightVisualNodes",if proof then proof.VisualNodes or 0 else 0)
 world:SetAttribute("TT_TerrainPreflightProxyNodes",if proof then proof.ProxyNodes or 0 else 0)
 world:SetAttribute("TT_TerrainPreflightSourcePassed",proof~=nil and proof.SourcePreview==true)
end
local visitorTemplates=if templates then VisitorFactory.Start(templates)else nil
if visitorTemplates then VisitorFactory.MountMerchants(world,visitorTemplates)end
local sid=Http:GenerateGUID(false)
Workspace:SetAttribute("TT_V12WorldSessionId",sid)
Workspace:SetAttribute("TT_SubmarineRuntimeReady",false)
local remotes=folder(namespace,"Remotes")
local R={}
for _,name in ipairs({"SubInput","SubRelease","SubAction","SubState","SubResult","SubCaptureRequest","SubCaptureState","SubCaptureResult","AquariumAction","AquariumOwnerState","AquariumOwnerResult","AquariumPlotsRequest","AquariumPlotsState","AquariumUnloadResult","ResearchState","WorldEventState","MerchantOpen","MerchantState","PassState","PassPromptRequest","PassPromptResult"})do
	local class=if name=="SubInput"then "UnreliableRemoteEvent"else "RemoteEvent"
	local existing=remotes:FindFirstChild(name)
	if existing and not existing:IsA(class)then fail("Incorrect remote type "..name);return end
	local r=existing or Instance.new(class);r.Name=name;r.Parent=remotes;R[name]=r
end
local function now()return Workspace:GetServerTimeNow()end
local metrics=Metrics.new({Now=now})
local merchantAccess=MerchantAccessService.new({Now=now,Duration=90})
local merchantPublished={}
local people,arrivalIds,admitting,nextAdmission,releasing,budgets={},{},{},{},{},{}
local closing=false
local terminalAdmissions={};local nextCosmeticRetry={}
local function uidOf(p)
	return if QA and p.UserId<0 then 1000000-p.UserId else p.UserId
end
local function getPlayer(uid)local p=people[uid];return if p and p.Parent==Players then p else nil end
local function currentPlayer(uid)
	local p=getPlayer(uid);if not p or not accepted(p)then return nil end
	if not QA and arrivalIds[uid]~=p:GetAttribute("VoyageSessionId")then return nil end
	return p
end
local function send(remote,uid,dto)
	local p=currentPlayer(uid);if p then
  if constructionRuntime and remote==R.AquariumOwnerState then pcall(constructionRuntime.PublishPreviews,constructionRuntime,p,uid,dto)end
  pcall(function()remote:FireClient(p,dto)end)
 end
end
local backend,legacy,getOptions,canWrite
if QA then
	local values={}
	backend={GetAsync=function(_,k)return values[k]end,UpdateAsync=function(_,k,fn)local v=fn(values[k]);if v~=nil then values[k]=v end;return v end}
	legacy=function()return true,{Version=1,Status="Complete",MigratedAt=os.time(),LegacyProfileFound=false,LegacyFishingFound=false}end
else
	backend=DataStore:GetDataStore(Store.StoreName)
	getOptions=Instance.new("DataStoreGetOptions");getOptions.UseCache=false
	canWrite=function()
		return DataStore:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead)>3
			and DataStore:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)>3
	end
	legacy=Migration.new(DataStore:GetDataStore(Migration.ProfileStoreName),DataStore:GetDataStore(Migration.FishingStoreName),os.time,getOptions)
end
local store=Store.new({StoreName=Store.StoreName,Backend=backend,ConstructionDomain=constructionDomain,LegacyReader=legacy,GetOptions=getOptions,CanWrite=canWrite,MeasureSize=function(value)return #Http:JSONEncode(value)end,Clock=os.time,Token=function()return Http:GenerateGUID(false)end,JobId=game.JobId})
local vehicle,encounter,capture,research,environment
local crashRecords={};local pendingDepartures={}
local cosmeticGear=CosmeticGear.new(moduleTemplates)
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
local function canCapture(uid,gen,frameId,expeditionId)
	local s=vehicle and vehicle:GetState(uid)
	return s~=nil and s.FrameId==frameId and vehicle:GetPlotGeneration(uid,s.Generation)==gen
		and vehicle:CanCapture(uid,s.Generation)and type(expeditionId)=="string"and s.ExpeditionId==expeditionId
end
local function verifyExpedition(uid,gen,expeditionId)
	if type(expeditionId)~="string"then return false end
	local state=vehicle and vehicle:GetState(uid)
	if state and vehicle:GetPlotGeneration(uid,state.Generation)==gen and state.ExpeditionId==expeditionId then return true end
	local record=crashRecords[uid] or pendingDepartures[uid]
	return record~=nil and record.PlotGeneration==gen and record.ExpeditionId==expeditionId
end

local aquarium
-- Permanent paid benefits derive only from a live verified ownership check
-- on an accepted current server admission. A shipped nil ID and explicit
-- Studio QA never even acquire MarketplaceService. No ownership is saved.
local validPassIds=Monetization.ValidateConfiguredIds(Monetization.ConfiguredIds)
local moneyPassId=Monetization.GetConfiguredId("DoubleMoney",validPassIds)
local passConfigured=not QA and moneyPassId~=nil
local marketplace=if passConfigured then game:GetService("MarketplaceService")else nil
local passAdmissions,passPublished,passEffective,passPromptSerial,passPromptBusy={},{},{},{},{}
local function passAdmissionCurrent(uid,gen,worldId,p,plotId)
	local a=aquarium and aquarium:GetAdmission(uid)
	return worldId==sid and p~=nil and currentPlayer(uid)==p and a~=nil and a.Generation==gen and a.PlotId==plotId and store:HasActiveLease(uid)
end
local passService
local function publishPass(uid,force,snapshot)
	local record=passAdmissions[uid]
	if not record or not passAdmissionCurrent(uid,record.Generation,sid,record.Player,record.PlotId)then return end
	local dto=snapshot or passService:Snapshot(uid,record.Generation)
	if type(dto)~="table"or dto.OwnerUserId~=uid or dto.Generation~=record.Generation or dto.PlotId~=record.PlotId or dto.WorldSessionId~=sid then return end
	local key=tostring(dto.PlotId)..":"..tostring(dto.Generation)..":"..tostring(dto.Revision)
	if force or passPublished[uid]~=key then passPublished[uid]=key;send(R.PassState,uid,dto)end
	-- A changed settled ownership state affects advisory base/2× previews.
	-- Publish the same durable revision with refreshed *private* presentation
	-- only once on actual status change, not on each transient Checking tick.
	local offer=dto.Offers and dto.Offers.DoubleMoney
	if offer and offer.Checking~=true and offer.Status~="Disabled"and offer.Status~="Unverified"and passEffective[uid]~=offer.Status then
		passEffective[uid]=offer.Status;local owner=aquarium:GetOwnerState(uid)
		if owner and owner.Generation==record.Generation and owner.PlotId==record.PlotId then send(R.AquariumOwnerState,uid,owner)end
	end
end
passService=PassEntitlement.new({MarketplaceService=marketplace,Clock=now,GetCurrentPlayer=currentPlayer,IsAdmissionCurrent=passAdmissionCurrent,
	ConfiguredIds=Monetization.ConfiguredIds,GamePassInfoType=Enum.InfoType.GamePass,PlatformDisabled=QA,
	OnChanged=function(uid,gen,worldId,dto)if worldId==sid then local a=passAdmissions[uid];if a and a.Generation==gen then publishPass(uid,false,dto)end end end})
local function removePass(uid,gen)
	local record=passAdmissions[uid]
	if not record or record.Generation~=gen then return end
	passAdmissions[uid]=nil;passPublished[uid]=nil;passEffective[uid]=nil;passPromptSerial[uid]=nil;passPromptBusy[uid]=nil
	passService:Remove(uid,record.Generation,sid,record.PlotId)
end
local purchaseFinishedConnection
if marketplace then
	-- This notification can also mean a free trial. It only triggers a
	-- server-side ownership recheck; it is never a currency or item grant.
	purchaseFinishedConnection=marketplace.PromptGamePassPurchaseFinished:Connect(function(p,id,purchased)
		task.spawn(function()passService:OnPurchaseFinished(p,id,purchased)end)
	end)
end
local function merchantContext(uid,admission)
	local ctx={Generation=admission and admission.Generation,PlotId=admission and admission.PlotId,OwnerUserId=uid,Docked=false,Living=false}
	local pos=actorPosition(uid)
	if not admission or not pos or not store:HasActiveLease(uid) or not isDocked(uid,admission.Generation)then return ctx end
	local state=vehicle:GetState(uid)
	if not state or state.DockBusy then return ctx end
	ctx=Context.Resolve(world,WorldConfig,pos,uid,admission.PlotId,admission.Generation,not QA)
	ctx.Generation=admission.Generation;ctx.PlotId=admission.PlotId;ctx.OwnerUserId=uid;ctx.Docked=true;ctx.Living=true
	-- The nearest marker must be genuinely reachable, not through a wall.
	-- Filter only actual authoritative world collision (not cosmetic avatars).
	local id=ctx.NearMerchantId
	if id then
		local marker=Context.MerchantMarker(world,id,uid,admission.PlotId,admission.Generation)
		if not marker then ctx.NearMerchantId=nil;return ctx end
		local delta=marker.Position-pos
		if delta.Magnitude>.1 then
			local ok,hit=pcall(function()
				local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include
				params.FilterDescendantsInstances={world};params.RespectCanCollide=true;params.IgnoreWater=true
				return Workspace:Raycast(pos,delta,params)
			end)
			if not ok or hit then ctx.NearMerchantId=nil end
		end
	end
	return ctx
end
local function sendMerchant(uid,admission,ctx,acceptedOpen,reason)
	if not admission then return end
	local dto=merchantAccess:Snapshot(uid,admission.Generation,ctx)
	if type(dto)~="table"then return end
	dto.WorldSessionId=sid;dto.OwnerUserId=uid
	if acceptedOpen~=nil then dto.Accepted=acceptedOpen;dto.Reason=reason end
	local key=tostring(dto.PlotId)..":"..tostring(dto.Generation)..":"..tostring(dto.Revision)..":"..tostring(dto.NearMerchantId)..":"..tostring(dto.ActiveMerchantId)..":"..tostring(dto.MerchantExpiresAt)
	if acceptedOpen~=nil or merchantPublished[uid]~=key then
		merchantPublished[uid]=key;send(R.MerchantState,uid,dto)
	end
end
local function authorize(uid,action,payload,admission)
	if action=="ResolveCrash"then
		local state=vehicle and vehicle:GetState(uid)
		return state~=nil and state.Phase=="Docked"and state.CrashRecoveryId==payload.EscrowId
			and vehicle:GetPlotGeneration(uid,state.Generation)==admission.Generation and currentPlayer(uid)~=nil
	end
	if action=="SkipTutorial"or action=="ClaimQuest"or action=="ClaimDailyReward"or action=="UpdatePreferences"or action=="RemapControl"or action=="ResetControls"then return currentPlayer(uid)~=nil and store:HasActiveLease(uid)end
	local ctx=merchantContext(uid,admission)
	if not ctx.Docked or not ctx.Living then return false end
	if MerchantCatalog.RequiredMerchant(action)then
		if not merchantAccess:Authorize(uid,admission.Generation,action,ctx)then return false end
		local merchant=merchantAccess:Snapshot(uid,admission.Generation,ctx)
		ctx.ActiveMerchantId=merchant and merchant.ActiveMerchantId
	end
	local interaction=aquarium:GetInteractionProof(uid,admission.Generation,payload.SpecimenId)
 if action=="CollectIncome"and interaction and interaction.GranularConstruction and ctx.NearMerchantId=="AquariumContractor"then
  local current=merchantAccess:Snapshot(uid,admission.Generation,ctx)
  ctx.ActiveMerchantId=current and current.ActiveMerchantId
 end
 return Context.Authorize(ctx,action,payload,interaction)
end
aquarium=Aquarium.new({Store=store,ConstructionRuntime=constructionRuntime,Clock=os.time,Capacity=6,AuthorizeOwner=authorize,IsDocked=isDocked,CanCapture=canCapture,
	GetMoneyEntitlement=function(uid,admission)return passService:GetMoneyEntitlement(uid,admission)end,
	GetMoneyStatus=function(uid,admission)
		local dto=admission and passService:Snapshot(uid,admission.Generation)
		if dto and dto.PlotId==admission.PlotId and dto.WorldSessionId==sid then return dto.Offers.DoubleMoney end
		return {Status=if passConfigured then "Unavailable"else "Disabled"}
	end,
	VerifyGearUse=function(uid,gen,itemId,amount,proof)return capture and capture:VerifyAcceptedGearUse(uid,gen,itemId,amount,proof)or false end,
	VerifyMilestone=function(uid,gen,id,kind,value)return research and research:VerifyAwardMilestone(uid,gen,id,kind,value)or false end,
	RequireCaptureProof=true,
	VerifyExpedition=verifyExpedition,
	VerifyCrash=function(uid,gen,expeditionId,receiptId)
		local record=crashRecords[uid]
		return record~=nil and record.PlotGeneration==gen and record.ExpeditionId==expeditionId and record.ReceiptId==receiptId
	end,
	CanSettleRetrievedReceipt=function(uid,gen,frameId,receiptId,expeditionId)
		return capture and capture:CanSettleRetrievedReceipt(uid,gen,frameId,receiptId,expeditionId)or false
	end,
	CanSettleCrashReceipt=function(uid,gen,frameId,receiptId,expeditionId)
		return capture and capture:CanSettleCrashReceipt(uid,gen,frameId,receiptId,expeditionId)or false
	end,
	FilterName=function(uid,name)local p=currentPlayer(uid);if not p or p.UserId<=0 then return if QA then "QA Aquarium"else nil end
		local result=Text:FilterStringAsync(name,p.UserId,Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end})
local function publishPlots()
	local rows=aquarium:GetPublicPlotList()
	for _,p in pairs(people)do if currentPlayer(uidOf(p))==p then send(R.AquariumPlotsState,uidOf(p),rows)end end
end
local plotRevisions={}
local function updatePlot(plotId)
	local dto=aquarium:GetPublicPlot(plotId)
	if not dto then return end
	dto.Revision=dto.Revision or 0
	local old=plotRevisions[plotId]
 if constructionRuntime then
  local state=aquarium:GetConstructionWorldState(plotId)
  if not state and dto.Occupied then WorldBuilder.SuspendConstructionPlot(world,plotId,dto.Generation);plotRevisions[plotId]=nil;return true end
  local same=old and old.Generation==dto.Generation and old.Revision==dto.Revision and old.Occupied==dto.Occupied
  if not same then
   local called,ok,reason=pcall(WorldBuilder.SetConstructionPlotState,world,dto,state)
   if not called or not ok then world:SetAttribute("TT_V12PlotVisualError",plotId);warn("[SubmarineV12] Construction assembly deferred: "..tostring(if called then reason else ok));return true end
   plotRevisions[plotId]=dto
  end
  local commissioned=false
  if state then
   local a=aquarium:GetAdmission(state.OwnerUserId)
   if a and constructionRuntime:HasNewReadiness(state.OwnerUserId,a,state.Revision)then
    local ok=aquarium:CommissionConstruction(state.OwnerUserId,state.Generation,state.Revision)
    if ok then
     commissioned=true;local fresh=aquarium:GetConstructionWorldState(plotId);local public=aquarium:GetPublicPlot(plotId)
     if fresh and public then
      local installed=WorldBuilder.SetConstructionPlotState(world,public,fresh)
      if installed then dto=public;plotRevisions[plotId]=public else plotRevisions[plotId]=nil;return true,true end
     end
    end
   end
   dto=aquarium:GetPublicPlot(plotId)or dto
   WorldBuilder.SetConstructionVisitorState(world,dto)
  end
  local changed=not same or commissioned or not Aquarium.SamePublicPlot(old,dto)
  plotRevisions[plotId]=dto
  return changed,commissioned
 end
	-- Dirty visual/forecast changes are handled by the builder, not client input.
	if not Aquarium.SamePublicPlot(old,dto)then
		local called,ok,reason=pcall(WorldBuilder.SetPlotState,world,dto)
		if called and ok then plotRevisions[plotId]=dto
		else
			world:SetAttribute("TT_V12PlotVisualError",plotId)
			warn("[SubmarineV12] Actual saved plot visual update failed: "..tostring(if called then reason else ok))
		end
		return true
	end
	return false
end
-- Identity-based visual dirty guard: unrelated private preferences,
-- income and receipts do not republish the equipped rig/pod attributes.
-- New carrier/root, changed exact gear/rank/modules/cargo, or a failed
-- readiness check always refreshes from the confirmed owner.
local cosmeticState={}
local utilityIds={"DriveFin","ShieldCapacitor","SonarLens","PodRack","PressureSeal","HullReinforcement"}
local function cosmeticKey(profile,frameId)
	local owned=profile.OwnedFrames and profile.OwnedFrames[frameId]
	local gear=profile.Gear;local loadout=gear and gear.Loadouts and gear.Loadouts[frameId]
	local fields={tostring(frameId),tostring(profile.ActiveFrame),tostring(owned and owned.Rank),tostring(profile.PodCapacity),tostring(profile.LargePodCapacity)}
	for _,id in ipairs(utilityIds)do fields[#fields+1]=tostring(owned and owned.Modules and owned.Modules[id]or 0)end
	for slot=1,2 do
		local id=loadout and loadout["Slot"..slot];local item=id and gear.Inventory and gear.Inventory[id]
		fields[#fields+1]=tostring(id);fields[#fields+1]=tostring(item and item.WeaponId);fields[#fields+1]=tostring(item and item.Level)
	end
	local cargo={}
	for _,fish in pairs(profile.Specimens or {})do
		if fish.Location=="Pod"then cargo[#cargo+1]=table.concat({tostring(fish.Id),tostring(fish.SpeciesId),tostring(fish.SizeClass),tostring(fish.Count),tostring(fish.CapturedAt)},":")end
	end
	table.sort(cargo);for _,row in ipairs(cargo)do fields[#fields+1]=row end
	return table.concat(fields,"|")
end
local function refreshCosmetics(uid,profile,force)
	local s=vehicle and vehicle:GetState(uid);local root=s and vehicle:GetVehicleRoot(uid,s.Generation)
	if not root or not root.Parent or not profile then return false end
	local key=cosmeticKey(profile,s.FrameId);local prior=cosmeticState[uid]
	if not force and prior and prior.Root==root and prior.Key==key then
		return prior.Ready==true and root.Parent:GetAttribute("TT_V12EquippedVisualReady")==true
	end
	-- Failed imports retain the attempted semantic key too. Unrelated
	-- receipts cannot spin an expensive failing rig bind; the separately
	-- bounded docked retry forces a fresh attempt.
	local attempted={Root=root,Key=key,Ready=false};cosmeticState[uid]=attempted
	local ready=true
	for slot=1,2 do
		local item=aquarium:GetEquippedGear(uid,profile.Generation,s.FrameId,slot)
		if not cosmeticGear:Refresh(root,slot,item)then ready=false end
	end
	CosmeticGear.SetPods(root,profile)
	local owned=profile.OwnedFrames[s.FrameId]
	if owned then
		root.Parent:SetAttribute("TT_V12FrameRank",owned.Rank)
		for _,id in ipairs(utilityIds)do root.Parent:SetAttribute("TT_V12Utility"..id,(owned.Modules and owned.Modules[id])or 0)end
	end
	root.Parent:SetAttribute("TT_V12EquippedVisualReady",ready)
	attempted.Ready=ready
	return ready
end
local reconcileCrashChoice
local function profileChanged(uid,confirmed,ownerIncluded)
	local p=confirmed or aquarium:GetOwnerState(uid)
	if not p then return end
	if reconcileCrashChoice then reconcileCrashChoice(uid,p)end
	pcall(function()metrics:Profile(uid,p)end)
	-- Durable gameplay data is confirmed independently of optional local
	-- presentation. Even a malformed imported mesh cannot hide a completed
	-- owner receipt or indefinitely block a real dock transaction.
	local ok,err=pcall(refreshCosmetics,uid,p)
	if not ok then
		local state=vehicle and vehicle:GetState(uid);local root=state and vehicle:GetVehicleRoot(uid,state.Generation)
		if root and root.Parent then root.Parent:SetAttribute("TT_V12EquippedVisualReady",false)end
		local player=getPlayer(uid);if player then player:SetAttribute("TT_V12CosmeticError","ImportedCosmeticUnavailable")end
		warn("[SubmarineV12] Cosmetic refresh failed: "..tostring(err))
	end
	if constructionRuntime then
  local changed,commissioned=updatePlot(p.PlotId)
  if not ownerIncluded or commissioned or changed then local fresh=aquarium:GetOwnerState(uid);if fresh then send(R.AquariumOwnerState,uid,fresh)end end
  publishPass(uid,false);if changed then publishPlots()end
 else
  if not ownerIncluded then send(R.AquariumOwnerState,uid,p)end;publishPass(uid,false);if updatePlot(p.PlotId)then publishPlots()end
 end
end
-- A detached plot can be reused immediately; its ordinary profile release
-- must still be retried until the exact old generation finishes. One record
-- per departing owner, one backend request in flight and bounded backoff.
local profileReleases={}
local function stepRelease(uid,record)
 if profileReleases[uid]~=record or record.Busy or now()<record.RetryAt then return end
 record.Busy=true
 task.spawn(function()
  local called,done=pcall(function()
   local leaving=aquarium.Leaving[uid];local reserved=aquarium.Admissions[uid]
   if leaving and leaving==record.Generation then return aquarium:RetryRelease(uid)end
   if not reserved or reserved.Generation~=record.Generation then return true end
   local ok=aquarium:Release(uid,record.Generation)
   if not closing and not record.PlotPublished and not aquarium:GetAdmission(uid)then
    record.PlotPublished=true;updatePlot(reserved.PlotId);publishPlots()
   end
   return ok
  end)
  if profileReleases[uid]~=record then return end
  record.Busy=false
  if called and done then
   profileReleases[uid]=nil;releasing[uid]=nil;nextAdmission[uid]=nil
  else
   record.RetryAt=now()+record.Delay;record.Delay=math.min(record.Delay*2,if closing then 2 else 30)
  end
 end)
end
local function releaseAdmission(uid,a)
	cosmeticState[uid]=nil;nextCosmeticRetry[uid]=nil
	if a then removePass(uid,a.Generation)end
 if profileReleases[uid]then return end
 local reservation=a or aquarium.Admissions[uid]
 local generation=reservation and reservation.Generation or aquarium.Leaving[uid]
 if not generation then releasing[uid]=nil;nextAdmission[uid]=nil;return end
 local record={Generation=generation,RetryAt=0,Delay=1}
 releasing[uid]=true;profileReleases[uid]=record;stepRelease(uid,record)
end
-- Terminal token loss is specific, not a transient outage. Do not
-- mutate or release a replacement profile lease. Discard only this
-- server's validated stale gameplay authority and make its plot reusable.
local function detachTerminalAdmission(uid,record)
	local a=aquarium:GetAdmission(uid)
	if not a or (record and record.PlotGeneration~=a.Generation)or not store:TerminalLeaseLoss(uid)then return false end
	if aquarium.InFlight[uid]then return false end
	if capture and not capture:DetachLostLease(uid,a.Generation)then return false end
	if research and not research:DetachPending(uid,a.Generation)then return false end
	local crash=crashRecords[uid]
	local detached=aquarium:DetachLostAdmission(uid,a.Generation,crash)
	if not detached then return false end
	local player=getPlayer(uid)
	if player then
		terminalAdmissions[uid]=player;player:SetAttribute("TT_V12AdmissionError","LeaseLost")
		player:SetAttribute("TT_SubmarinePhase",nil);player:SetAttribute("TT_V12VehicleId",nil);player:SetAttribute("TT_V12PlotId",nil)
	end
	local live=vehicle and vehicle.Owners[uid]
	if live then vehicle:Remove(uid,live.Generation,"LeaseLost")end
	removePass(uid,a.Generation);merchantAccess:Remove(uid);merchantPublished[uid]=nil
	metrics:Remove(uid,nil)
	crashRecords[uid]=nil;pendingDepartures[uid]=nil;people[uid]=nil;arrivalIds[uid]=nil
	releasing[uid]=nil;nextAdmission[uid]=nil;nextCosmeticRetry[uid]=nil;cosmeticState[uid]=nil
	updatePlot(a.PlotId);publishPlots()
	return true
end
local function pendingProgress(uid)
	return capture and capture:HasPendingGearUse(uid)or research and research:HasPending(uid)or false
end
local function hasDepartureWork(uid,expedition)
	return capture and capture:HasPendingCapture(uid,expedition)or pendingProgress(uid)
end
local settleDeparture
local function retainDeparture(uid,admission,expedition)
	if not admission then return end
	local record=pendingDepartures[uid]
	if not record then
		record={Uid=uid,PlotGeneration=admission.Generation,ExpeditionId=expedition,ReleaseAdmission=admission,CheckpointAt=now()+30}
		pendingDepartures[uid]=record
	end
	if settleDeparture then settleDeparture(record)end
end
reconcileCrashChoice=function(uid,profile)
	local a=aquarium:GetAdmission(uid)
	if not a or type(profile)~="table"or profile.Generation~=a.Generation or profile.PlotId~=a.PlotId then return false end
	local record=crashRecords[uid]
	local state=vehicle and vehicle:GetState(uid)
	local escrowId=record and record.RecoveryId or state and state.CrashRecoveryId
	if not escrowId or profile.CrashRecovery~=nil then return false end
	local result=aquarium:ReadCrashDecision(uid,a.Generation,escrowId,record and record.ExpeditionId)
	if not result then return false end
	-- The receipt is authoritative even when an expired carrier vanished.
	-- Clear no replacement gate by inference or a mismatched request.
	if state then
		if state.CrashRecoveryId~=escrowId or not vehicle:ResolveCrashRecovery(uid,state.Generation,escrowId)then return false end
		if record and crashRecords[uid]==record then crashRecords[uid]=nil end
		aquarium:RetireCrashDecision(uid,a.Generation,escrowId,result.ExpeditionId)
	elseif record then record.DecisionResolved=true end
	return true
end
local function finishCrashGate(record)
	if not record.Settled then return end
	local uid=record.Uid
	if record.Leaving then
		if not record.Released then
			record.Released=true
			if hasDepartureWork(uid,record.ExpeditionId)then retainDeparture(uid,record.ReleaseAdmission,record.ExpeditionId)
			else releaseAdmission(uid,record.ReleaseAdmission)end
		end
		crashRecords[uid]=nil;return
	end
	if record.DecisionResolved then return end
	local state=vehicle:GetState(uid)
	if not state or state.Generation~=record.Generation or state.Phase~="Docked"or not record.DockReceipt then return end
	if record.RecoveryId then
		if not record.GateAttached then record.GateAttached=vehicle:MarkCrashRecovery(uid,state.Generation,record.DockReceipt,record.RecoveryId)==true end
	else
		vehicle:CompleteDockTransaction(uid,state.Generation,record.DockReceipt,true)
		crashRecords[uid]=nil
	end
end
-- Retain one immutable death proof per owner until durable escrow/empty
-- receipt is confirmed. This still completes on ordinary disconnect during
-- the staged sink; never allow that to turn death into a voluntary unload.
local function renewPendingLease(record)
    if store:HasActiveLease(record.Uid)then return true end
    local a=aquarium:GetAdmission(record.Uid)
    if not a or a.Generation~=record.PlotGeneration then return false end
    if record.RenewBusy or now()<(record.RenewAt or 0)then return false end
    record.RenewBusy=true;record.RenewAt=now()+3
    task.spawn(function()
        -- Existing admitted plot only; identical stored-token renewal, not
        -- a new claim of another server's lock after a backend outage.
        local called,ok,reason=pcall(aquarium.Admit,aquarium,record.Uid)
        record.RenewBusy=nil
        if called and not ok and reason=="LeaseLost"and store:TerminalLeaseLoss(record.Uid)then
            detachTerminalAdmission(record.Uid,record);return
        end
        if not called or not ok then
            local p=getPlayer(record.Uid)
            if p then p:SetAttribute("TT_V12AdmissionError",if reason=="LeaseLost"then "LeaseLost"else "SavePending")end
        end
    end)
    return store:HasActiveLease(record.Uid)
end
local function settleCrash(record)
	if crashRecords[record.Uid]~=record then return end
	if store:TerminalLeaseLoss(record.Uid)then detachTerminalAdmission(record.Uid,record);return end
	if record.Settled then finishCrashGate(record);return end
    if not renewPendingLease(record)then return end
	if record.InFlight or now()<(record.RetryAt or 0)then return end
	if not record.Marked then
		local marked=aquarium:MarkCrashStarted(record.Uid,record.PlotGeneration,record.ReceiptId,record.ExpeditionId)
		if marked~=true then record.RetryAt=now()+2;return end
		record.Marked=true
	end
	if capture and not capture:CrashCargoReady(record.Uid,record.ExpeditionId)then return end
	record.InFlight=true
	task.spawn(function()
		local called,a,b=pcall(aquarium.PrepareCrashCargo,aquarium,record.Uid,record.PlotGeneration,record.ReceiptId,record.ExpeditionId)
		record.InFlight=false
		local ok=called and (a==true or(type(a)=="table"and a.Ok==true))
		local result=if type(a)=="table"then a.Result or a elseif type(b)=="table"then b.Result or b else nil
		if ok and type(result)=="table"then
			local owner=aquarium:GetOwnerState(record.Uid)
			local recovery=owner and owner.CrashRecovery
			if recovery and recovery.ExpeditionId==record.ExpeditionId and type(recovery.EscrowId)=="string"then
				record.RecoveryId=recovery.EscrowId;record.Settled=true
			elseif result.Resolved==true or result.Count==0 then record.Settled=true end
			if record.Settled then
				if capture then capture:MarkCrashResolved(record.Uid,record.ExpeditionId)end
				finishCrashGate(record);profileChanged(record.Uid);return
			end
		end
		record.RetryAt=now()+2
		local p=getPlayer(record.Uid);if p then p:SetAttribute("TT_V12AdmissionError","CrashSettlementPending")end
	end)
end
local function onCrashStarted(uid,gen,plotGen,expeditionId,crashSeq)
	if type(expeditionId)~="string"or #expeditionId>100 or type(crashSeq)~="number"or crashSeq%1~=0 then return false end
	local record=crashRecords[uid]
	if record then return record.ExpeditionId==expeditionId and record.Generation==gen end
	record={Uid=uid,Generation=gen,PlotGeneration=plotGen,ExpeditionId=expeditionId,CrashSequence=crashSeq,
		ReceiptId="crash:"..Http:GenerateGUID(false),CheckpointAt=now()+30}
	crashRecords[uid]=record
	record.Marked=aquarium:MarkCrashStarted(uid,plotGen,record.ReceiptId,expeditionId)==true
	if capture then capture:OnCrash(uid,gen,expeditionId)end
	settleCrash(record);return true
end
settleDeparture=function(record)
 if pendingDepartures[record.Uid]~=record then return end
 local uid=record.Uid
 if store:TerminalLeaseLoss(uid)then detachTerminalAdmission(uid,record);return end
 if hasDepartureWork(uid,record.ExpeditionId)then
  if not renewPendingLease(record)then return end
  -- Actor may be gone, but these immutable accepted progression
  -- receipts still belong to the exact retained profile admission.
  capture:FlushGearUse(uid);research:FlushPending(uid)
  if now()>=(record.CheckpointAt or 0)and not record.CheckpointBusy then
   record.CheckpointBusy=true
   task.spawn(function()
    local called,ok=pcall(aquarium.Checkpoint,aquarium,uid)
    record.CheckpointBusy=nil;record.CheckpointAt=now()+(if called and ok then 32 else 3)
   end)
  end
  if hasDepartureWork(uid,record.ExpeditionId)then return end
 end
 pendingDepartures[uid]=nil;releaseAdmission(uid,record.ReleaseAdmission)
end
local function onDock(uid,gen,plotGen,receipt,reason,expeditionId,crashSeq)
	if reason=="Crash"or(crashRecords[uid] and crashRecords[uid].ExpeditionId==expeditionId)then
		local record=crashRecords[uid]
		if not record then onCrashStarted(uid,gen,plotGen,expeditionId,crashSeq);record=crashRecords[uid]end
		if not record or record.Generation~=gen or record.PlotGeneration~=plotGen or record.ExpeditionId~=expeditionId then return false end
		record.DockReceipt=receipt;settleCrash(record);return true
	end
	local originPlayer=currentPlayer(uid)
	local originState=vehicle:GetState(uid)
	local originPlot=aquarium:GetBoardingProof(uid)
	if not originPlayer or not originState or not originPlot or originState.Generation~=gen or originPlot.Generation~=plotGen
		or originState.DockId~=originPlot.PlotId or originState.ExpeditionId~=expeditionId then return false end
	local vehicleId,plotId=originState.VehicleId,originPlot.PlotId
	local function currentDock()
		if currentPlayer(uid)~=originPlayer or not store:HasActiveLease(uid)then return nil end
		local state=vehicle:GetState(uid);local a=aquarium:GetAdmission(uid)
		if not state or not a or state.OwnerUserId~=uid or state.WorldSessionId~=sid or state.VehicleId~=vehicleId
			or state.Generation~=gen or state.Phase~="Docked"or state.ExpeditionId~=expeditionId or state.DockId~=plotId
			or a.PlotId~=plotId or a.Generation~=plotGen or vehicle:GetPlotGeneration(uid,gen)~=plotGen then return nil end
		return state
	end
	task.spawn(function()
		if capture then capture:FlushGearUse(uid)end
		while currentDock()do
			-- Voluntary and nondeath emergency returns unload only actual
			-- current expedition cargo; nil is initial legacy-pod recovery.
			-- Retain the immutable retrieved claim until actually settled.
			if capture and capture:HasPendingCapture(uid,expeditionId) then
				task.wait(.2);continue
			end
			local ok,result=aquarium:Unload(uid,plotGen,receipt,expeditionId)
			if ok then
				-- Unload can yield/reconcile a durable commit. The old task
				-- must never publish that receipt or a new profile to a
				-- replacement connection/carrier. Economy is already durable.
				if not currentDock()or not vehicle:CompleteDockTransaction(uid,gen,receipt,true)then return end
				local confirmed=aquarium:GetOwnerState(uid)
				if not currentDock()or not confirmed or confirmed.OwnerUserId~=uid or confirmed.PlotId~=plotId or confirmed.Generation~=plotGen then return end
				pcall(function()metrics:Unloaded(uid,result,confirmed)end)
				if type(result)=="table"and result.ReceiptId==receipt and result.ExpeditionId==expeditionId
					and (reason=="Return"or reason=="EmergencyRecall"or reason=="RecoveredPods")
					and (expeditionId~=nil or reason=="RecoveredPods")then
					local delivery=table.clone(result)
					delivery.WorldSessionId=sid;delivery.OwnerUserId=uid;delivery.VehicleId=vehicleId;delivery.VehicleGeneration=gen
					delivery.PlotId=plotId;delivery.PlotGeneration=plotGen;delivery.ReturnReason=reason
					if type(result.UnloadedIds)=="table"then delivery.UnloadedIds=table.clone(result.UnloadedIds)end
					pcall(function()R.AquariumUnloadResult:FireClient(originPlayer,delivery)end)
				end
				profileChanged(uid,confirmed);return
			end
			if not currentDock()or not vehicle:CompleteDockTransaction(uid,gen,receipt,false)then return end
			if result~="SavePending"and result~="ProfileBusy"and result~="ProfileUnavailable"then
				originPlayer:SetAttribute("TT_V12AdmissionError",tostring(result))
			end
			task.wait(2)
		end
	end)
	return true
end

local function bound(method)return function(...)return adapter[method](adapter,...)end end
vehicle=Service.new({
	CanUseAbility=function(uid,generation,expeditionId)
		return capture~=nil and not capture:IsChallengeActive(uid,generation,expeditionId)
	end,Now=now,WorldSessionId=sid,DockPose=bound("DockPose"),RegionAt=bound("RegionAt"),FilterMotion=bound("FilterMotion"),
	CreateVehicle=bound("CreateVehicle"),MoveVehicle=bound("MoveVehicle"),DestroyVehicle=bound("DestroyVehicle"),
	CanBoard=function(uid,plotId,_,id,handle)
		local proof=aquarium:GetBoardingProof(uid)
		if proof and proof.FleetPending then return false,"SavePending"end
		if not proof or proof.PlotId~=plotId or proof.ActiveFrame~=id then return false,"FrameUnavailable"end
		return adapter:CanBoard(uid,handle)
	end,OnBoard=bound("OnBoard"),OnExit=bound("OnExit"),IsLiving=bound("IsLiving"),
	CurrentAdmission=function(uid,gen,plotId)
		local a=aquarium:GetAdmission(uid)
		return currentPlayer(uid)~=nil and a~=nil and a.Generation==gen and a.PlotId==plotId and store:HasActiveLease(uid)
	end,
	OwnsFrame=function(uid,gen,id)return aquarium:GetFrameProof(uid,gen,id)end,
	FrameTuning=function(uid,gen,id)return aquarium:GetFrameTuning(uid,gen,id)end,
	AutoStabilisePreference=function(uid,gen)return aquarium:GetAutoStabilisePreference(uid,gen)end,
	OnPhaseChanged=function(uid,gen,phase)
		metrics:Phase(uid,gen,phase)
		if phase~="Docked"then
			local plotGen=vehicle and vehicle:GetPlotGeneration(uid,gen)
			if plotGen then merchantAccess:Close(uid,plotGen)end
		end
	end,
	OnDamageApplied=function(uid,shield,hull)metrics:Damage(uid,shield,hull)end,
	OnDocked=onDock,OnCrashStarted=onCrashStarted,PendingCrashRecovery=function(uid,gen)local proof=aquarium:GetBoardingProof(uid);return proof and proof.Generation==gen and proof.CrashRecoveryId or nil end,OnEmergency=function(uid,gen)if environment then environment:InvalidateParticipant(uid,gen)end end,ExternalCurrent=function(...)return if environment then environment:ExternalCurrent(...)else Vector3.zero end,
	PublishState=function(uid,state)
		local p=currentPlayer(uid);if not p then return end
		p:SetAttribute("TT_SubmarinePhase",state.Phase);p:SetAttribute("TT_V12VehicleId",state.VehicleId)
		p:SetAttribute("TT_V12Generation",state.Generation)
		local root=vehicle and vehicle:GetVehicleRoot(uid,state.Generation)
		if root and root.Parent then
			local model=root.Parent
			model:SetAttribute("TT_V12Hull",state.Hull);model:SetAttribute("TT_V12HullMax",state.HullMax)
			model:SetAttribute("TT_V12HullFraction",state.Hull/math.max(1,state.HullMax))
			model:SetAttribute("TT_V12Shield",state.Shield);model:SetAttribute("TT_V12ShieldMax",state.ShieldMax)
			model:SetAttribute("TT_V12ShieldFraction",state.Shield/math.max(1,state.ShieldMax))
			model:SetAttribute("TT_V12ActiveAbility",state.ActiveAbility);model:SetAttribute("TT_V12AbilityEndsAt",state.AbilityEndsAt)
			model:SetAttribute("TT_V12Phase",state.Phase)
			-- Visible, already-accepted lamp mode only; no raw steering or private state.
			model:SetAttribute("TT_V12SearchLightBright",state.SearchLightBright==true)
		end
		R.SubState:FireClient(p,state)
	end,
	PublishResult=function(uid,result)send(R.SubResult,uid,result)end,
	OnRemoved=function(uid,gen,_,reason)
        removePass(uid,gen);merchantAccess:Remove(uid);merchantPublished[uid]=nil
        if reason~="AdmissionLost"then return end
        local a=aquarium:GetAdmission(uid);local p=getPlayer(uid)
        if p then p:SetAttribute("TT_SubmarinePhase",nil);p:SetAttribute("TT_V12AdmissionError","ProfileUnavailable")end
        if a and store:TerminalLeaseLoss(uid)then detachTerminalAdmission(uid);return end
        if currentPlayer(uid) and a and a.Generation==gen then
            -- The authenticated player remains here. Stop the stale
            -- carrier, retain the admitted slot/exact old token, and let
            -- admit() recover or fail closed. Never release a known death
            -- or retrieved save as ordinary previous-voyage cargo.
            nextAdmission[uid]=now()+1;return
        end
        metrics:Remove(uid,aquarium:GetOwnerState(uid))
        if not a or a.Generation~=gen then return end
        pcall(function()capture:RemovePlayer(uid)end);pcall(function()research:Remove(uid)end)
        people[uid]=nil;arrivalIds[uid]=nil;releasing[uid]=true
        local crash=crashRecords[uid]
        if crash then crash.Leaving=true;crash.ReleaseAdmission=a;settleCrash(crash)
        elseif hasDepartureWork(uid)then retainDeparture(uid,a,capture:PendingExpeditionId(uid))
        else releaseAdmission(uid,a)end
    end})
local function clearPath(a,b)
	if typeof(a)~="Vector3"or typeof(b)~="Vector3"then return false end
	local d=b-a;if d.Magnitude<.01 then return true end
	return Workspace:Raycast(a,d,adapter.Raycast)==nil
end
-- Creature domain validates exact water, habitat and full analytic floor
-- clearance first. These callbacks keep the real native world obstruction
-- check; no guessed collision, target reach or new capture authority.
local function creatureBox(horizontalHalf,verticalHalf)
	if type(horizontalHalf)~="number"or type(verticalHalf)~="number"or horizontalHalf~=horizontalHalf or verticalHalf~=verticalHalf
		or horizontalHalf<=0 or horizontalHalf>40 or verticalHalf<=0 or verticalHalf>40 then return nil end
	return Vector3.new(horizontalHalf*2,verticalHalf*2,horizontalHalf*2)
end
local function nativeCreatureBody(p,horizontalHalf,verticalHalf,zone)
	local size=creatureBox(horizontalHalf,verticalHalf);local region=WorldConfig.RegionAt(p)
	return size~=nil and region~=nil and zone~=nil and region.WaterType==zone.WaterType
		and not adapter:_solidOverlap(CFrame.new(p),size,true)
end
local function nativeCreatureSweep(from,to,horizontalHalf,verticalHalf,zone)
	local size=creatureBox(horizontalHalf,verticalHalf)
	if not size or not nativeCreatureBody(from,horizontalHalf,verticalHalf,zone)or not nativeCreatureBody(to,horizontalHalf,verticalHalf,zone)then return false end
	local delta=to-from
	return delta.Magnitude<.0001 or Workspace:Blockcast(CFrame.new(from),size*.985,delta,adapter.Raycast)==nil
end
encounter=Encounter.new({Now=now,WorldId=sid,ClearPath=clearPath,
	ValidPosition=function(p,r,zone)
		if type(r)~="number"or r~=r or r<.1 or r>12 then return false end
		return nativeCreatureBody(p,r,r,zone)
	end,
	ValidCreatureSweep=nativeCreatureSweep,ValidBossBody=nativeCreatureBody,ValidBossSweep=nativeCreatureSweep,
	Damage=function(uid,gen,amount,reason,targetId,expeditionId)
		local state=vehicle:GetState(uid);local e=encounter and targetId and encounter:Get(targetId)
		if not state or state.Generation~=gen or type(expeditionId)~="string"or state.ExpeditionId~=expeditionId
			or(state.Phase~="Flight"and state.Phase~="Capture")or not e or e.WaterType~=state.WaterType or(e.PrivateOwner and e.PrivateOwner~=uid)then return false end
		local ok=vehicle:ApplyDamage(uid,gen,amount,reason)
		if ok then vehicle:ApplyImpactDrift(uid,gen,e.Position,reason)end
		if ok and capture then capture:OnCreatureHit(uid,gen,string.gsub(reason,"^Creature:",""))end
		-- A lethal accepted hit still causes damage/recovery, but may not
		-- latch a dead carrier or a newly boarded expedition.
		local after=vehicle:GetState(uid)
		return ok==true and after~=nil and after.Generation==gen and after.ExpeditionId==expeditionId
			and(after.Phase=="Flight"or after.Phase=="Capture")and after.Hull>0
	end,
	ResolveHold=function(uid,gen,expeditionId,targetId,holdId)
		if not vehicle:IsCreatureHoldCurrent(uid,gen,expeditionId,targetId,holdId)then return nil end
		local input=vehicle:GetControlIntent(uid,gen);local state=vehicle:GetState(uid)
		if not state or state.Generation~=gen or state.ExpeditionId~=expeditionId then return nil end
		if not input and state.ActiveAbility~="AnchorLock"then return nil end
		local out=if input then table.clone(input)else {Roll=0,Surge=0}
		out.ActiveAbility=state.ActiveAbility;return out
	end,
	IsHoldCurrent=function(uid,gen,expeditionId,targetId,holdId)return vehicle:IsCreatureHoldCurrent(uid,gen,expeditionId,targetId,holdId)end,
	ReleaseHold=function(uid,gen,expeditionId,targetId,holdId)return vehicle:ReleaseCreatureHold(uid,gen,expeditionId,targetId,holdId)end,
	Hold=function(uid,gen,untilTime,targetId,expeditionId,holdId,beat)
		local e=encounter and encounter:Get(targetId);local state=vehicle:GetState(uid)
		if not e or e.Claim or not state or state.Generation~=gen or state.ExpeditionId~=expeditionId or e.WaterType~=state.WaterType
			or(e.PrivateOwner and e.PrivateOwner~=uid)then return false end
		if beat=="Clamp"then if e.SpeciesId~="MIREMAW"or e.PrivateOwner~=uid then return false end
		elseif beat~="Hold"or e.SpeciesId=="MIREMAW"then return false end
		return vehicle:BeginCreatureHold(uid,gen,expeditionId,targetId,holdId,untilTime,beat)
	end,
	SetCreatureHoldMotion=function(uid,gen,expeditionId,targetId,holdId,beat,endsAt)
		local e=encounter and encounter:Get(targetId)
		if not e or e.SpeciesId~="MIREMAW"or e.PrivateOwner~=uid then return false end
		return vehicle:SetCreatureHoldMotion(uid,gen,expeditionId,targetId,holdId,beat,endsAt)
	end})
encounter:ConfigureWorld(WorldConfig)
research=Research.new({Aquarium=aquarium,Vehicle=vehicle,World=WorldConfig,WorldId=sid,Now=now,Spawn=task.spawn,OnChanged=function(uid,result)local confirmed=aquarium:GetOwnerState(uid);metrics:Milestone(uid,result,confirmed);profileChanged(uid,confirmed)end,
	VerifyEventProof=function(uid,proof)return environment and environment:VerifyCompletion(uid,proof)or false end})
local eventSeed=0;for i=1,#sid do eventSeed=(eventSeed*131+string.byte(sid,i))%2147483647 end
environment=Environment.new({World=WorldConfig,WorldId=sid,Now=now,Seed=math.max(1,eventSeed),GetActors=function()return vehicle:GetAllStates()end,
	OnCompleted=function(uid,proof)local ok,reason=research:OnEventCompleted(uid,proof);if ok then metrics:EventOutcome(uid,proof)end;return ok,reason end,
	OnDamage=function(uid,gen,amount,reason)vehicle:ApplyDamage(uid,gen,amount,reason)end})
capture=Capture.new({Now=now,Spawn=task.spawn,ClearPath=clearPath,Vehicle=vehicle,Encounter=encounter,Aquarium=aquarium,
	OnSecured=function(uid,_publicResult,durableReceipt)
		local owner=aquarium:GetOwnerState(uid)
		-- Only the exact confirmed durable receipt proves expedition and Pod
		-- provenance; the public capture toast is intentionally not evidence.
		metrics:Secured(uid,durableReceipt,owner);profileChanged(uid,owner)
		local state=vehicle:GetState(uid)
		-- A previously accepted durable capture may finish after a safe
		-- crash return's empty unload. Queue the same newly sealed pod
		-- for an exact new dock serial, never lose or invent an award.
		if owner and state and state.Phase=="Docked"and not state.DockBusy and state.LastRecovery~="Crash"
			and vehicle:GetPlotGeneration(uid,state.Generation)==owner.Generation
			and ((owner.PodCount or 0)+(owner.LargePodCount or 0))>0 then vehicle:RecoverDockPods(uid,state.Generation)end
	end,
	OnCaptureOutcome=function(uid,record)metrics:CaptureOutcome(uid,record)end,
	OnCrashCaptureSettled=function(uid,expeditionId)local r=crashRecords[uid];if r and r.ExpeditionId==expeditionId then settleCrash(r)end end,OnControlProgress=function(uid)profileChanged(uid)end,
	Environment=function()return environment:Snapshot()end,
	SonarSites=function(uid)return research:Snapshot(uid)end,
	OnSonar=function(uid,proof)
		local ok,why=research:OnSonar(uid,proof);if not ok then return false,why end
		local s=vehicle:GetState(uid);if s then pcall(environment.RecordSonar,environment,uid,s.Generation)end
		return true
	end})
local function authenticated(p)
	if closing then return nil end
	local uid=uidOf(p)
	return if currentPlayer(uid)==p and aquarium:GetAdmission(uid)then uid else nil
end
local function budget(uid,key,rate,burst)
	local k=tostring(uid)..":"..key;local t=now();local b=budgets[k]or{At=t,Tokens=burst}
	b.Tokens=math.min(burst,b.Tokens+math.max(0,t-b.At)*rate);b.At=t;budgets[k]=b
	if b.Tokens<1 then return false end;b.Tokens-=1;return true
end
-- Explicit user interaction is the only way to open a commerce category.
-- Client does not provide position, user identity, lease, active category or
-- price. All purchase mutations still use the existing AquariumAction route.
R.MerchantOpen.OnServerEvent:Connect(function(p,payload)
	local uid=authenticated(p);if not uid or type(payload)~="table"then return end
	local fields=0;for key in pairs(payload)do fields+=1;if fields>2 or (key~="MerchantId"and key~="Generation")then return end end
	if fields~=2 then return end
	local admission=aquarium:GetAdmission(uid)
	if not admission or payload.Generation~=admission.Generation or not MerchantCatalog.IsMerchant(payload.MerchantId)then return end
	if not budget(uid,"MerchantOpen",1.5,3)then return end
	local ctx=merchantContext(uid,admission)
	local ok,reason=merchantAccess:Open(uid,admission.Generation,payload.MerchantId,ctx)
	sendMerchant(uid,admission,ctx,ok==true,reason)
end)
-- A short one-use authorization response follows only an explicit user
-- request. The server does not prompt or charge Robux; the current local
-- client must still hold the same deliberate click and current local quote.
local function promptHarbor(uid,p,record)
	if not record or not passAdmissionCurrent(uid,record.Generation,sid,p,record.PlotId)then return false end
	local a=aquarium:GetAdmission(uid);local state=vehicle:GetState(uid)
	if not state or state.CrashRecoveryId then return false end
	local ctx=merchantContext(uid,a)
	return ctx.Docked==true and ctx.Living==true and ctx.NearHarbor==true
end
local function promptResult(uid,record,key,serial,ok,passId,reason)
	if not record or passAdmissions[uid]~=record or not passAdmissionCurrent(uid,record.Generation,sid,record.Player,record.PlotId)then return end
	local revision=nil
	if ok then
		local dto=passService:Snapshot(uid,record.Generation);local offer=dto and dto.Offers and dto.Offers[key]
		if not dto or dto.PlotId~=record.PlotId or dto.WorldSessionId~=sid or type(dto.Revision)~="number"or not offer or offer.PassId~=passId or offer.CanPrompt~=true or offer.Checking==true or offer.TrialActive==true or offer.Status~="NotOwned"then ok=false;reason="StaleOffer"
		else revision=dto.Revision end
	end
	send(R.PassPromptResult,uid,{WorldSessionId=sid,OwnerUserId=uid,PlotId=record.PlotId,Generation=record.Generation,Key=key,Serial=serial,
		Accepted=ok==true,PassId=if ok then passId else nil,PassRevision=if ok then revision else nil,Reason=if type(reason)=="string"and #reason<=80 then reason else "Unavailable",ExpiresAt=if ok then now()+6 else nil})
end
R.PassPromptRequest.OnServerEvent:Connect(function(p,req)
	local uid=authenticated(p);if not uid or type(req)~="table"then return end
	local fields=0;for k in pairs(req)do fields+=1;if fields>4 or (k~="Generation"and k~="PlotId"and k~="Key"and k~="Serial")then return end end
	if fields~=4 or req.Key~="DoubleMoney"or type(req.Serial)~="number"or req.Serial<1 or req.Serial>2147483647 or req.Serial%1~=0 then return end
	local record=passAdmissions[uid]
	if not record or record.Player~=p or record.Generation~=req.Generation or record.PlotId~=req.PlotId or not passAdmissionCurrent(uid,record.Generation,sid,p,record.PlotId)then return end
	if req.Serial<=(passPromptSerial[uid]or 0)then return end
	if not budget(uid,"PassPrompt",.5,2)then if budget(uid,"PassReject",.5,1)then promptResult(uid,record,req.Key,req.Serial,false,nil,"RateLimited")end;return end
	passPromptSerial[uid]=req.Serial
	if passPromptBusy[uid]then promptResult(uid,record,req.Key,req.Serial,false,nil,"Checking");return end
	if not promptHarbor(uid,p,record)then promptResult(uid,record,req.Key,req.Serial,false,nil,"HarborRequired");return end
	local token={Serial=req.Serial,Record=record};passPromptBusy[uid]=token
	local called,ok,passId,reason=pcall(passService.AuthorizePrompt,passService,uid,record.Generation,sid,req.Key,p)
	if passPromptBusy[uid]~=token then return end
	passPromptBusy[uid]=nil
	if passPromptSerial[uid]~=req.Serial or passAdmissions[uid]~=record then return end
	if not promptHarbor(uid,p,record)then promptResult(uid,record,req.Key,req.Serial,false,nil,"HarborRequired");return end
	if not called or ok~=true or not passConfigured or passId~=moneyPassId or not Monetization.ValidPassId(passId)then
		promptResult(uid,record,req.Key,req.Serial,false,nil,if called then reason else "Unavailable");return
	end
	promptResult(uid,record,req.Key,req.Serial,true,passId,"Ok")
end)
R.SubInput.OnServerEvent:Connect(function(p,payload)local uid=authenticated(p);if uid then vehicle:HandleInput(uid,payload)end end)
R.SubRelease.OnServerEvent:Connect(function(p,gen,epoch)local uid=authenticated(p);if uid then vehicle:HandleRelease(uid,gen,epoch)end end)
R.SubAction.OnServerEvent:Connect(function(p,payload)local uid=authenticated(p);if uid then vehicle:HandleAction(uid,payload)end end)
R.SubCaptureRequest.OnServerEvent:Connect(function(p,payload)
	local uid=authenticated(p);if not uid then return end
	local ok,reason=capture:Handle(uid,payload)
	if type(payload)=="table"and type(payload.SessionId)=="string"and #payload.SessionId>=1 and #payload.SessionId<=128
		and string.match(payload.SessionId,"^[%w_%.:/%-]+$")and type(payload.Sequence)=="number"
		and payload.Sequence>=1 and payload.Sequence<=2147483647 and payload.Sequence%1==0
		and (not ok or payload.Action~="Aim")and budget(uid,"CaptureAck",12,16)then
		send(R.SubCaptureResult,uid,{SessionId=payload.SessionId,Sequence=payload.Sequence,Accepted=ok==true,
			Reason=if type(reason)=="string"and #reason<=80 then reason else nil})
	end
end)
R.AquariumAction.OnServerEvent:Connect(function(p,command)
	local uid=authenticated(p);if not uid then return end
	if not budget(uid,"Owner",1.5,4)then
		local a=aquarium:GetAdmission(uid)
		if type(command)=="table"and a and command.Generation==a.Generation and type(command.Sequence)=="number"and command.Sequence>=1 and command.Sequence<=1e12
			and command.Sequence%1==0 and type(command.RequestId)=="string"and #command.RequestId>=1 and #command.RequestId<=64
			and string.match(command.RequestId,"^[%w_%.:/%-]+$")and budget(uid,"OwnerReject",1,2)then
			send(R.AquariumOwnerResult,uid,{Ok=false,Reason="RateLimited",Generation=a.Generation,Sequence=command.Sequence,RequestId=command.RequestId})
		end
		return
	end
	local result=aquarium:ApplyOwner(uid,command)
	if result.Ok then
		pcall(function()metrics:OwnerCommitted(uid,result.Result,result.State)end)
		local state=vehicle:GetState(uid);local profile=result.State
		if type(command)=="table"and command.Action=="ResolveCrash"and profile then reconcileCrashChoice(uid,profile)end
		if profile and state and profile.ActiveFrame~=state.FrameId then
			local selected,why=vehicle:SetFrame(uid,state.Generation,profile.ActiveFrame)
			if not selected then p:SetAttribute("TT_V12AdmissionError","FramePlacement:"..tostring(why))end
		elseif state and type(command)=="table"and(command.Action=="BuyModule"or command.Action=="EquipModule"or command.Action=="RemoveModule"or command.Action=="LevelFrame"or command.Action=="PromoteFrame")then
			vehicle:RefreshFrameTuning(uid,state.Generation)
		elseif state and type(command)=="table"and command.Action=="UpdatePreferences"and command.Payload.Key=="AutoStabilise"then
			local preference=profile and profile.Preferences and profile.Preferences.AutoStabilise
			if type(preference)=="boolean"then vehicle:SetAutoStabilisePreference(uid,state.Generation,preference)end
		end
	end
	send(R.AquariumOwnerResult,uid,result)
	if result.Ok then profileChanged(uid,result.State,true)end
end)
R.AquariumPlotsRequest.OnServerEvent:Connect(function(p)
	local uid=authenticated(p);if uid and budget(uid,"Read",1,3)then
		send(R.AquariumPlotsState,uid,aquarium:GetPublicPlotList());local state=aquarium:GetOwnerState(uid);if state then reconcileCrashChoice(uid,state);send(R.AquariumOwnerState,uid,state)end;publishPass(uid,true)
	end
end)
local function placeAvatar(p,uid,plot)
	task.spawn(function()
		for _=1,60 do
			if closing or currentPlayer(uid)~=p then return end
			local state=vehicle:GetState(uid)
			if state and state.Phase=="Docked"and adapter:PlaceAvatar(uid,plot)then return end
			task.wait(.1)
		end
	end)
end
local function admit(p)
	if closing or not accepted(p)then return end
	local uid=uidOf(p);if uid<=0 or terminalAdmissions[uid]==p or admitting[uid]or releasing[uid]or (nextAdmission[uid]or 0)>now()then return end
	if people[uid] and people[uid]~=p then return end
	if QA then
		Workspace:SetAttribute("VoyageRuntimeMode","Game");p:SetAttribute("VoyageMode","Game");p:SetAttribute("VoyageSessionId",sid)
	end
	people[uid]=p;arrivalIds[uid]=p:GetAttribute("VoyageSessionId");p:SetAttribute("TT_V12OwnerKey",uid)
	local old=vehicle:GetState(uid)
	if old then
		if old.Phase=="Docked"and not old.DockBusy then
			local proof=aquarium:GetBoardingProof(uid)
			if proof and proof.ActiveFrame~=old.FrameId then
				local ok,reason=vehicle:SetFrame(uid,old.Generation,proof.ActiveFrame)
				p:SetAttribute("TT_V12AdmissionError",if ok then nil else "FramePlacement:"..tostring(reason));if ok then profileChanged(uid)end;nextAdmission[uid]=now()+3
			else
				local root=vehicle:GetVehicleRoot(uid,old.Generation)
				if root and root.Parent and root.Parent:GetAttribute("TT_V12EquippedVisualReady")~=true and now()>=(nextCosmeticRetry[uid]or 0)then
					nextCosmeticRetry[uid]=now()+10
					local owner=aquarium:GetOwnerState(uid)
					if owner then pcall(refreshCosmetics,uid,owner,true)end
				end
			end
		end
		return
	end
	admitting[uid]=true
	task.spawn(function()
		local ok,a=aquarium:Admit(uid)
		if closing then
			admitting[uid]=nil
			if not crashRecords[uid]and not pendingDepartures[uid]and not hasDepartureWork(uid)then
				releaseAdmission(uid,aquarium:GetAdmission(uid))
			end
			return
		end
		if currentPlayer(uid)~=p then
			local retained=aquarium:GetAdmission(uid)
			if retained and store:TerminalLeaseLoss(uid)then detachTerminalAdmission(uid)
			elseif crashRecords[uid]then
				local crash=crashRecords[uid];crash.Leaving=true;crash.ReleaseAdmission=retained;settleCrash(crash)
			elseif retained and hasDepartureWork(uid)then retainDeparture(uid,retained,capture:PendingExpeditionId(uid))
			elseif not pendingDepartures[uid]and not releasing[uid]then aquarium:CancelAdmission(uid)end
			admitting[uid]=nil;return
		end
		if ok then
            -- A temporary backend outage may remove the stale carrier while
            -- a death or retrieved specimen still owns an immutable save.
            -- Renew only the exact stored lease (AquariumService), settle
            -- before recreating, and never reinterpret death as old cargo.
            local crash=crashRecords[uid]
            if crash and not crash.Settled then settleCrash(crash)end
            if (crash and not crash.Settled)or capture:HasPendingCapture(uid) then
                p:SetAttribute("TT_V12AdmissionError",if crash then "CrashSettlementPending"else "CaptureSettlementPending")
                admitting[uid]=nil;nextAdmission[uid]=now()+1;return
            end
			local owner=aquarium:GetOwnerState(uid)
			if owner then reconcileCrashChoice(uid,owner)end
            if crash and crash.RecoveryId and not crash.DecisionResolved and (not owner or not owner.CrashRecovery or owner.CrashRecovery.EscrowId~=crash.RecoveryId)then
                p:SetAttribute("TT_V12AdmissionError","CrashSettlementPending")
                admitting[uid]=nil;nextAdmission[uid]=now()+1;return
            end
			local made,reason=vehicle:Admit(uid,a,owner and owner.ActiveFrame)
			if made then
                -- The newly constructed Docked carrier adopted the exact
                -- persisted recovery offer through PendingCrashRecovery.
                -- Retire the old carrier's transient crash gate only now.
                if crash and crash.Settled then
                    if crash.DecisionResolved then aquarium:RetireCrashDecision(uid,a.Generation,crash.RecoveryId,crash.ExpeditionId)end
                    crashRecords[uid]=nil
                end
				metrics:Admit(uid,owner,a);local state=vehicle:GetState(uid);if state then metrics:Phase(uid,state.Generation,state.Phase)end
				p:SetAttribute("TT_V12AdmissionError",nil);p:SetAttribute("TT_V12PlotId",a.PlotId)
				passAdmissions[uid]={Player=p,Generation=a.Generation,PlotId=a.PlotId};passPublished[uid]=nil;passEffective[uid]=nil;passPromptSerial[uid]=nil;passPromptBusy[uid]=nil
				passService:Admit(p,uid,a.Generation,sid,a.PlotId)
				profileChanged(uid);publishPass(uid,true);placeAvatar(p,uid,a.PlotId)
				if passConfigured then task.spawn(function()passService:CheckOwned(uid,a.Generation,"DoubleMoney")end)end
				if owner and not owner.CrashRecovery and (owner.PodCount+owner.LargePodCount)>0 then local s=vehicle:GetState(uid);vehicle:RecoverDockPods(uid,s.Generation)end
				if not p:GetAttribute("TT_V12CharacterHook")then
					p:SetAttribute("TT_V12CharacterHook",true)
					p.CharacterAdded:Connect(function()local state=aquarium:GetAdmission(uid);if state then placeAvatar(p,uid,state.PlotId)end end)
				end
			else
				p:SetAttribute("TT_V12AdmissionError",tostring(reason))
				aquarium:Release(uid,a.Generation);updatePlot(a.PlotId)
			end
		else
			if a=="LeaseLost"and store:TerminalLeaseLoss(uid)then detachTerminalAdmission(uid)
			else p:SetAttribute("TT_V12AdmissionError",tostring(a))end
		end
		admitting[uid]=nil;if not terminalAdmissions[uid]then nextAdmission[uid]=now()+3 end
	end)
end
Players.PlayerRemoving:Connect(function(p)
	local uid=uidOf(p);if terminalAdmissions[uid]==p then terminalAdmissions[uid]=nil;nextAdmission[uid]=nil;return end;if people[uid]~=p then return end
	local s=vehicle:GetState(uid);local a=aquarium:GetAdmission(uid)
	if a then removePass(uid,a.Generation)elseif passAdmissions[uid]then removePass(uid,passAdmissions[uid].Generation)end
	metrics:Remove(uid,aquarium:GetOwnerState(uid))
	merchantAccess:Remove(uid);merchantPublished[uid]=nil
	-- Explicit owner departure: scoped model/avatar cleanup before profile release.
	if s then vehicle:Remove(uid,s.Generation,"Leave")else local live=vehicle.Owners[uid];if live then vehicle:Remove(uid,live.Generation,"Leave")end end
	pcall(function()capture:RemovePlayer(uid)end);pcall(function()research:Remove(uid)end);people[uid]=nil;arrivalIds[uid]=nil;releasing[uid]=true
	local crash=crashRecords[uid]
	if crash then crash.Leaving=true;crash.ReleaseAdmission=a;settleCrash(crash)
 elseif a and store:TerminalLeaseLoss(uid)then detachTerminalAdmission(uid)
 elseif a and hasDepartureWork(uid)then retainDeparture(uid,a,capture:PendingExpeditionId(uid))
 else releaseAdmission(uid,a)end
	for k in pairs(budgets)do if k:sub(1,#tostring(uid)+1)==tostring(uid)..":"then budgets[k]=nil end end
end)
local accum,poll,environmentTick=0,0,0
local nextCheckpoint={};local checkpointBusy={}
Run.Heartbeat:Connect(function(dt)
	if closing then return end
	vehicle:Step(dt)
	accum+=dt;poll+=dt;environmentTick+=dt
	if accum>=.1 then
		accum%=.1
		local states=vehicle:GetAllStates();local ids={}
		for _,s in ipairs(states)do ids[#ids+1]=s.OwnerUserId end
		encounter:SetActors(states);encounter:Step();capture:Step(ids)
		for _,uid in ipairs(ids)do
			local snap=capture:Snapshot(uid)
			-- Each row is a fresh snapshot. Send only one copy of species metadata
			-- via the shared catalog, keeping all live state and timing reliable.
			for _,row in ipairs(snap.Creatures or {}) do
				row.Name=nil
				row.Rarity=nil
				row.WaterType=nil
				row.Length=nil
				row.StaggerThreshold=nil
			end
			send(R.SubCaptureState,uid,snap)
			local state=vehicle:GetState(uid);local root=state and vehicle:GetVehicleRoot(uid,state.Generation)
			if root then VisualRig.SetServerState(root.Parent,snap,now());CosmeticGear.SetControlVisual(root,snap.Control)end
		end
	end
	if environmentTick>=.5 then
		environmentTick%=.5
		local ids={};for _,s in ipairs(vehicle:GetAllStates())do ids[#ids+1]=s.OwnerUserId end
		environment:Step();research:Step(ids)
		local event=environment:Snapshot()
		for _,uid in ipairs(ids)do
			send(R.WorldEventState,uid,event);local doc=research:Snapshot(uid);if doc then send(R.ResearchState,uid,doc)end
			local admission=aquarium:GetAdmission(uid)
			if admission then sendMerchant(uid,admission,merchantContext(uid,admission))end
		end
	end
	if poll>=1 then
		poll=0
		for uid,record in pairs(profileReleases)do stepRelease(uid,record)end
		for _,p in ipairs(Players:GetPlayers())do admit(p)end
		for _,record in pairs(crashRecords)do
			settleCrash(record)
			-- A disconnected owner with an accepted death still owns the
			-- leased profile until escrow is durable; renew only if necessary.
			if record.Leaving and not record.Settled and now()>=(record.CheckpointAt or 0)and not record.CheckpointBusy then
				record.CheckpointBusy=true
				task.spawn(function()local ok=aquarium:Checkpoint(record.Uid);record.CheckpointBusy=nil;record.CheckpointAt=now()+(if ok then 32 else 3)end)
			end
		end
		for _,record in pairs(pendingDepartures)do settleDeparture(record)end
		for uid in pairs(people)do
			if not aquarium:GetAdmission(uid)then nextCheckpoint[uid]=nil
			elseif nextCheckpoint[uid]==nil then nextCheckpoint[uid]=now()+25+(uid%10)
			elseif now()>=nextCheckpoint[uid]and not checkpointBusy[uid]then
				checkpointBusy[uid]=true
				task.spawn(function()
					local ok=aquarium:Checkpoint(uid)
					if ok then profileChanged(uid)end
					checkpointBusy[uid]=nil;nextCheckpoint[uid]=now()+(if ok then 32+(uid%5)else 3)
				end)
			end
		end
		for uid in pairs(nextCheckpoint)do if not people[uid]then nextCheckpoint[uid]=nil end end
	end
end)
game:BindToClose(function()
	if closing then return end
	closing=true
	local crashDeadline=os.clock()+10
	while os.clock()<crashDeadline do
		local pendingCrash=false
		for _,record in pairs(crashRecords)do if not record.Settled then pendingCrash=true;settleCrash(record)end end
		for _,record in pairs(pendingDepartures)do pendingCrash=true;settleDeparture(record)end
        for uid in pairs(people)do if hasDepartureWork(uid)then pendingCrash=true;capture:FlushGearUse(uid);research:FlushPending(uid)end end
        if not pendingCrash then break end
        capture:Step({});task.wait(.1)
	end
	if purchaseFinishedConnection then purchaseFinishedConnection:Disconnect()end
	for uid,record in pairs(passAdmissions)do removePass(uid,record.Generation)end;passService:Destroy()
	research:Destroy();environment:Destroy();metrics:Destroy();if visitorTemplates then VisitorFactory.StopMerchants(world);VisitorFactory.Stop(visitorTemplates)end;vehicle:Destroy()
	for uid in pairs(people)do
		local record=crashRecords[uid]
		-- Do not release a known death as ordinary old-pod recovery if
		-- backend is unavailable. Leave lease to expire rather than
		-- advertise settled cargo; complete platform failure before any
		-- durable write remains an honest persistence limitation.
		if (not record or record.Settled)and not hasDepartureWork(uid)then
			releaseAdmission(uid,aquarium:GetAdmission(uid))
		end
	end
	local deadline=os.clock()+20
	for _,record in pairs(profileReleases)do record.RetryAt=0;record.Delay=1 end
	while (next(profileReleases)or next(admitting))and os.clock()<deadline do
		for uid,record in pairs(profileReleases)do stepRelease(uid,record)end
		if next(profileReleases)or next(admitting)then task.wait(.1)end
	end
end)
Workspace:SetAttribute("TT_SubmarineRuntimeError",nil)
Workspace:SetAttribute("TT_SubmarineRuntimeReady",true)
for _,p in ipairs(Players:GetPlayers())do admit(p)end
