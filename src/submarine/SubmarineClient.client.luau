--!nonstrict
-- One V1.2 presentation owner; no legacy sailing updates, no local physics.
local Workspace=game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"or game.PlaceId==98704929584390 or game.GameId==10791409101
	or (game.PlaceId==0)~=(game.GameId==0) then return end
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local Run=game:GetService("RunService")
local Gui=game:GetService("GuiService")
local player=Players.LocalPlayer
-- Runtime readiness is authoritative; replica readiness is a separate
-- local condition. Wait without acquiring visual/input owners, and cancel
-- cleanly if the script/player/world goes away during initial replication.
local stopped=false;local cleanup
script.Destroying:Connect(function()stopped=true;if cleanup then cleanup()end end)
local qa=Run:IsStudio()and Workspace:GetAttribute("TT_SubmarineQA")==true
while not stopped and player.Parent==Players and (Workspace:GetAttribute("TT_SubmarineRuntimeReady")~=true
	or type(Workspace:GetAttribute("TT_V12WorldSessionId"))~="string"or not player:GetAttribute("TT_V12OwnerKey")or (not qa and player:GetAttribute("VoyageMode")~="Game"))do task.wait(.1)end
if stopped or player.Parent~=Players then return end
local sid=Workspace:GetAttribute("TT_V12WorldSessionId")
local uid=player:GetAttribute("TT_V12OwnerKey")
if type(sid)~="string"or #sid==0 then return end
local function live()
	return not stopped and player.Parent==Players and Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true
		and Workspace:GetAttribute("TT_V12WorldSessionId")==sid and player:GetAttribute("TT_V12OwnerKey")==uid
		and (qa or player:GetAttribute("VoyageMode")=="Game")
end
local pg
local function replica(find,reason)
	local attempts=0
	while live()do
		local value=find();if value then return value end
		attempts+=1
		-- Keep slow replication recoverable, with a bounded cheap attempt
		-- and honest loader message rather than hanging on WaitForChild.
		if attempts>=80 and pg and pg:GetAttribute("TT_SubmarineClientError")~=reason then pg:SetAttribute("TT_SubmarineClientError",reason)end
		task.wait(.25)
	end
	return nil
end
pg=replica(function()return player:FindFirstChildOfClass("PlayerGui")end,"ClientReplicaPending")
if not pg then return end
pg:SetAttribute("TT_SubmarineClientReady",false)
local namespace=replica(function()
	local tt=RS:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12")
	return v and v:IsA("Folder") and v or nil
end,"ClientReplicaPending")
if not namespace then return end
local R={}
local remoteNames={"SubInput","SubRelease","SubAction","SubState","SubResult","SubCaptureRequest","SubCaptureState","SubCaptureResult","AquariumAction","AquariumOwnerState","AquariumOwnerResult","AquariumPlotsRequest","AquariumPlotsState","AquariumUnloadResult","ResearchState","WorldEventState","MerchantOpen","MerchantState","PassState","PassPromptRequest","PassPromptResult"}
local remotes=replica(function()
	local folder=namespace:FindFirstChild("Remotes")
	if not folder or not folder:IsA("Folder")then return nil end
	for _,name in ipairs(remoteNames)do
		-- Mirror the server's exact channel kinds. RemoteEvent and
		-- UnreliableRemoteEvent are sibling classes, not interchangeable.
		local class=if name=="SubInput"then "UnreliableRemoteEvent"else "RemoteEvent"
		local node=folder:FindFirstChild(name);if not node or not node:IsA(class)then return nil end
		R[name]=node
	end
	return folder
end,"ClientReplicaPending")
if not remotes then return end
local function mod(folder,name)
	local node=replica(function()
		local group=RS:FindFirstChild(folder);local item=group and group:FindFirstChild(name)
		return item and item:IsA("ModuleScript")and item or nil
	end,"ClientReplicaPending")
	if node then return require(node)end
	return nil
end
local Templates=namespace:FindFirstChild("Templates")
local WorldConfig=mod("OverhaulWorldShared","WorldConfig")
local VisitorPresentation=mod("OverhaulWorldShared","VisitorPresentation")
local WorldVisualLOD=mod("OverhaulWorldShared","WorldVisualLOD")
local ExhibitPresentation=mod("OverhaulWorldShared","AquariumExhibitPresentation")
local EventPresentation=mod("OverhaulWorldShared","WorldEventPresentation")
local AmbientSchool=mod("OverhaulWorldShared","AmbientSchoolPresentation")
local OceanDecorative=mod("OverhaulWorldShared","OceanDecorativePresentation")
local WorldAudio=mod("OverhaulWorldShared","WorldAudio")
local WorldMusic=mod("OverhaulWorldShared","WorldMusic")
local WorldAmbience=mod("OverhaulWorldShared","WorldAmbience")
local WorldSurface=mod("OverhaulWorldShared","WorldSurfacePresentation")
local Config=mod("SubmarineShared","SubmarineConfig")
local Context=mod("SubmarineShared","SubmarineInteractionContext")
local Controller=mod("SubmarineShared","SubmarineClientController")
local Navigation=mod("SubmarineShared","SubmarineMapNavigation")
local RigController=mod("SubmarineShared","SubmarineRigClient")
local HangarPreview=mod("SubmarineShared","SubmarineHangarPreview")
local Pods=mod("SubmarineShared","SubmarinePodPresentation")
local ModuleRig=mod("SubmarineShared","SubmarineModuleRig")
local Capture=mod("SubcaptureShared","SubCaptureClient")
local UI=mod("OverhaulUI","OverhaulUIController")
local JournalRules=mod("OverhaulUI","OverhaulUIJournalRules")
local Catalog=mod("AquariumShared","AquariumCatalog")
local MerchantCatalog=mod("AquariumShared","MerchantCatalog")
local Monetization=mod("AquariumShared","MonetizationCatalog")
local CreatureCatalog=mod("SubcaptureShared","CreatureCatalog")
if not live()then return end
if not qa then
	Templates=replica(function()
		local folder=namespace:FindFirstChild("Templates")
		if not folder or not folder:IsA("Folder")then return nil end
		local creatures=folder:FindFirstChild("Creatures")
		if not creatures or not folder:FindFirstChild("Modules")or not folder:FindFirstChild("Submarines")then return nil end
		return Capture.ValidateTemplates(creatures)and folder or nil
	end,"ClientAssetsPending")
	if not Templates then return end
end
pg:SetAttribute("TT_SubmarineClientError",nil)
-- Acquire the local landscape preference and all resource owners only
-- after the same strict creature import validation used by Capture.new.
local function initialize()
local flight,capture,ui
local plots,profile={},nil
local manualRoute,tutorialRoute,tutorialActive=nil,nil,false
local rebindAction,rebindToken=nil,0
local connections={}
local previewFolder,previewAdded,previewRemoved,previewDirty
local function connect(signal,fn)connections[#connections+1]=signal:Connect(fn)end
local settings={Sensitivity=1,RollFollow=false,ReducedMotion=false,ReducedShake=false,AimAssist=true,SfxVolume=.8,MusicVolume=.7,AmbienceVolume=.7}
local audio,ambience,rig,surface
local routePart,guideGui,cancelPassWork
local exhibitView
local visuals={}
local previousOrientation=nil
local cleaned=false
cleanup=function()
	if cleaned then return end;cleaned=true
	if cancelPassWork then pcall(cancelPassWork)end
	for _,c in ipairs(connections)do c:Disconnect()end
 if previewAdded then previewAdded:Disconnect();previewAdded=nil end;if previewRemoved then previewRemoved:Disconnect();previewRemoved=nil end;previewFolder=nil
	-- Release UI physical holds before retiring flight/capture owners.
	if ui then pcall(ui.destroy,ui)end
	if flight then pcall(flight.destroy,flight)end
	if capture then pcall(capture.Destroy,capture)end
	if rig then pcall(rig.Destroy,rig)end
	for _,visual in ipairs(visuals)do pcall(visual.Stop,visual)end
	if routePart then routePart:Destroy()end
	if guideGui then guideGui:Destroy()end
	pg:SetAttribute("TT_SubmarineClientReady",nil)
	if previousOrientation~=nil and pg.ScreenOrientation==Enum.ScreenOrientation.LandscapeSensor then pg.ScreenOrientation=previousOrientation end
end
if UIS.TouchEnabled then previousOrientation=pg.ScreenOrientation;pg.ScreenOrientation=Enum.ScreenOrientation.LandscapeSensor end
local function ownVisual(v)table.insert(visuals,v);return v end
local lastSonarSession,lastSonarAt=nil,nil
local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
audio=ownVisual(WorldAudio.new({mobile=mobile,volume=function()return settings.SfxVolume end,ambienceVolume=function()return settings.AmbienceVolume end}))
-- Independent base theme only after accepted owner preferences and actual
-- title audio handoff. Never restarted by vehicle, weather, or UI phase.
local music=ownVisual(WorldMusic.new({
 volume=function()return profile and settings.MusicVolume end,
 authorized=function()
  return profile~=nil and player.Parent==Players and Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"
   and Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true and Workspace:GetAttribute("TT_V12WorldSessionId")==sid
   and player:GetAttribute("TT_V12OwnerKey")~=nil and (qa or player:GetAttribute("VoyageMode")=="Game")
 end,
 menuInactive=function()return Workspace:GetAttribute("StormMenuActive")~=true and Workspace:GetAttribute("MenuAudioActive")~=true end,
}))
local eventVisual=ownVisual(EventPresentation.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,
	onCue=function(kind,phase,pos,id)audio:OnEventCue(kind,phase,pos,id);if surface then surface:OnEventCue(kind,phase,pos,id)end end}))
eventVisual:SetSession(sid)
surface=ownVisual(WorldSurface.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,eventProvider=function()return eventVisual:CurrentDescriptor()end}))
ambience=ownVisual(WorldAmbience.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,audio=audio,
	eventProvider=function()return eventVisual:Impact()end,
	hullEventProvider=function()return eventVisual:CurrentDescriptor()end,
	vehicleProvider=function()if not flight then return nil,nil end;local _,root=flight:getModel();return flight:getState(),root end}))

ownVisual(VisitorPresentation.new({mobile=mobile,staffProvider=function()
			local chat=ui and ui.Conversation
			if chat and ui.Live and chat.Character==player.Character and chat.Panel==ui.Model.Panel and not chat.Closed
				and ui.Model:merchantValid(chat.Id) and Workspace:GetAttribute("StormMenuActive")~=true then
				return chat.Rig,chat
			end
			return nil,nil
		end,canReact=function()return ui~=nil and not ui.Model.Panel and not ui.PendingMerchant and Workspace:GetAttribute("StormMenuActive")~=true end,reducedMotion=function()return settings.ReducedMotion==true end,
		onReaction=function(position)audio:PlayCue("Aquarium.VisitorReact",position,nil,.5)end}))
	local worldLOD=ownVisual(WorldVisualLOD.new({mobile=mobile}))
	exhibitView=ownVisual(ExhibitPresentation.new({mobile=mobile,actor=function()
   local char=player.Character;local h=char and char:FindFirstChildOfClass("Humanoid")
   if h and h.Health>0 and not player:GetAttribute("TT_ReducedMotion") and not game:GetService("GuiService").ReducedMotionEnabled then return char end
   return nil
  end,Catalog=Catalog,OwnerUserId=uid,ownerProfileProvider=function()return profile end,reducedMotion=function()return settings.ReducedMotion==true end,
		onUpgrade=function(position,rid)ambience:Burst("RoomUnlock",position)end,
		onTreat=function(position)ambience:Burst("Treat",position);audio:PlayCue("Aquarium.Treat",position,nil,.6)end}))
	local function actorPosition()local state=flight and flight:getState();return state and state.Position end
 local ambientSchools=ownVisual(AmbientSchool.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,actorPositionProvider=actorPosition}))
 ownVisual(OceanDecorative.new({mobile=mobile,reducedMotion=function()return settings.ReducedMotion==true end,actorPositionProvider=actorPosition,
  schoolCount=function()return ambientSchools.visibleCount end,
  visibleArtProvider=function(source)return worldLOD:GetVisibleArt(source)end}))
visuals[4],visuals[5]=visuals[5],visuals[4]
for _,visual in ipairs(visuals)do if not live()then cleanup();return end;visual:Start()end
local function captureAction(action,extra)
	if not capture then return false end
	local view=capture:GetView()
	local source=if type(extra)=="string"then extra else "PrimaryInput"
	if action=="Menu"then if ui then return ui:open("More",true)end;return false
	elseif action=="PrimaryEnd"then
		-- Always clear the original physical input identity, even if an
		-- accepted phase update, modal or death has already changed lanes.
		if ui then ui:challengeIntent(false,source);ui:tetherIntent("Pull",false,source);ui:controlIntent(false,source)end;return true
	elseif action=="GadgetEnd"then
		-- Release is tied to the original physical source, never the
		-- currently selected slot or a changed capture phase.
		return ui and type(extra)=="table"and (extra.Slot==1 or extra.Slot==2)and type(extra.Source)=="string"and ui:gadgetIntent(extra.Slot,false,extra.Source)or false
	elseif not flight or not flight:hasActiveCarrier()then return false
	elseif action=="GadgetBegin"then
		if view.Phase~="IDLE"and view.Phase~="AIM"then return false end
		return ui and type(extra)=="table"and (extra.Slot==1 or extra.Slot==2)and type(extra.Source)=="string"and ui:gadgetIntent(extra.Slot,true,extra.Source)or false
	elseif action=="CaptureKey"then
		return (view.Phase=="IDLE"or view.Phase=="AIM")and ui and ui:captureAction()or false
	elseif action=="CaptureCancel"then return ui and ui:cancelCapture()or false
	elseif action=="SonarKey"then
		local sensor=ui and ui.Model:sonarPresentation(ui:now())
		return view.Phase=="IDLE"and view.SensorAvailable==true and sensor and sensor.Enabled and capture:Send("Sonar",{})or false
	elseif action=="Sonar"and view.SensorAvailable~=true then return false
	elseif view.Phase=="CHALLENGE"then
		-- No target/aim/gear/tether/sonar action may fall through into this
		-- accepted phase. A fresh hold uses the current exact challenge ID.
		if action=="PrimaryBegin"then return ui and ui:challengeIntent(true,source)or false
		elseif action=="Toggle"then return ui and ui:captureToggle()or false
		elseif action=="ChallengeHold"or action=="Cancel"then return capture:Send(action,extra)
		else return false end
	elseif action=="ChallengeHold"then return false
	elseif action=="DeployLure"then
		local state=flight and flight:getState()
		local t=Workspace:GetServerTimeNow()
		if not state or state.Phase~="Flight"or view.Phase~="IDLE"or view.SessionId~=state.ExpeditionId or view.ExpeditionId~=state.ExpeditionId
			or view.Saving==true or type(view.Hold)=="table"or type(extra)~="table"or type(extra.SpeciesId)~="string"
			or type(view.LureRecipes)~="table"or view.LureRecipes[extra.SpeciesId]~=true or extra.SpeciesId=="MIREMAW"
			or type(view.LureReadyAt)~="number"or view.LureReadyAt~=view.LureReadyAt or view.LureReadyAt<0 or view.LureReadyAt>t
			or(type(view.Lure)=="table"and (type(view.Lure.EndsAt)~="number"or view.Lure.EndsAt>t))then return false end
		for k in pairs(extra)do if k~="SpeciesId"then return false end end
		return capture:Send("DeployLure",{SpeciesId=extra.SpeciesId})
	elseif action=="Toggle"then return ui and ui:captureToggle()or false
	elseif action=="PrimaryBegin"then
		if ui and ui:tetherIntent("Pull",true,source)then return true end
		if ui and ui.Model:primary(ui:now()).Action=="Capture:Control"and ui:controlIntent(true,source)then return true end
		return ui and ui:primaryAction()or false
	elseif action=="EaseBegin"or action=="EaseEnd"then
		return ui and ui:tetherIntent("Ease",action=="EaseBegin",source)or false
	elseif action=="Slot1"or action=="Slot2"then return ui and ui:selectControlSlot(if action=="Slot1"then 1 else 2)or false
	elseif action=="SelectCenter"or action=="SelectPointer"or action=="SelectTouch"then
		local camera=Workspace.CurrentCamera;if not camera then return false end
		local p=if action=="SelectCenter"then camera.ViewportSize*.5 elseif action=="SelectTouch"and typeof(extra)=="Vector2"then extra else UIS:GetMouseLocation()
		local old=view.SelectedTarget
		local ok=capture:SelectAtScreenPoint(p,if action=="SelectTouch"then "CoreUI"else "Viewport")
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
	-- Nonzero actual manual reticle input takes visual focus away, just
	-- like orbit/zoom/yaw. Idle sticks do not retire explicit selection.
	if flight and type(x)=="number"and type(y)=="number"and type(depth)=="number"and math.abs(x)+math.abs(y)+math.abs(depth)>.003 then flight:_suppressSoftFocus()end
	return flight and flight:hasActiveCarrier()and capture and capture:AimDelta(x,y,depth)
end
-- Selecting a destination is local navigation guidance only. It never
-- writes avatar or vehicle pose and never implies a server teleport.
local function navigationState()
	if Workspace:GetAttribute("TT_V12WorldSessionId")~=sid or Workspace:GetAttribute("TT_SubmarineRuntimeReady")~=true or Workspace:GetAttribute("StormMenuActive")==true then return nil end
	return flight and flight:getState()
end
local function resolveWaypoint(state)
	if not manualRoute or not manualRoute.Navigation then return nil end
	if not Navigation.Observe(manualRoute.Navigation,state)then manualRoute=nil;return nil end
	local view=Navigation.Resolve(manualRoute.Navigation,state)
	if not view then
		-- A live destination may be temporarily unreachable at this depth;
		-- retain its pin but advertise no uncertified segment.
		local nav=manualRoute.Navigation
		return {Name=nav.Name,Position=nav.Position,Suspended=true,Unavailable=true,Pending=state.Phase=="Docked",Path={}}
	end
	view.Suspended=tutorialActive
	return view
end
local function setWaypoint(position,name)
	local state=navigationState()
	local nav,why=Navigation.New(state,position,name)
	if not nav then return false,why end
	local view,reason=Navigation.Resolve(nav,state)
	if not view then return false,reason end
	-- One local destination shared with manual Research/home navigation.
	-- An invalid tap never clears the previous valid destination.
	manualRoute={Name=nav.Name,Position=position,Navigation=nav};return true,nil
end
local function clearWaypoint()
	if manualRoute and manualRoute.Navigation then manualRoute=nil end
	return true
end
local function getWaypoint()return resolveWaypoint(navigationState())end
local function getNavigationState()
	local state=navigationState();local nav=Navigation.NavigationState(state,resolveWaypoint(state))
	if not nav then return nil end
	nav.Now=Workspace:GetServerTimeNow()
	nav.OwnerUserId=state.OwnerUserId
	if flight and flight:hasActiveCarrier()and capture then nav.Sonar=capture:GetSonarProjection()end
	local research=ui and ui.Model.Research
	local surveys=ui and JournalRules.surveys(ui.Model,research,nav.Now)
	if surveys and surveys.Live==true then
		nav.SurveySites={}
		for _,row in ipairs(surveys.Rows)do
			local site=research.SitesById[row.Id]
			if site then
				local projection=table.clone(site)
				projection.Completed=row.Completed
				projection.Available=site.Available==true and not row.Completed
				projection.Near=row.Status=="Scan"or row.Status=="Hold"
				table.insert(nav.SurveySites,projection)
			end
		end
	end
	nav.WorldEvent=ui and ui.Model.WorldEvent or nil
	nav.OwnPlotId=profile and profile.PlotId==state.DockId and profile.PlotId or state.DockId
	if state.Phase=="Docked"then
		-- Chart icon is the actual standing avatar, not the submarine's
		-- offshore parking marker. DockPosition remains the accepted berth
		-- used when choosing a pending underwater destination.
		local char=player.Character;local actor=char and char:FindFirstChild("HumanoidRootPart")
		local pose=actor and actor:IsA("BasePart")and actor.CFrame or nil
		nav.Position=pose and pose.Position or nil;nav.LookVector=pose and pose.LookVector or nil
		nav.Forward=nav.LookVector;nav.Heading=nil
		local f=nav.LookVector
		if f and f.X*f.X+f.Z*f.Z>1e-8 then nav.Heading=(math.deg(math.atan2(f.X,-f.Z))+360)%360 end
	end
	return nav
end
local function setRoute(name,position)
	local state=navigationState()
	if not state or state.Phase~="Docked"or typeof(position)~="Vector3"then return false end
	manualRoute={Name=name,Position=position,Ground=true,Generation=state.Generation,VehicleId=state.VehicleId,WorldSessionId=state.WorldSessionId};return true
end
-- Visiting is local guidance to an occupied public plot, never travel or
-- owner admission. Reconcile both independent public DTO and native model.
local function publicVisitPlot(id)
	if type(id)~="string"or not id:match("^Plot0[1-6]$")or not WorldConfig.GetPlot(id)then return nil,nil end
	local row=nil
	for _,dto in ipairs(plots)do if dto.PlotId==id then row=dto;break end end
	if not row or row.Occupied~=true or row.Loading==true or type(row.OwnerUserId)~="number"or row.OwnerUserId<=0 or type(row.Generation)~="number"or row.Generation<1 then return nil,nil end
	local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
	local folder=world and world:FindFirstChild("Plots")
	local plot=folder and folder:FindFirstChild(id)
	if not plot or not plot:IsA("Model")or plot:GetAttribute("PlotId")~=id or plot:GetAttribute("Occupied")~=true
		or plot:GetAttribute("OwnerUserId")~=row.OwnerUserId or plot:GetAttribute("PlotGeneration")~=row.Generation then return nil,nil end
	if profile and id==profile.PlotId and (row.OwnerUserId~=profile.OwnerUserId or row.Generation~=profile.Generation)then return nil,nil end
	return plot,row
end
local function visitEntrance(id,expected)
	local plot,row=publicVisitPlot(id)
	if not plot or (expected and (row.Generation~=expected.Generation or row.OwnerUserId~=expected.OwnerUserId))then return nil,nil end
	local markers=plot:FindFirstChild("Markers")
	local entrance=markers and markers:FindFirstChild("Entrance")
	if not entrance or not entrance:IsA("BasePart")or typeof(entrance.Position)~="Vector3"or entrance.Position.Magnitude>=math.huge or entrance.Position.Magnitude~=entrance.Position.Magnitude then return nil,nil end
	return entrance,row
end
local function visit(id)
	if type(id)~="string"or not WorldConfig.GetPlot(id)then return false,"PlotUnavailable" end
	local state=navigationState()
	if not state or not profile or state.OwnerUserId~=profile.OwnerUserId or state.DockId~=profile.PlotId or state.CrashRecoveryPending==true then return false,"RouteUnavailable"end
	if state.Phase=="Flight"or state.Phase=="Capture"then
		if id~=profile.PlotId then return false,"ReturnToHarbor"end
		local position=state.DockPosition
		if typeof(position)~="Vector3"then return false,"RouteUnavailable"end
		local ok,why=setWaypoint(position,"HOME DOCK")
		if not ok then return false,why or "RouteUnavailable"end
		if ui then ui:notify("Return to your dock","Steer toward the marked home berth. Slow down before docking.","info")end
		return true,nil
	end
	if state.Phase~="Docked"or state.DockBusy or profile.CrashRecovery then return false,"RouteUnavailable"end
	local entrance,row=visitEntrance(id,nil)
	if not entrance then return false,"PlotUnavailable"end
	if not setRoute(id,entrance.Position)then return false,"RouteUnavailable"end
	manualRoute.Visit={PlotId=id,Generation=row.Generation,OwnerUserId=row.OwnerUserId}
	if ui then ui:notify(if id==profile.PlotId then "Your aquarium"else "Visit aquarium","Walk to the marked plot entrance.","info")end
	return true,nil
end
local function merchantMarker(world,id)
	if not profile or not MerchantCatalog.IsMerchant(id)then return nil end
	return Context.MerchantMarker(world,id,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation)
end
local function livingRoot(char)
 local humanoid=char and char:FindFirstChildOfClass("Humanoid")
 if not char or not humanoid or humanoid.Health<=0 then return nil end
 return char:FindFirstChild("HumanoidRootPart")
end
local function openMerchant(id)
	local s=flight and flight:getState()
	if not profile or not s or s.Phase~="Docked"or s.DockBusy or not MerchantCatalog.IsMerchant(id)then return false end
	-- Refresh physical authority at the click boundary, even between context ticks.
	if MerchantCatalog.RequiresOwnPlot(id) then
		local root=livingRoot(player.Character)
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		if not root or not merchantMarker(world,id) then return false end
		local ctx=Context.Resolve(world,WorldConfig,root.Position,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation,not qa)
		if not ctx.OwnPlot or ctx.NearMerchantId~=id or ctx.NearMerchantUnavailableId==id then return false end
	end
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
	if not plot or plot:GetAttribute("OwnerUserId")~=profile.OwnerUserId or plot:GetAttribute("PlotGeneration")~=profile.Generation then return false end
	local markers=plot:FindFirstChild("Markers")
	local point=nil
	if kind=="Register"then point=markers and markers:FindFirstChild("Register")
	elseif kind=="Build"or kind=="BuildTerminal"then point=markers and markers:FindFirstChild("BuildTerminal")
	elseif kind=="Tank"then local tank=plot:FindFirstChild(id or "TankStarterA",true);point=tank and tank:FindFirstChild("Interact")end
	return point and setRoute(string.upper(kind),point.Position)or false
end
local function guideSite(id)
	local research=ui and ui.Model.Research
	local page=ui and JournalRules.surveys(ui.Model,research,Workspace:GetServerTimeNow())
	if not research or not page or page.Live~=true then return false,"SurveyUnavailable"end
	for _,view in ipairs(page.Rows)do
		local site=research.SitesById[view.Id]
		if view.Id==id and view.CanGuide==true and site then return setWaypoint(site.Position,site.Name)end
	end
	return false,"SurveyUnavailable"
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
	local pos,marker,ownerPlot
	if kind=="Board"then local m=world:FindFirstChild("BoardingPoint");marker=m;pos=m and m.Position
	elseif kind=="Move"then
		pos=state.Position+state.Pose.LookVector*20
		local frame=Config.getFrame(state.FrameId);local extent=WorldConfig.LevelHullExtent(frame)
		if not extent or not WorldConfig.CanTraverse(frame,state.Position,pos,extent)then local zone=WorldConfig.GetZone("SunlitShelf");local ref=zone and zone.ReferencePosition;pos=ref and Vector3.new(ref.X,ref.Y,ref.Z) end
		if not extent or typeof(pos)~="Vector3"or not WorldConfig.CanTraverse(frame,state.Position,pos,extent)then pos=nil end
	elseif kind=="Creature"then
		-- A tutorial arrow never leaks an exact unselected/occluded fish.
		-- Retain only the requested identity so a later deliberate visible
		-- selection can be guided. Until then, the generic tutorial text
		-- remains; no guessed bearing or raw registry position.
		if type(id)~="string"or #id==0 or #id>128 then return false end
		pos=capture and capture:GetGuideVisibleTarget(id)
		tutorialRoute={Name=if type(label)=="string"then label:sub(1,32)else "LOOK HERE",Position=pos,Kind=kind,Id=id}
		return true
	elseif kind=="Home"then pos=state.DockPosition
	elseif kind=="Merchant"or kind=="UtilityDealer"or kind=="OwnAquariumContractor"or kind=="BuildTerminal"then
		local mid=if kind=="Merchant"then id elseif kind=="UtilityDealer"then "UtilityDealer"else "AquariumContractor"
		local point=merchantMarker(world,mid);marker=point;pos=point and point.Position
	elseif kind=="Forge"then local m=world:FindFirstChild("ServicesPoint");pos=m and m.Position
	else
		local pf=world:FindFirstChild("Plots");local plot=profile and pf and pf:FindFirstChild(profile.PlotId)
		if not plot or plot:GetAttribute("OwnerUserId")~=profile.OwnerUserId or plot:GetAttribute("PlotGeneration")~=profile.Generation then return false end
		ownerPlot=plot
		local markers=plot:FindFirstChild("Markers");local point=nil
		if kind=="OwnAquarium"then point=markers and markers:FindFirstChild("Entrance")
		elseif kind=="Register"then point=markers and markers:FindFirstChild("Register")
		elseif kind=="BuildTerminal"then point=markers and markers:FindFirstChild("BuildTerminal")
		elseif kind=="Tank"then local t=plot:FindFirstChild(id or "TankStarterA",true);point=t and t:FindFirstChild("Interact")end
		marker=point;pos=point and point.Position
	end
	if typeof(pos)~="Vector3"then return false end
	local short=if type(label)=="string"then label:sub(1,32)else "GO HERE"
	tutorialRoute={Name=short,Position=pos,Kind=kind,Id=id,Marker=marker,OwnerPlot=ownerPlot,Generation=profile and profile.Generation}
	-- The trusted home destination also uses the real water gate if the
	-- tutorial asks a dual-certified frame to return across the boundary.
	if kind=="Home"then tutorialRoute.Navigation=Navigation.New(state,pos,short)end
	return true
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
-- Optional paid pass UI path. All price facts come from the local real
-- platform query, never client/server constants. No configured ID, no shop
-- quote or prompt, and Studio QA can never invoke the real native purchase.
local acceptedPass,earlyPass,passQuotes,quoteBusy,pendingPass=nil,nil,{},{},nil
local passSerial,lastNativePrompt=0,-math.huge
local validPassIds=Monetization.ValidateConfiguredIds(Monetization.ConfiguredIds)
local moneyPassId=Monetization.GetConfiguredId("DoubleMoney",validPassIds)
local localMarketplace=nil
local function passNow()return Workspace:GetServerTimeNow()end
local function passIdentity(dto)
 return type(dto)=="table"and player.Parent==Players and Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true
  and Workspace:GetAttribute("TT_V12WorldSessionId")==sid and dto.WorldSessionId==sid and dto.OwnerUserId==player:GetAttribute("TT_V12OwnerKey")
  and profile~=nil and dto.Generation==profile.Generation and dto.PlotId==profile.PlotId
end
local function passPanelUsable()
 local v=flight and flight:getState();local ctx=ui and ui.Model.Context
 return not qa and moneyPassId~=nil and ui~=nil and ui.Live and ui.Model.Panel=="Passes"and v~=nil and v.Phase=="Docked"
  and not v.DockBusy and not v.CrashRecoveryId and ctx~=nil and ctx.NearHarbor==true
end
local function currentOffer(key)
 if key~="DoubleMoney"or not passIdentity(acceptedPass)or not moneyPassId then return nil end
 local offer=acceptedPass.Offers and acceptedPass.Offers[key]
 if type(offer)~="table"or offer.Key~=key or offer.PassId~=moneyPassId or not Monetization.ValidPassId(offer.PassId)then return nil end
 return offer
end
local function eligibleOffer(key)
 local offer=currentOffer(key)
 if not offer or offer.Status~="NotOwned"or offer.CanPrompt~=true or offer.Checking==true or offer.TrialActive==true then return nil end
 return offer
end
local function clearPassPending(token)
 if token and pendingPass~=token then return false end
 local previous=pendingPass;pendingPass=nil
 if previous and ui and ui.setPassPending then ui:setPassPending(previous.Key,false)end
 return true
end
local function quoteIdentity(key,passId,quote)
 local d=acceptedPass
 return {WorldSessionId=sid,OwnerUserId=d.OwnerUserId,PlotId=d.PlotId,Generation=d.Generation,Key=key,PassId=passId,
  IsForSale=quote~=nil and quote.IsForSale==true,PriceInRobux=quote and quote.PriceInRobux or nil,CheckedAt=passNow()}
end
local function recordQuote(key,passId,quote)
 if not passIdentity(acceptedPass)then return end
 local dto=quoteIdentity(key,passId,quote);passQuotes[key]=dto
 if ui and ui.applyPassQuote then ui:applyPassQuote(dto)end
end
local function platformQuote(key,offer)
 if qa or not moneyPassId or not offer or offer.PassId~=moneyPassId then return nil end
 if not localMarketplace then local ok,value=pcall(function()return game:GetService("MarketplaceService")end);if not ok then return nil end;localMarketplace=value end
 local ok,info=pcall(function()return localMarketplace:GetProductInfoAsync(offer.PassId,Enum.InfoType.GamePass)end)
 if not ok then return nil end
 return Monetization.QuoteFromProductInfo(offer,info)
end
local function validQuote(key,offer)
 local q=passQuotes[key];local t=passNow()
 return q and passIdentity(q)and q.PassId==offer.PassId and q.IsForSale==true and type(q.PriceInRobux)=="number"and q.PriceInRobux>=1 and q.PriceInRobux%1==0
  and type(q.CheckedAt)=="number"and q.CheckedAt<=t and t-q.CheckedAt<=30 and q or nil
end
local function refreshPassQuote(key)
 if not passPanelUsable()then return false end
 local offer=eligibleOffer(key);if not offer then return false end
 if validQuote(key,offer)then return true end
 -- Keep a short failed-quote cooldown too; modal refresh/state snapshots
 -- cannot hammer Marketplace while a product is unavailable.
 local last=passQuotes[key];local t=passNow()
 if last and passIdentity(last)and last.PassId==offer.PassId and type(last.CheckedAt)=="number"and last.CheckedAt<=t and t-last.CheckedAt<=10 then return false end
 if quoteBusy[key]then return true end
 local token={PlotId=acceptedPass.PlotId,Generation=acceptedPass.Generation,PassId=offer.PassId};quoteBusy[key]=token
 task.spawn(function()
  local quote=platformQuote(key,offer)
  if quoteBusy[key]~=token then return end;quoteBusy[key]=nil
  local current=eligibleOffer(key)
  if not passPanelUsable()or not current or current.PassId~=token.PassId or acceptedPass.Generation~=token.Generation or acceptedPass.PlotId~=token.PlotId then return end
  recordQuote(key,current.PassId,quote)
 end)
 return true
end
local function requestPass(key)
 if not passPanelUsable()or pendingPass or passNow()-lastNativePrompt<8 then return false end
 local offer=eligibleOffer(key);if not offer then return false end
 local quote=validQuote(key,offer);if not quote then refreshPassQuote(key);return false end
 if passSerial>=2147483647 then return false end;passSerial+=1
 local token={WorldSessionId=sid,OwnerUserId=acceptedPass.OwnerUserId,PlotId=acceptedPass.PlotId,Generation=acceptedPass.Generation,
  Key=key,PassId=offer.PassId,Serial=passSerial,Price=quote.PriceInRobux,Until=passNow()+20}
 pendingPass=token;if ui.setPassPending then ui:setPassPending(key,true)end
 R.PassPromptRequest:FireServer({Generation=token.Generation,PlotId=token.PlotId,Key=key,Serial=token.Serial})
 task.delay(20,function()if pendingPass==token then clearPassPending(token)end end)
 return true
end
local resumePassPermit
local function applyPassState(dto)
 if type(dto)~="table"or dto.SchemaVersion~=1 or type(dto.Offers)~="table"or type(dto.Revision)~="number"or dto.Revision<0 or dto.Revision%1~=0 then return false end
 local count=0;for key in pairs(dto.Offers)do count+=1;if key~="DoubleMoney"or count>1 then return false end end
 local raw=dto.Offers.DoubleMoney
 if type(raw)~="table"or raw.Key~="DoubleMoney"then return false end
 -- A mismatched, unconfigured or QA product must not manufacture even a
 -- display offer. An explicit disabled state is always safe to clear UI.
 if raw.Status=="Disabled"then if raw.PassId~=nil or raw.CanPrompt==true then return false end
 elseif qa or not moneyPassId or raw.PassId~=moneyPassId or not Monetization.ValidPassId(raw.PassId)then return false end
 -- The owner profile can arrive first or second across different remotes.
 -- Hold at most one early, exact owner/world candidate until the accepted
 -- private plot identity is available; never treat it as entitlement.
 if not passIdentity(dto)then
  if profile==nil and type(dto)=="table"and dto.WorldSessionId==sid and dto.OwnerUserId==player:GetAttribute("TT_V12OwnerKey")and type(dto.Revision)=="number"then
   if not earlyPass or dto.Revision>earlyPass.Revision then earlyPass=dto end
  end
  return false
 end
 if not ui or not ui.applyPassState or not ui:applyPassState(dto)then return false end
 acceptedPass=dto
 local current=currentOffer("DoubleMoney")
 -- Live ownership changes revoke an outstanding click; ordinary Checking
 -- updates keep it pending while the exact server permit is being prepared.
 if pendingPass and (not passIdentity(pendingPass)or not current or current.PassId~=pendingPass.PassId or current.TrialActive==true
  or current.Status=="Owned"or current.Status=="Disabled"or current.Status=="Unavailable")then clearPassPending()end
 if not current or current.Status=="Owned"or current.Status=="Disabled"or current.Status=="Unavailable"or current.TrialActive==true then passQuotes.DoubleMoney=nil end
 if pendingPass and pendingPass.Permit and resumePassPermit then resumePassPermit(pendingPass)end
 if not pendingPass and passPanelUsable()and eligibleOffer("DoubleMoney")then refreshPassQuote("DoubleMoney")end
 return true
end
cancelPassWork=function()clearPassPending();acceptedPass=nil;earlyPass=nil;passQuotes={};quoteBusy={}end
local function applyPassPromptResult(dto)
 local token=pendingPass
 if not token or token.Permit or token.Authorizing or not passIdentity(dto)or not passIdentity(token)or dto.Serial~=token.Serial or dto.Key~=token.Key then return end
 if dto.Accepted~=true then clearPassPending(token);if passPanelUsable()then ui:notify("Pass unavailable","No purchase was opened.","info")end;return end
 local t=passNow();local expires=dto.ExpiresAt;local revision=dto.PassRevision
 if dto.PassId~=token.PassId or type(expires)~="number"or expires<=t or expires>t+8 or type(revision)~="number"or revision<1 or revision%1~=0 or t>token.Until or not passPanelUsable()then clearPassPending(token);return end
 token.Permit={ExpiresAt=expires,Revision=revision}
 task.delay(math.max(.01,expires-t),function()if pendingPass==token and passNow()>=expires then clearPassPending(token)end end)
 resumePassPermit(token)
end
resumePassPermit=function(token)
 if pendingPass~=token or not token.Permit or token.Authorizing then return end
 local expires=token.Permit.ExpiresAt
 if not passIdentity(token)or not passPanelUsable()or passNow()>=expires or passNow()>token.Until then clearPassPending(token);return end
 -- Different RemoteEvents may arrive in either order. Wait for the exact
 -- final server pass-state revision (one bounded permit, no new click or
 -- authority). A newer ineligible state invalidates it instead of prompting.
 if not acceptedPass or not passIdentity(acceptedPass)or acceptedPass.Revision<token.Permit.Revision then return end
 local offer=eligibleOffer(token.Key);if not offer or offer.PassId~=token.PassId then clearPassPending(token);return end
 token.Authorizing=true
 -- Re-read the actual regional price after the server permit. If it has
 -- changed, display it and require another deliberate click; never open a
 -- surprise-priced native prompt from an old CTA or a closed shop panel.
 task.spawn(function()
  local quote=platformQuote(token.Key,offer)
  if pendingPass~=token then return end
  local current=eligibleOffer(token.Key)
  if not passIdentity(token)or not passPanelUsable()or not current or current.PassId~=token.PassId or passNow()>=expires or passNow()>token.Until then clearPassPending(token);return end
  if not quote or quote.PriceInRobux~=token.Price then
   recordQuote(token.Key,token.PassId,quote);clearPassPending(token)
   ui:notify(if quote then "Price updated"else "Pass unavailable",if quote then "Review the new price and choose again."else "No purchase was opened.","info");return
  end
  recordQuote(token.Key,token.PassId,quote);clearPassPending(token)
  if not passIdentity(token)or not passPanelUsable()or passNow()>=expires or not eligibleOffer(token.Key)then return end
  lastNativePrompt=passNow()
  -- This is the only native prompt call, from a still-current explicit user
  -- click and permit. Platform confirmation remains entirely with the user.
  local ok=pcall(function()localMarketplace:PromptGamePassPurchase(player,token.PassId)end)
  if not ok and passPanelUsable()then ui:notify("Pass unavailable","No purchase was opened.","info")end
 end)
end
local actions={
	uiCue=function(key,gain)
		if key~="UI.PanelOpen" and key~="UI.PanelClose" and key~="UI.Select" then return false end
		return audio:PlayCue(key,nil,nil,math.clamp(tonumber(gain) or .55,0,1))
	end,
	invoke=function(action,value)return flight and flight:invoke(action,value)end,
	setHeldAxis=function(axis,value,source)return flight and flight:setHeldAxis(axis,value,source)end,
	setInputEnabled=function(enabled)if flight then flight:setInputEnabled(enabled)end end,
	setContext=function(ctx)if ctx~="InteractionModal"then rebindAction=nil;clearPassPending()end;if flight then flight:setContext(ctx)end end,
	capture=captureAction,onFirstExhibit=function(p,id)
   if exhibitView and exhibitView.Arrive then exhibitView:Arrive(p,id) end
  end,onUnloadReceipt=function(receipt)audio:OnUnloadReceipt(receipt)end,aimDelta=aim,useAbility=function()return flight and flight:invoke("UseAbility")end,owner=function(cmd)R.AquariumAction:FireServer(cmd)end,
	openMerchant=openMerchant,refreshPassQuote=refreshPassQuote,requestPass=requestPass,requestPlots=function()R.AquariumPlotsRequest:FireServer()end,visit=visit,guideStation=guideStation,guideSite=guideSite,guideTutorial=guideTutorial,clearTutorialGuide=clearTutorialGuide,setPreference=setPreference,
	setWaypoint=setWaypoint,clearWaypoint=clearWaypoint,getWaypoint=getWaypoint,getNavigationState=getNavigationState,
	captureBinding=function(action)
		if not flight or not flight:isBindingAction(action)or flight.Context~="InteractionModal"then return false end
		rebindAction=action;rebindToken+=1
		local token=rebindToken;task.delay(10,function()if rebindToken==token then rebindAction=nil end end)
		if ui then ui:notify("Press a key","Esc to cancel","info")end
		return true
	end,
	getFrameTemplate=function(id)local folder=Templates and Templates:FindFirstChild("Submarines");return HangarPreview.SelectTemplate(folder,id)end,
 getConstructionPieceTemplate=function(id,edition)
  if type(id)~='string'or #id>100 or type(edition)~='string'then return nil end
  local group=pg and pg:FindFirstChild("TT_ConstructionPreviews")
  local current=ui and ui.Model.Private or profile
  if not group or not current or group:GetAttribute("OwnerUserId")~=current.OwnerUserId or group:GetAttribute("Generation")~=current.Generation or group:GetAttribute("PlotId")~=current.PlotId then return nil end
  local template=group:FindFirstChild(id)
  if not template or not(template:IsA("Model")or template:IsA("BasePart"))or template:GetAttribute("TT_ConstructionPieceId")~=id or template:GetAttribute("TT_ConstructionCatalogVersion")~=edition or template:GetAttribute("TT_ConstructionPreviewVerified")~=true then return nil end
  return template
 end,
	attachHangarPreview=function(frameClone,frameId,ownerGear,slot)local folder=Templates and Templates:FindFirstChild("Modules");return HangarPreview.Attach(frameClone,frameId,ownerGear,function(id)return ModuleRig.SelectTemplate(folder,id)end,slot)end,
	getCreatureTemplate=function(id)local creature=CreatureCatalog.Get(id);local folder=Templates and Templates:FindFirstChild("Creatures");return folder and creature and folder:FindFirstChild(creature.Model or "")end,
	getPassIcon=function(key)
		if key~="PassDoubleMoney"then return nil end
		local folder=Templates and Templates:FindFirstChild("PassIcons")
		if not folder or not folder:IsA("Folder")then return nil end
		local holder=nil;for _,child in ipairs(folder:GetChildren())do if child.Name==key then if holder then return nil end;holder=child end end
		if not holder or not holder:IsA("ImageLabel")or holder:GetAttribute("TT_VerifiedPassIcon")~=true then return nil end
		local ref=holder.Image;if type(ref)~="string"or #ref>36 or not string.match(ref,"^rbxassetid://[1-9]%d*$")then return nil end
		return holder
	end,
	-- Optional imported collection card pictures. The exact canonical species,
	-- unique holder and explicit private import verification all have to match.
	-- No asset ID is manufactured and missing art remains a visible fallback.
	getCreatureImage=function(id)
		if not CreatureCatalog.Get(id)then return nil end
		local folder=Templates and Templates:FindFirstChild("CollectionPreviews")
		if not folder or not folder:IsA("Folder")then return nil end
		local holder=nil
		for _,child in ipairs(folder:GetChildren())do
			if child.Name==id then if holder then return nil end;holder=child end
		end
		if not holder or holder:GetAttribute("TT_VerifiedCollectionPreview")~=true then return nil end
		local image=if holder:IsA("ImageLabel")or holder:IsA("ImageButton")then holder.Image elseif holder:IsA("Decal")then holder.Texture else nil
		if type(image)~="string"or #image>36 or not string.match(image,"^rbxassetid://[1-9]%d*$")then return nil end
		return holder
	end,
}
flight=Controller.new({Player=player,World=Workspace,Remotes=R,Settings=settings,RuntimeCurrent=live,
	GuiService=Gui,CaptureAction=captureAction,AimDelta=aim,SoftFocusProvider=function(allowed)return capture and capture:GetVisibleFocus(allowed)end,ReleaseAction=function()if ui then ui:_releaseAll()end end,PrimaryAction=function()if ui then return ui:contextAction()end;return false end,
	MapAction=function()if ui then return ui:toggleMap()end;return false end,
	MapModalOpen=function()return ui~=nil and ui.Model.Panel=="Map"end,
	StateChanged=function(state)
        if manualRoute and manualRoute.Navigation and not Navigation.Observe(manualRoute.Navigation,state)then manualRoute=nil
        elseif manualRoute and manualRoute.Ground and (state.Phase~="Docked"or manualRoute.Generation~=state.Generation or manualRoute.VehicleId~=state.VehicleId or manualRoute.WorldSessionId~=state.WorldSessionId)then manualRoute=nil end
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
	GetVehicleRoot=function()return flight:getReadyRoot()end,
	GetCaptureMarkers=function(root,vehicleId,ownerUid)return rig and rig:GetCaptureMarkers(root,vehicleId,ownerUid)end,
	OnAcceptedSonar=function(root,actor,scanAt)return rig and rig:AcceptSonar(root,actor,scanAt)end,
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
		if view.SensorAvailable==true and view.ExpeditionId==state.ExpeditionId and scanFinite(scanAt) and scanAt>=0 and scanFinite(view.ServerTime)
			and scanNow-view.ServerTime>=-.2 and scanNow-view.ServerTime<=.70 and scanNow-scanAt>=-.1 and scanNow-scanAt<=.80
			and (lastSonarAt==nil or scanAt>lastSonarAt) and typeof(origin)=="Vector3" and scanFinite(origin.X) and scanFinite(origin.Y) and scanFinite(origin.Z)
			and scanFinite(range) and range>=30 and range<=150 then
			lastSonarAt=scanAt
			audio:PlayCue("Sonar.Ping",origin,"SonarPrimary:"..view.SessionId..":"..tostring(scanAt),.88)
		end
		local target=view.Target
		flight:setCaptureTarget(target and (target.AnchorPoint or target.Position));flight:setCapturePresentation(view)
	end})
-- Private local dynamic-image smoke is separately explicit and Studio-only.
-- A real verified imported static atlas can work without this flag. No
-- security setting/asset ID/upload is created by the client.
local allowHudRasterQA=false
if qa then local ok,enabled=pcall(function()return script:GetAttribute("TT_AllowLocalHudRasterQA")end);allowHudRasterQA=ok and enabled==true end
ui=UI.new({Player=player,OwnerUserId=player:GetAttribute("TT_V12OwnerKey"),World=Workspace,WorldConfig=WorldConfig,Actions=actions,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Templates=Templates,Settings=settings,AllowLocalHudRasterQA=allowHudRasterQA})
ui:setSession(sid);ui:start()
-- Native preview replication can arrive after the owner DTO. Refresh a
-- still-open contractor panel only once per accepted preview batch, never
-- auto-buy or open a panel. The default old game has no such folder.
local function constructionPreviewChanged()
 if previewDirty or not ui or ui.Model.Panel~="Build"then return end
 previewDirty=true;task.defer(function()
  previewDirty=false
  local current=ui and ui.Model.Private
  if live()and ui.Model.Panel=="Build"and current and current.Aquarium and current.Aquarium.ConstructionView then ui:refreshModal()end
 end)
end
local function watchConstructionPreviews()
 local f=pg:FindFirstChild("TT_ConstructionPreviews")
 if f==previewFolder then return end
 if previewAdded then previewAdded:Disconnect();previewAdded=nil end;if previewRemoved then previewRemoved:Disconnect();previewRemoved=nil end
 previewFolder=f
 if f and f:IsA("Folder")then previewAdded=f.ChildAdded:Connect(constructionPreviewChanged);previewRemoved=f.ChildRemoved:Connect(constructionPreviewChanged)end
 constructionPreviewChanged()
end
pcall(function()connect(pg.ChildAdded,function(child)if child.Name=="TT_ConstructionPreviews"then watchConstructionPreviews()end end);connect(pg.ChildRemoved,function(child)if child==previewFolder then watchConstructionPreviews()end end);watchConstructionPreviews()end)
local function syncAcceptedProfile()
    local state=ui.Model.Private
    if not state then return end
    local prior=profile;profile=state
    if audio.OnSurveyChange then audio:OnSurveyChange(prior,state) end
    if prior and (prior.Generation~=state.Generation or prior.PlotId~=state.PlotId)then
        acceptedPass=nil;passQuotes={};quoteBusy={};clearPassPending();if ui.Model.Panel=="Passes"then ui:open(nil,false)end
    end
    if earlyPass then local dto=earlyPass;earlyPass=nil;if passIdentity(dto)then applyPassState(dto)end end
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
connect(R.AquariumUnloadResult.OnClientEvent,function(receipt)
	-- Actual dock/profile/receipt events can arrive in either order.
	-- Controller promotes once from the exact accepted scope; only that
	-- promotion calls the original audio hook. No receipt-only trust.
	if ui then ui:applyUnloadReceipt(receipt)end
end)
connect(R.PassState.OnClientEvent,applyPassState)
connect(R.PassPromptResult.OnClientEvent,applyPassPromptResult)
connect(R.MerchantState.OnClientEvent,function(dto)
	if ui and ui.applyMerchantState then ui:applyMerchantState(dto)end
end)
connect(R.AquariumPlotsState.OnClientEvent,function(rows)
	if ui:applyPublicPlots(rows)then plots=ui.Model.PublicPlots end
end)
connect(R.ResearchState.OnClientEvent,function(doc)if ui.applyResearch then ui:applyResearch(doc)end end)
connect(R.WorldEventState.OnClientEvent,function(doc)eventVisual:ApplySnapshot(doc,sid);if ui.applyWorldEvent then ui:applyWorldEvent(doc)end end)
rig=RigController.new(Workspace,Run);rig.ReducedMotion=settings.ReducedMotion==true
flight:start()
R.AquariumPlotsRequest:FireServer()
-- A single physical plot visitor/route indicator. Read-only local targets,
-- no fabricated server position or public profile access.
routePart=Instance.new("Part");routePart.Name="TT_V12LocalRoute";routePart.Size=Vector3.one
routePart.Anchored=true;routePart.CanCollide=false;routePart.CanTouch=false;routePart.CanQuery=false
routePart.Transparency=1;routePart.Parent=Workspace
local bb=Instance.new("BillboardGui");bb.Name="RouteMarker";bb.Size=UDim2.fromOffset(156,68);bb.AlwaysOnTop=true;bb.Enabled=false;bb.Parent=routePart
local arrow=Instance.new("TextLabel");arrow.Size=UDim2.fromScale(1,.60);arrow.BackgroundTransparency=1;arrow.Text="▼";arrow.TextColor3=Color3.fromRGB(255,220,86);arrow.TextStrokeTransparency=.2;arrow.TextScaled=true;arrow.Font=Enum.Font.GothamBlack;arrow.Parent=bb
local label=Instance.new("TextLabel");label.Position=UDim2.fromScale(0,.60);label.Size=UDim2.fromScale(1,.40);label.BackgroundColor3=Color3.fromRGB(12,50,65);label.BackgroundTransparency=.12
label.TextColor3=Color3.fromRGB(245,252,237);label.Font=Enum.Font.GothamBold;label.TextSize=15;label.TextScaled=true;label.Parent=bb
guideGui=Instance.new("ScreenGui");guideGui.Name="TT_V12RouteEdge";guideGui.IgnoreGuiInset=true;guideGui.ResetOnSpawn=false;guideGui.DisplayOrder=27;guideGui.Parent=pg
local edge=Instance.new("TextLabel");edge.AnchorPoint=Vector2.new(.5,.5);edge.Size=UDim2.fromOffset(48,48);edge.BackgroundTransparency=1;edge.Text="▶";edge.TextScaled=true;edge.TextColor3=Color3.fromRGB(255,220,86);edge.TextStrokeTransparency=.15;edge.Font=Enum.Font.GothamBlack;edge.Visible=false;edge.Parent=guideGui
local edgeText=Instance.new("TextLabel");edgeText.AnchorPoint=Vector2.new(.5,.5);edgeText.Size=UDim2.fromOffset(148,24);edgeText.BackgroundColor3=Color3.fromRGB(12,50,65);edgeText.BackgroundTransparency=.1;edgeText.TextColor3=Color3.fromRGB(245,252,237);edgeText.Font=Enum.Font.GothamBold;edgeText.TextSize=15;edgeText.TextScaled=true;edgeText.Visible=false;edgeText.Parent=guideGui
local timer=0;local viewed,lastContext=nil,nil
local ready=false;local nextProfileRequest=Workspace:GetServerTimeNow()+1.5;local profileRetries=0
local function updateReady()
	if not live()then
		-- A new world/admission cannot inherit an old local Ready owner.
		if ready then pg:SetAttribute("TT_SubmarineClientReady",false);ready=false end;return
	end
	local state=flight:getState()
	local ownerMatch=state and profile and state.WorldSessionId==sid and state.OwnerUserId==uid
		and profile.OwnerUserId==uid and profile.PlotId==state.DockId
	local value=ownerMatch==true and flight:getReadyRoot()~=nil
	if value~=ready then ready=value;pg:SetAttribute("TT_SubmarineClientReady",ready)end
	if not ownerMatch and profileRetries<20 and Workspace:GetServerTimeNow()>=nextProfileRequest then
		profileRetries+=1;nextProfileRequest=Workspace:GetServerTimeNow()+1.5
		R.AquariumPlotsRequest:FireServer()
	end
end
connect(Run.Heartbeat,function(dt)
	timer+=dt;if timer<.25 then return end;timer=0
	if stopped then return end;updateReady()
	local s=flight:getState();local char=player.Character
	local root=livingRoot(char)
	local ctx: {[string]: boolean | string | number}={}
	if s and s.Phase=="Docked"and root and profile then
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		ctx=Context.Resolve(world,WorldConfig,root.Position,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation,not qa)
		ctx.ContractorMissing=merchantMarker(world,"AquariumContractor")==nil
		local _,nearest=publicVisitPlot(ctx.ViewedPlotId)
		local key=nearest and nearest.PlotId..":"..tostring(nearest.Generation)..":"..tostring(nearest.Revision)..":"..tostring(nearest.Occupied)..":"..tostring(nearest.OwnerUserId)..":"..tostring(nearest.Loading)
		if key~=viewed then viewed=key;ui:setViewedPlot(nearest)end
	elseif viewed~=nil then viewed=nil;ui:setViewedPlot(nil)end
	ctx.ActorUnavailable=root==nil
	local key=tostring(ctx.ActorUnavailable)..":"..tostring(ctx.ContractorMissing)..":"..tostring(ctx.NearDock)..":"..tostring(ctx.NearForge)..":"..tostring(ctx.NearHarbor)..":"..tostring(ctx.NearBuild)..":"..tostring(ctx.NearRegister)..":"..tostring(ctx.NearTankId)..":"..tostring(ctx.NearSocketId)..":"..tostring(ctx.NearExpansionRoomId)..":"..tostring(ctx.NearExpansionTankId)..":"..tostring(ctx.OwnPlot)..":"..tostring(ctx.NearMerchantId)..":"..tostring(ctx.NearMerchantUnavailableId)
	if key~=lastContext then lastContext=key;ui:setContext(ctx)end
	local chat=ui.Conversation
	if chat then
		chat.Rig=nil
		if profile and ctx.NearMerchantId==chat.Id then
			local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
			local marker=merchantMarker(world,chat.Id)
			if Context.MerchantAvatarReady(marker,chat.Id) then
				local parent=if MerchantCatalog.RequiresOwnPlot(chat.Id) then marker.Parent.Parent else marker.Parent
				chat.Rig=parent:FindFirstChild("MerchantAvatar_"..chat.Id)
			end
		end
	end

	-- Suppress the manual route during tutorial; preserve its chosen pin.
	-- A chart/modal owns the screen until closed, with no duplicate marker
	-- over a purchase, map, or tutorial control panel.
	local mapView=resolveWaypoint(navigationState())
	if manualRoute and manualRoute.Visit then
		local visitScope=manualRoute.Visit
		local entrance=visitEntrance(visitScope.PlotId,visitScope)
		if not entrance or not s or s.Phase~="Docked"or s.DockBusy or s.CrashRecoveryPending==true then manualRoute=nil
		else manualRoute.Position=entrance.Position end
	end
	local route=if tutorialActive then tutorialRoute else manualRoute
	local routeView=if tutorialActive and route and route.Navigation then Navigation.Resolve(route.Navigation,s)elseif not tutorialActive then mapView else nil
	if route and route.Navigation and (not routeView or routeView.Pending or routeView.Suspended)then route=nil end
	if ui and ui.Model.Panel then route=nil end
	if s and (s.Phase=="Flight"or s.Phase=="Capture")and not flight:getReadyRoot()then route=nil end
	if not s or (s.Phase~="Flight"and s.Phase~="Capture"and s.Phase~="Docked")or s.CrashRecoveryPending==true or Workspace:GetAttribute("TT_V12WorldSessionId")~=sid or Workspace:GetAttribute("TT_SubmarineRuntimeReady")~=true then route=nil end
	local camera=Workspace.CurrentCamera
	if route and route.Marker then
		local plot=route.OwnerPlot
		if not route.Marker:IsDescendantOf(Workspace) or not profile or profile.Generation~=route.Generation
			or (plot and (plot.Name~=profile.PlotId or plot:GetAttribute("OwnerUserId")~=profile.OwnerUserId
				or plot:GetAttribute("PlotGeneration")~=profile.Generation or not route.Marker:IsDescendantOf(plot))) then
			clearTutorialGuide(true)
			if ui then ui.TutorialRouteKey=nil end
			route=nil
		else
			route.Position=route.Marker.Position
		end
	end
	if route and route.Kind=="Creature"then
		local position=capture:GetGuideVisibleTarget(route.Id)
		route.Position=position
		if typeof(position)~="Vector3"then route=nil end
	end
	local target=route and (routeView and routeView.Next or route.Position)
	local pos=if s and s.Phase~="Docked"then s.Position else root and root.Position
	if typeof(target)=="Vector3"and typeof(pos)=="Vector3"and camera then
		local dist=(target-pos).Magnitude
		routePart.Position=target+Vector3.new(0,if s and s.Phase~="Docked"then 0 else 3,0)
		local v,onScreen=camera:WorldToViewportPoint(routePart.Position)
		local visible=dist>3 and Workspace:GetAttribute("StormMenuActive")~=true
		bb.Enabled=visible and onScreen and v.Z>0
		local title=if routeView then string.format("%s · %d studs",routeView.NextName:sub(1,18),math.floor(dist+.5))else route.Name
		label.Text=title
		edge.Visible=visible and not bb.Enabled;edgeText.Visible=edge.Visible;edgeText.Text=title
		if edge.Visible then
			local size=camera.ViewportSize;local center=size*.5
			if size.X<180 or size.Y<140 then edge.Visible=false;edgeText.Visible=false;return end
			local d=Vector2.new(v.X-center.X,v.Y-center.Y);if v.Z<0 then d=-d end
			if d.Magnitude<.1 then d=Vector2.new(0,-1)end
			local unit=d.Unit;local mx,my=math.min(76,center.X*.75),math.min(80,center.Y*.75)
			local limit=math.min((center.X-mx)/math.max(math.abs(unit.X),.001),(center.Y-my)/math.max(math.abs(unit.Y),.001))
			local p=center+unit*math.max(1,limit)
			edge.Position=UDim2.fromOffset(p.X,p.Y);edge.Rotation=math.deg(math.atan2(unit.Y,unit.X))
			edgeText.Position=UDim2.fromOffset(math.clamp(p.X,mx,size.X-mx),math.clamp(p.Y+34,20,size.Y-20))
		end
	else bb.Enabled=false;edge.Visible=false;edgeText.Visible=false end
end)
updateReady()
end
local ok,why=xpcall(initialize,debug.traceback)
if not ok then
	if cleanup then cleanup()end
	if not stopped then pg:SetAttribute("TT_SubmarineClientError","ClientInitializationFailed");warn("V1.2 local startup failed: "..tostring(why))end
end
