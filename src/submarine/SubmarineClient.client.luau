--!nonstrict
-- One V1.2 presentation owner; no legacy sailing updates, no local physics.
local Workspace=game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"or game.PlaceId==98704929584390 or game.GameId==10791409101 then return end
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local Run=game:GetService("RunService")
local player=Players.LocalPlayer
local function mod(folder,name)return require(RS:WaitForChild(folder):WaitForChild(name))end
-- Wait for the real validator and authoritative runtime, not an old title
-- flag or presence of a model. Local fixture entry is explicit Studio only.
local qa=Run:IsStudio()and Workspace:GetAttribute("TT_SubmarineQA")==true
while player.Parent==Players and (Workspace:GetAttribute("TT_SubmarineRuntimeReady")~=true
	or not player:GetAttribute("TT_V12OwnerKey")or (not qa and player:GetAttribute("VoyageMode")~="Game"))do task.wait(.1)end
if player.Parent~=Players then return end
local sid=Workspace:GetAttribute("TT_V12WorldSessionId")
if type(sid)~="string"then return end
local namespace=RS:WaitForChild("TempestTide"):WaitForChild("V12")
local remotes=namespace:WaitForChild("Remotes")
local R={}
for _,name in ipairs({"SubInput","SubRelease","SubAction","SubState","SubResult","SubCaptureRequest","SubCaptureState","SubCaptureResult","AquariumAction","AquariumOwnerState","AquariumOwnerResult","AquariumPlotsRequest","AquariumPlotsState","AquariumUnloadResult","ResearchState","WorldEventState","MerchantOpen","MerchantState"})do
	R[name]=remotes:WaitForChild(name)
end
local Templates=namespace:FindFirstChild("Templates")
local WorldConfig=mod("OverhaulWorldShared","WorldConfig")
local VisitorPresentation=mod("OverhaulWorldShared","VisitorPresentation")
local WorldVisualLOD=mod("OverhaulWorldShared","WorldVisualLOD")
local ExhibitPresentation=mod("OverhaulWorldShared","AquariumExhibitPresentation")
local EventPresentation=mod("OverhaulWorldShared","WorldEventPresentation")
local AmbientSchool=mod("OverhaulWorldShared","AmbientSchoolPresentation")
local WorldAudio=mod("OverhaulWorldShared","WorldAudio")
local WorldMusic=mod("OverhaulWorldShared","WorldMusic")
local WorldAmbience=mod("OverhaulWorldShared","WorldAmbience")
local WorldSurface=mod("OverhaulWorldShared","WorldSurfacePresentation")
local Config=mod("SubmarineShared","SubmarineConfig")
local Context=mod("SubmarineShared","SubmarineInteractionContext")
local Controller=mod("SubmarineShared","SubmarineClientController")
local RigController=mod("SubmarineShared","SubmarineRigClient")
local HangarPreview=mod("SubmarineShared","SubmarineHangarPreview")
local Pods=mod("SubmarineShared","SubmarinePodPresentation")
local ModuleRig=mod("SubmarineShared","SubmarineModuleRig")
local Capture=mod("SubcaptureShared","SubCaptureClient")
local UI=mod("OverhaulUI","OverhaulUIController")
local Catalog=mod("AquariumShared","AquariumCatalog")
local MerchantCatalog=mod("AquariumShared","MerchantCatalog")
local CreatureCatalog=mod("SubcaptureShared","CreatureCatalog")
local flight,capture,ui
local plots,profile,researchState={},nil,nil
local manualRoute,tutorialRoute,tutorialActive=nil,nil,false
local rebindAction,rebindToken=nil,0
local connections={}
local function connect(signal,fn)connections[#connections+1]=signal:Connect(fn)end
local settings={Sensitivity=1,RollFollow=false,ReducedMotion=false,ReducedShake=false,AimAssist=true,SfxVolume=.8,MusicVolume=.7,AmbienceVolume=.7}
local audio,ambience,rig,surface
local lastSonarSession,lastSonarAt=nil,nil
local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
audio=WorldAudio.new({mobile=mobile,volume=function()return settings.SfxVolume end,ambienceVolume=function()return settings.AmbienceVolume end})
-- Independent base theme only after accepted owner preferences and actual
-- title audio handoff. Never restarted by vehicle, weather, or UI phase.
local music=WorldMusic.new({
 volume=function()return profile and settings.MusicVolume end,
 authorized=function()
  return profile~=nil and player.Parent==Players and Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"
   and Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true and Workspace:GetAttribute("TT_V12WorldSessionId")==sid
   and player:GetAttribute("TT_V12OwnerKey")~=nil and (qa or player:GetAttribute("VoyageMode")=="Game")
 end,
 menuInactive=function()return Workspace:GetAttribute("StormMenuActive")~=true and Workspace:GetAttribute("MenuAudioActive")~=true end,
})
local eventVisual=EventPresentation.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,
	onCue=function(kind,phase,pos,id)audio:OnEventCue(kind,phase,pos,id);if surface then surface:OnEventCue(kind,phase,pos,id)end end})
eventVisual:SetSession(sid)
surface=WorldSurface.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,eventProvider=function()return eventVisual:CurrentDescriptor()end})
ambience=WorldAmbience.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,audio=audio,
	eventProvider=function()return eventVisual:Impact()end,
	hullEventProvider=function()return eventVisual:CurrentDescriptor()end,
	vehicleProvider=function()if not flight then return nil,nil end;local _,root=flight:getModel();return flight:getState(),root end})
local visuals={audio,music,eventVisual,ambience,surface,
	VisitorPresentation.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,
		onReaction=function(position)audio:PlayCue("Aquarium.VisitorReact",position,nil,.5)end}),
	WorldVisualLOD.new({mobile=mobile}),
	ExhibitPresentation.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,
		onUpgrade=function(position,rid)ambience:Burst("RoomUnlock",position)end,
		onTreat=function(position)ambience:Burst("Treat",position);audio:PlayCue("Aquarium.Treat",position,nil,.6)end}),
	AmbientSchool.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,actorPositionProvider=function()local state=flight and flight:getState();return state and state.Position end}),
}
for _,visual in ipairs(visuals)do visual:Start()end
local function captureAction(action,extra)
	if not capture then return false end
	local view=capture:GetView()
	local source=if type(extra)=="string"then extra else "PrimaryInput"
	if action=="Menu"then if ui then return ui:open("More",true)end;return false
	elseif action=="Toggle"then return ui and ui:captureToggle()or false
	elseif action=="PrimaryBegin"then
		if ui and ui:tetherIntent("Pull",true,source)then return true end
		if ui and ui:controlIntent(true,source)then return true end
		return ui and ui:primaryAction()or false
	elseif action=="PrimaryEnd"then
		if ui then ui:tetherIntent("Pull",false,source);ui:controlIntent(false,source)end;return true
	elseif action=="EaseBegin"or action=="EaseEnd"then
		return ui and ui:tetherIntent("Ease",action=="EaseBegin",source)or false
	elseif action=="Slot1"or action=="Slot2"then return ui and ui:selectControlSlot(if action=="Slot1"then 1 else 2)or false
	elseif action=="SelectCenter"or action=="SelectPointer"or action=="SelectTouch"then
		local camera=Workspace.CurrentCamera;if not camera then return false end
		local p=if action=="SelectCenter"then camera.ViewportSize*.5 elseif action=="SelectTouch"and typeof(extra)=="Vector2"then extra else UIS:GetMouseLocation()
		local old=view.SelectedTarget
		local ok=capture:SelectAtScreenPoint(p)
		if ok and action=="SelectPointer"and old then
			local selected=capture:GetView().SelectedTarget
			if selected and selected.Id==old.Id then return captureAction("PrimaryBegin",source)end
		end
		return ok
	elseif action=="Ability"then return flight and flight:invoke("UseAbility")or false
	end
	return capture:Send(action,extra)
end
local function aim(x,y,depth)
	return capture and capture:AimDelta(x,y,depth)
end
-- Selecting a destination is local navigation guidance only. It never
-- writes avatar or vehicle pose and never implies a server teleport.
local function setRoute(name,position)
	if typeof(position)~="Vector3"then return false end
	manualRoute={Name=name,Position=position};return true
end
local function visit(id)
	if not WorldConfig.GetPlot(id)then return false end
	local s=flight and flight:getState()
	if s and s.Phase~="Docked"then
		local position=s.DockPosition
		if typeof(position)~="Vector3"then return false end
		setRoute("HOME DOCK",position)
		if ui then ui:notify("Return to your dock","Steer toward the marked home berth. Slow down before docking.","info")end
	else
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		local plotsFolder=world and world:FindFirstChild("Plots");local plot=plotsFolder and plotsFolder:FindFirstChild(id)
		local markers=plot and plot:FindFirstChild("Markers");local entrance=markers and markers:FindFirstChild("Entrance")
		if not entrance then return false end
		setRoute(id,entrance.Position)
		if ui then ui:notify("Visit aquarium","Walk to the marked plot entrance.","info")end
	end
	return true
end
local function merchantMarker(world,id)
	if not profile or not MerchantCatalog.IsMerchant(id)then return nil end
	return Context.MerchantMarker(world,id,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation)
end
local function openMerchant(id)
	local s=flight and flight:getState()
	if not profile or not s or s.Phase~="Docked"or s.DockBusy or not MerchantCatalog.IsMerchant(id)then return false end
	R.MerchantOpen:FireServer({MerchantId=id,Generation=profile.Generation});return true
end
local function guideStation(kind,id)
	if not profile then return false end
	local state=flight and flight:getState();if not state or state.Phase~="Docked"then return false end
	local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
	if not world then return false end
	if kind=="Board"or kind=="Dock"then local p=world:FindFirstChild("BoardingPoint");return p and setRoute("BOARDING",p.Position)or false end
	if kind=="Merchant"or kind=="Build"or kind=="BuildTerminal"then
		local merchantId=if kind=="Merchant"then id else "AquariumContractor"
		local p=merchantMarker(world,merchantId)
		return p and setRoute(({FrameDealer="GARAGE DEALER",FrameEngineer="FRAME ENGINEER",UtilityDealer="UTILITY DEALER",GearDealer="GEAR DEALER",AquariumContractor="CONTRACTOR"})[merchantId]or"TALK HERE",p.Position)or false
	end
	if kind=="Forge"then local p=world:FindFirstChild("ServicesPoint");return p and setRoute("AQUAFORGE",p.Position)or false end
	local plotsFolder=world:FindFirstChild("Plots");local plot=plotsFolder and plotsFolder:FindFirstChild(profile.PlotId)
	if not plot or plot:GetAttribute("PlotGeneration")~=profile.Generation then return false end
	local markers=plot:FindFirstChild("Markers")
	local point=nil
	if kind=="Register"then point=markers and markers:FindFirstChild("Register")
	elseif kind=="Build"or kind=="BuildTerminal"then point=markers and markers:FindFirstChild("BuildTerminal")
	elseif kind=="Tank"then local tank=plot:FindFirstChild(id or "TankStarterA",true);point=tank and tank:FindFirstChild("Interact")end
	return point and setRoute(string.upper(kind),point.Position)or false
end
local function guideSite(id)
	if not researchState then return false end
	for _,site in ipairs(researchState.Sites or {})do
		if site.Id==id and typeof(site.Position)=="Vector3"then return setRoute(site.Name or id,site.Position)end
	end
	return false
end
-- Tutorial may direct only actual admitted owner/world targets, never
-- caller-supplied position or auto-board/select/catch. Manual route is
-- retained during tutorial but hidden while a single control arrow shows.
local function clearTutorialGuide(active)
	tutorialRoute=nil;tutorialActive=active~=false
end
local function guideTutorial(kind,id,_position,label)
	tutorialActive=true;tutorialRoute=nil
	local state=flight and flight:getState();if not state then return false end
	local world=Workspace:FindFirstChild(WorldConfig.WorldModelName);if not world then return false end
	local pos=nil
	if kind=="Board"then local m=world:FindFirstChild("BoardingPoint");pos=m and m.Position
	elseif kind=="Move"then
		pos=state.Position+state.Pose.LookVector*20
		if not WorldConfig.CanOccupy(state.FrameId,pos)then local zone=WorldConfig.GetZone("SunlitShelf");pos=zone and zone.Center end
	elseif kind=="Creature"then
		local view=capture and capture:GetView()
		if view then for _,e in ipairs(view.Creatures or {})do if e.Id==id and not e.Claimed then pos=e.Position;break end end end
	elseif kind=="Home"then pos=state.DockPosition
	elseif kind=="Merchant"or kind=="UtilityDealer"or kind=="OwnAquariumContractor"or kind=="BuildTerminal"then
		local mid=if kind=="Merchant"then id elseif kind=="UtilityDealer"then "UtilityDealer"else "AquariumContractor"
		local point=merchantMarker(world,mid);pos=point and point.Position
	elseif kind=="Forge"then local m=world:FindFirstChild("ServicesPoint");pos=m and m.Position
	else
		local pf=world:FindFirstChild("Plots");local plot=profile and pf and pf:FindFirstChild(profile.PlotId)
		if not plot or plot:GetAttribute("PlotGeneration")~=profile.Generation then return false end
		local markers=plot:FindFirstChild("Markers");local point=nil
		if kind=="OwnAquarium"then point=markers and markers:FindFirstChild("Entrance")
		elseif kind=="Register"then point=markers and markers:FindFirstChild("Register")
		elseif kind=="BuildTerminal"then point=markers and markers:FindFirstChild("BuildTerminal")
		elseif kind=="Tank"then local t=plot:FindFirstChild(id or "TankStarterA",true);point=t and t:FindFirstChild("Interact")end
		pos=point and point.Position
	end
	if typeof(pos)~="Vector3"then return false end
	local short=if type(label)=="string"then label:sub(1,32)else "GO HERE"
	tutorialRoute={Name=short,Position=pos,Kind=kind,Id=id};return true
end
-- One local accessibility/audio preview; durable owner mutation is made
-- once by UI, and confirmed profile snapshots reconcile local preferences.
local function setPreference(key,value)
	if key=="CameraSensitivity"and type(value)=="number"then settings.Sensitivity=math.clamp(value,.25,2)
	elseif key=="SfxVolume"or key=="MusicVolume"or key=="AmbienceVolume"then
		if type(value)~="number"then return false end;settings[key]=math.clamp(value,0,1);player:SetAttribute("TT_"..key,settings[key])
	elseif key=="GamepadPreset"and (value=="Standard"or value=="Southpaw")then
		settings.GamepadPreset=value;if flight then flight:setControlBindings(flight.Bindings,value)end
	elseif key=="HudScale"and type(value)=="number"then settings.HudScale=math.clamp(value,1,1.15)
	elseif type(value)=="boolean"and (key=="ReducedMotion"or key=="ReducedShake"or key=="RollFollow"or key=="AimAssist"or key=="HighContrast"or key=="Subtitles"or key=="AutoStabilise")then
		settings[key]=value
		if key=="ReducedMotion"and rig then rig.ReducedMotion=value end
		local names={ReducedMotion="TT_ReducedMotion",ReducedShake="TT_SubReducedShake",RollFollow="TT_SubCameraRollFollow",AimAssist="TT_SubAimAssist",Subtitles="TT_Subtitles"}
		if names[key]then player:SetAttribute(names[key],value)end
	else return false end
	return true
end
local actions={
	uiCue=function(key,gain)
		if key~="UI.PanelOpen" and key~="UI.PanelClose" and key~="UI.Select" then return false end
		return audio:PlayCue(key,nil,nil,math.clamp(tonumber(gain) or .55,0,1))
	end,
	invoke=function(action,value)return flight and flight:invoke(action,value)end,
	setHeldAxis=function(axis,value,source)return flight and flight:setHeldAxis(axis,value,source)end,
	setInputEnabled=function(enabled)if flight then flight:setInputEnabled(enabled)end end,
	setContext=function(ctx)if ctx~="InteractionModal"then rebindAction=nil end;if flight then flight:setContext(ctx)end end,
	capture=captureAction,aimDelta=aim,useAbility=function()return flight and flight:invoke("UseAbility")end,owner=function(cmd)R.AquariumAction:FireServer(cmd)end,
	openMerchant=openMerchant,requestPlots=function()R.AquariumPlotsRequest:FireServer()end,visit=visit,guideStation=guideStation,guideSite=guideSite,guideTutorial=guideTutorial,clearTutorialGuide=clearTutorialGuide,setPreference=setPreference,
	captureBinding=function(action)
		if not flight or not flight:isBindingAction(action)or flight.Context~="InteractionModal"then return false end
		rebindAction=action;rebindToken+=1
		local token=rebindToken;task.delay(10,function()if rebindToken==token then rebindAction=nil end end)
		if ui then ui:notify("Press a key","Esc to cancel","info")end
		return true
	end,
	getFrameTemplate=function(id)local folder=Templates and Templates:FindFirstChild("Submarines");return folder and folder:FindFirstChild(id)end,
	attachHangarPreview=function(frameClone,frameId,ownerGear,slot)local folder=Templates and Templates:FindFirstChild("Modules");return HangarPreview.Attach(frameClone,frameId,ownerGear,function(id)return folder and folder:FindFirstChild(id)end,slot)end,
	getCreatureTemplate=function(id)local creature=CreatureCatalog.Get(id);local folder=Templates and Templates:FindFirstChild("Creatures");return folder and creature and folder:FindFirstChild(creature.Model or "")end,
}
flight=Controller.new({Player=player,World=Workspace,Remotes=R,Settings=settings,
	CaptureAction=captureAction,AimDelta=aim,ReleaseAction=function()if ui then ui:_releaseAll()end end,PrimaryAction=function()if ui then return ui:contextAction()end;return false end,
	StateChanged=function(state)
        local view=flight.CapturePresentation
        if state.Phase~="Flight"and state.Phase~="Capture" or view and view.SessionId~=state.ExpeditionId then
            flight:setCapturePresentation(nil);flight:setCaptureTarget(nil)
        end
        audio:OnVehicleState(state,function(position,id)ambience:CrashBurst(position,id)end)
		if ui then ui:applyVehicle(state)end
        if capture then capture:ObserveVehicle(state)end
	end,
	ResultChanged=function(result)
		if ui and result.Ok~=true then ui:notify("Submarine",tostring(result.Reason),"info")end
	end})
capture=Capture.new({RequestRemote=R.SubCaptureRequest,StateRemote=R.SubCaptureState,ResultRemote=R.SubCaptureResult,
	Templates=Templates and Templates:FindFirstChild("Creatures"),AllowFallback=qa,VehicleState=function()return flight:getState()end,
	GetVehicleRoot=function()local _,root=flight:getModel();return root end,
	OnControlEffect=function(fx)audio:OnControlEffect(fx)end,
	GetPodPose=function(slot)local _,root=flight:getModel();return Pods.MarkerPose(root,slot)end,

	GetControlOrigin=function(slot,ownerUid,vehicleId,cueId)
        if (slot~=1 and slot~=2)or type(vehicleId)~="string"or type(cueId)~="string"then return nil end
        local own=player:GetAttribute("TT_V12OwnerKey")or player.UserId
        ownerUid=ownerUid or own
        local model,root=flight:getModel()
        if ownerUid~=own then
            model=nil;root=nil;local folder=Workspace:FindFirstChild("V12Submarines")
            if folder then for _,m in ipairs(folder:GetChildren())do
                if m:GetAttribute("TT_V12OwnerUserId")==ownerUid and m:GetAttribute("TT_V12VehicleId")==vehicleId then
                    if model then return nil end;model=m;root=m:FindFirstChild("SubRoot")
                end
            end end
        end
        if not model or not root or root.Parent~=model or model:GetAttribute("TT_V12VehicleId")~=vehicleId or model:GetAttribute("TT_V12OwnerUserId")~=ownerUid then return nil end
        local exact=nil
        for _,clone in ipairs(model:GetChildren())do
            if clone.Name=="TT_EquippedCosmetic"..slot and clone:GetAttribute("TT_ModuleCueId")==cueId then
                local origin=ModuleRig.FindOrigin(root,clone,slot)
                if origin then if exact then return nil end;exact=origin end
            end
        end
        -- Arrival order or a newer equipped item can make the actual
        -- cue marker temporarily unavailable. Render target-only instead
        -- of attaching the old event to the new carrier/slot.
        return if exact then exact.WorldPosition else nil
    end,
	OnState=function(view)
		local state=flight:getState()
        if not state or (state.Phase~="Flight"and state.Phase~="Capture") or view.SessionId~=state.ExpeditionId then return end
        if not ui or not ui:applyCapture(view)then return end
        audio:OnCaptureView(view,state)
		-- The capture client owns the sole accepted scan visual. The primary
		-- ping uses the same canonical origin/time, never current vehicle pose
		-- or an inferred cooldown. Response echoes retain their own SFX keys.
		if view.SessionId~=lastSonarSession then lastSonarSession=view.SessionId;lastSonarAt=nil end
		local scanAt,origin,range=view.SonarAt,view.SonarOrigin,view.SonarRange
		local scanNow=Workspace:GetServerTimeNow()
		local function scanFinite(n)return type(n)=="number" and n==n and math.abs(n)<1e12 end
		if view.ExpeditionId==state.ExpeditionId and scanFinite(scanAt) and scanAt>=0 and scanFinite(view.ServerTime)
			and scanNow-view.ServerTime>=-.2 and scanNow-view.ServerTime<=.70 and scanNow-scanAt>=-.1 and scanNow-scanAt<=.80
			and (lastSonarAt==nil or scanAt>lastSonarAt) and typeof(origin)=="Vector3" and scanFinite(origin.X) and scanFinite(origin.Y) and scanFinite(origin.Z)
			and scanFinite(range) and range>=30 and range<=150 then
			lastSonarAt=scanAt
			audio:PlayCue("Sonar.Ping",origin,"SonarPrimary:"..view.SessionId..":"..tostring(scanAt),.88)
		end
		local target=view.Target
		flight:setCaptureTarget(target and (target.AnchorPoint or target.Position));flight:setCapturePresentation(view)
	end})
ui=UI.new({Player=player,OwnerUserId=player:GetAttribute("TT_V12OwnerKey"),World=Workspace,Actions=actions,Catalog=Catalog,Frames=Config.Frames,Templates=Templates,Settings=settings})
ui:setSession(sid);ui:start()
local function syncAcceptedProfile()
    local state=ui.Model.Private
    if not state then return end
    profile=state
    if state.ControlBindings then flight:setControlBindings(state.ControlBindings,(state.Preferences and state.Preferences.GamepadPreset)or "Standard")end
    for key,value in pairs(state.Preferences or {})do
        if key=="SfxVolume"or key=="MusicVolume"or key=="AmbienceVolume"or key=="Subtitles"or key=="AutoStabilise"or key=="GamepadPreset"then setPreference(key,value)end
    end
end
connect(R.AquariumOwnerState.OnClientEvent,function(state)
    if ui:applyProfile(state) then syncAcceptedProfile()end
end)
connect(UIS.InputBegan,function(input)
	if not rebindAction or not flight or flight.Context~="InteractionModal"or input.UserInputType~=Enum.UserInputType.Keyboard then return end
	if input.KeyCode==Enum.KeyCode.Escape then rebindAction=nil;return end
	if UIS:GetFocusedTextBox()then return end
	local name=input.KeyCode.Name
	if not flight:isBindingKey(name)then if ui then ui:notify("Choose another key","Use a letter or movement key","info")end;return end
	local action=rebindAction;rebindAction=nil
	-- Exactly one durable owner preference request. Gameplay input mapping
	-- changes only when the confirmed profile arrives; no stuck key.
	if ui then ui:owner("RemapControl",{Action=action,Key=name})end
end)
connect(R.AquariumOwnerResult.OnClientEvent,function(ack)if ui:applyOwnerReceipt(ack)then syncAcceptedProfile();audio:OnOwnerReceipt(ack)end end)
local unloadSeen={}
connect(R.AquariumUnloadResult.OnClientEvent,function(receipt)
	if type(receipt)=="table"and type(receipt.ReceiptId)=="string"and not unloadSeen[receipt.ReceiptId]then
		unloadSeen[receipt.ReceiptId]=true;audio:OnUnloadReceipt(receipt)
		if receipt.BossReward==true then ui:notify("MIREMAW SECURED",tostring(receipt.CoinsAwarded or 0).." Coins • "..tostring(receipt.TrophyTitle or "Apex trophy"),"success",{Icon="Award",Major=true})end
	end
end)
connect(R.MerchantState.OnClientEvent,function(dto)
	if ui and ui.applyMerchantState then ui:applyMerchantState(dto)end
end)
connect(R.AquariumPlotsState.OnClientEvent,function(rows)
	if ui:applyPublicPlots(rows)then plots=ui.Model.PublicPlots end
end)
connect(R.ResearchState.OnClientEvent,function(doc)if ui.applyResearch and ui:applyResearch(doc)then researchState=doc end end)
connect(R.WorldEventState.OnClientEvent,function(doc)eventVisual:ApplySnapshot(doc,sid);if ui.applyWorldEvent then ui:applyWorldEvent(doc)end end)
rig=RigController.new(Workspace,Run);rig.ReducedMotion=settings.ReducedMotion==true
flight:start()
R.AquariumPlotsRequest:FireServer()
-- A single physical plot visitor/route indicator. Read-only local targets,
-- no fabricated server position or public profile access.
local routePart=Instance.new("Part");routePart.Name="TT_V12LocalRoute";routePart.Size=Vector3.one
routePart.Anchored=true;routePart.CanCollide=false;routePart.CanTouch=false;routePart.CanQuery=false
routePart.Transparency=1;routePart.Parent=Workspace
local bb=Instance.new("BillboardGui");bb.Name="RouteMarker";bb.Size=UDim2.fromOffset(156,68);bb.AlwaysOnTop=true;bb.Enabled=false;bb.Parent=routePart
local arrow=Instance.new("TextLabel");arrow.Size=UDim2.fromScale(1,.60);arrow.BackgroundTransparency=1;arrow.Text="▼";arrow.TextColor3=Color3.fromRGB(255,220,86);arrow.TextStrokeTransparency=.2;arrow.TextScaled=true;arrow.Font=Enum.Font.GothamBlack;arrow.Parent=bb
local label=Instance.new("TextLabel");label.Position=UDim2.fromScale(0,.60);label.Size=UDim2.fromScale(1,.40);label.BackgroundColor3=Color3.fromRGB(12,50,65);label.BackgroundTransparency=.12
label.TextColor3=Color3.fromRGB(245,252,237);label.Font=Enum.Font.GothamBold;label.TextSize=15;label.Parent=bb
local guideGui=Instance.new("ScreenGui");guideGui.Name="TT_V12RouteEdge";guideGui.IgnoreGuiInset=true;guideGui.ResetOnSpawn=false;guideGui.DisplayOrder=27;guideGui.Parent=player:WaitForChild("PlayerGui")
local edge=Instance.new("TextLabel");edge.AnchorPoint=Vector2.new(.5,.5);edge.Size=UDim2.fromOffset(48,48);edge.BackgroundTransparency=1;edge.Text="▶";edge.TextScaled=true;edge.TextColor3=Color3.fromRGB(255,220,86);edge.TextStrokeTransparency=.15;edge.Font=Enum.Font.GothamBlack;edge.Visible=false;edge.Parent=guideGui
local edgeText=Instance.new("TextLabel");edgeText.AnchorPoint=Vector2.new(.5,.5);edgeText.Size=UDim2.fromOffset(128,24);edgeText.BackgroundColor3=Color3.fromRGB(12,50,65);edgeText.BackgroundTransparency=.1;edgeText.TextColor3=Color3.fromRGB(245,252,237);edgeText.Font=Enum.Font.GothamBold;edgeText.TextSize=15;edgeText.Visible=false;edgeText.Parent=guideGui
local timer=0;local viewed,lastContext=nil,nil
connect(Run.Heartbeat,function(dt)
	timer+=dt;if timer<.25 then return end;timer=0
	local s=flight:getState();local char=player.Character
	local root=char and char:FindFirstChild("HumanoidRootPart")
	local ctx={}
	if s and s.Phase=="Docked"and root and profile then
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		ctx=Context.Resolve(world,WorldConfig,root.Position,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation,not qa)
		local nearest=nil
		for _,dto in ipairs(plots)do if dto.PlotId==ctx.ViewedPlotId then nearest=dto;break end end
		local key=nearest and nearest.PlotId..":"..tostring(nearest.Generation)..":"..tostring(nearest.Revision)..":"..tostring(nearest.Occupied)..":"..tostring(nearest.OwnerUserId)..":"..tostring(nearest.Loading)
		if key~=viewed then viewed=key;ui:setViewedPlot(nearest)end
	elseif viewed~=nil then viewed=nil;ui:setViewedPlot(nil)end
	local key=tostring(ctx.NearDock)..":"..tostring(ctx.NearForge)..":"..tostring(ctx.NearHarbor)..":"..tostring(ctx.NearBuild)..":"..tostring(ctx.NearRegister)..":"..tostring(ctx.NearTankId)..":"..tostring(ctx.NearSocketId)..":"..tostring(ctx.NearExpansionRoomId)..":"..tostring(ctx.NearExpansionTankId)..":"..tostring(ctx.OwnPlot)..":"..tostring(ctx.NearMerchantId)..":"..tostring(ctx.NearMerchantUnavailableId)
	if key~=lastContext then lastContext=key;ui:setContext(ctx)end

	local route=if tutorialActive then tutorialRoute else manualRoute
	local camera=Workspace.CurrentCamera
	if route and route.Kind=="Creature"then
		local found=false;local view=capture:GetView()
		for _,e in ipairs(view.Creatures or {})do if e.Id==route.Id and not e.Claimed then route.Position=e.Position;found=true;break end end
		if not found then route=nil end
	end
	local target=route and route.Position
	local pos=if s and s.Phase~="Docked"then s.Position else root and root.Position
	if typeof(target)=="Vector3"and typeof(pos)=="Vector3"and camera then
		local dist=(target-pos).Magnitude
		routePart.Position=target+Vector3.new(0,if s and s.Phase~="Docked"then 0 else 3,0)
		local v,onScreen=camera:WorldToViewportPoint(routePart.Position)
		local visible=dist>3 and Workspace:GetAttribute("StormMenuActive")~=true
		bb.Enabled=visible and onScreen and v.Z>0
		label.Text=route.Name
		edge.Visible=visible and not bb.Enabled;edgeText.Visible=edge.Visible;edgeText.Text=route.Name
		if edge.Visible then
			local size=camera.ViewportSize;local center=size*.5
			local d=Vector2.new(v.X-center.X,v.Y-center.Y);if v.Z<0 then d=-d end
			if d.Magnitude<.1 then d=Vector2.new(0,-1)end
			local unit=d.Unit;local limit=math.min((center.X-52)/math.max(math.abs(unit.X),.001),(center.Y-74)/math.max(math.abs(unit.Y),.001))
			local p=center+unit*math.max(1,limit)
			edge.Position=UDim2.fromOffset(p.X,p.Y);edge.Rotation=math.deg(math.atan2(unit.Y,unit.X))
			edgeText.Position=UDim2.fromOffset(math.clamp(p.X,70,size.X-70),math.clamp(p.Y+34,20,size.Y-20))
		end
	else bb.Enabled=false;edge.Visible=false;edgeText.Visible=false end
end)
local pg=player:WaitForChild("PlayerGui");pg:SetAttribute("TT_SubmarineClientReady",true)
script.Destroying:Connect(function()
	for _,c in ipairs(connections)do c:Disconnect()end
	for _,visual in ipairs(visuals)do visual:Stop()end
	rig:Destroy();flight:destroy();capture:Destroy();ui:destroy();routePart:Destroy();guideGui:Destroy()
	pg:SetAttribute("TT_SubmarineClientReady",nil)
end)
