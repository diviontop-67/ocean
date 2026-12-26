--!nonstrict
-- One V1.2 presentation owner; no legacy sailing updates, no local physics.
local Workspace=game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"then return end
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
for _,name in ipairs({"SubInput","SubRelease","SubAction","SubState","SubResult","SubCaptureRequest","SubCaptureState","SubCaptureResult","AquariumAction","AquariumOwnerState","AquariumOwnerResult","AquariumPlotsRequest","AquariumPlotsState"})do
	R[name]=remotes:WaitForChild(name)
end
local Templates=namespace:FindFirstChild("Templates")
local WorldConfig=mod("OverhaulWorldShared","WorldConfig")
local Config=mod("SubmarineShared","SubmarineConfig")
local Context=mod("SubmarineShared","SubmarineInteractionContext")
local Controller=mod("SubmarineShared","SubmarineClientController")
local Capture=mod("SubcaptureShared","SubCaptureClient")
local UI=mod("OverhaulUI","OverhaulUIController")
local Catalog=mod("AquariumShared","AquariumCatalog")
local flight,capture,ui
local plots,profile,destination={},nil,nil
local connections={}
local function connect(signal,fn)connections[#connections+1]=signal:Connect(fn)end
local settings={Sensitivity=1,RollFollow=false,ReducedMotion=false}
local function captureAction(action,extra)
	if not capture then return false end
	local view=capture:GetView()
	if action=="Toggle"then
		if view.Phase=="AIM"then return capture:Send("Cancel")end
		if view.Phase=="IDLE"and view.CanEnter then return capture:Send("Enter")end
		return false
	elseif action=="Primary"then
		if view.Phase=="AIM"then return capture:Send("Grab")elseif view.Phase=="IDLE"and view.CanEnter then return capture:Send("Enter")end
		return false
	elseif action=="SelectCenter"or action=="SelectPointer"then
		local camera=Workspace.CurrentCamera;if not camera then return false end
		local p=if action=="SelectCenter"then camera.ViewportSize*.5 else UIS:GetMouseLocation()
		return capture:SelectAtScreenPoint(p)
	elseif action=="Ability"then
		-- No claim of a fitted ability until its actual server authority is connected.
		return false
	end
	return capture:Send(action,extra)
end
local function aim(x,y,depth)
	return capture and capture:AimDelta(x,y,depth)
end
-- Selecting a destination is local navigation guidance only. It never
-- writes avatar or vehicle pose and never implies a server teleport.
local function visit(id)
	if not WorldConfig.GetPlot(id)then return false end
	destination=id
	local s=flight and flight:getState()
	if s and s.Phase~="Docked"then
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		local folder=world and world:FindFirstChild(if s.WaterType=="Saltwater" and s.FrameId=="MANTA-02"then "SaltLaunches"else "Launches")
		local marker=folder and folder:FindFirstChild(s.DockId)
		if marker then player:SetAttribute("TT_V12LocalRouteTarget",marker.Position)end
		if ui then ui:notify("Return to your dock","Steer to the highlighted home berth. Slow down before docking.","info")end
	else
		local plot=WorldConfig.GetPlot(id)
		player:SetAttribute("TT_V12LocalRouteTarget",plot.Position)
		if ui then ui:notify("Visit aquarium","Walk to the highlighted plot entrance.","info")end
	end
	return true
end
local actions={
	invoke=function(action,value)return flight and flight:invoke(action,value)end,
	setHeldAxis=function(axis,value,source)return flight and flight:setHeldAxis(axis,value,source)end,
	setInputEnabled=function(enabled)if flight then flight:setInputEnabled(enabled)end end,
	setContext=function(ctx)if flight then flight:setContext(ctx)end end,
	capture=captureAction,aimDelta=aim,owner=function(cmd)R.AquariumAction:FireServer(cmd)end,
	requestPlots=function()R.AquariumPlotsRequest:FireServer()end,visit=visit,
	getFrameTemplate=function(id)local folder=Templates and Templates:FindFirstChild("Submarines");return folder and folder:FindFirstChild(id)end,
}
flight=Controller.new({Player=player,World=Workspace,Remotes=R,Settings=settings,
	CaptureAction=captureAction,AimDelta=aim,PrimaryAction=function()if ui then return ui:contextAction()end;return false end,
	StateChanged=function(state)
		if ui then ui:applyVehicle(state)end
	end,
	ResultChanged=function(result)
		if ui and result.Ok~=true then ui:notify("Submarine",tostring(result.Reason),"info")end
	end})
capture=Capture.new({RequestRemote=R.SubCaptureRequest,StateRemote=R.SubCaptureState,ResultRemote=R.SubCaptureResult,
	Templates=Templates and Templates:FindFirstChild("Creatures"),VehicleState=function()return flight:getState()end,
	OnState=function(view)
		local target=view.Target
		flight:setCaptureTarget(target and (target.AnchorPoint or target.Position))
		if ui then ui:applyCapture(view)end
	end})
ui=UI.new({Player=player,OwnerUserId=player:GetAttribute("TT_V12OwnerKey"),World=Workspace,Actions=actions,Catalog=Catalog,Frames=Config.Frames,Templates=Templates,Settings=settings})
ui:setSession(sid);ui:start()
connect(R.AquariumOwnerState.OnClientEvent,function(state)
	if type(state)=="table"and state.OwnerUserId==player:GetAttribute("TT_V12OwnerKey")then
		profile=state;ui:applyProfile(state)
	end
end)
connect(R.AquariumOwnerResult.OnClientEvent,function(ack)ui:applyOwnerReceipt(ack)end)
connect(R.AquariumPlotsState.OnClientEvent,function(rows)
	if type(rows)=="table"then plots=rows;ui:applyPublicPlots(rows)end
end)
flight:start()
R.AquariumPlotsRequest:FireServer()
-- A single physical plot visitor/route indicator. Read-only local targets,
-- no fabricated server position or public profile access.
local routePart=Instance.new("Part");routePart.Name="TT_V12LocalRoute";routePart.Size=Vector3.one
routePart.Anchored=true;routePart.CanCollide=false;routePart.CanTouch=false;routePart.CanQuery=false
routePart.Transparency=1;routePart.Parent=Workspace
local bb=Instance.new("BillboardGui");bb.Name="RouteMarker";bb.Size=UDim2.fromOffset(140,32);bb.AlwaysOnTop=true;bb.Enabled=false;bb.Parent=routePart
local label=Instance.new("TextLabel");label.Size=UDim2.fromScale(1,1);label.BackgroundColor3=Color3.fromRGB(12,50,65);label.BackgroundTransparency=.12
label.TextColor3=Color3.fromRGB(230,252,237);label.Font=Enum.Font.GothamBold;label.TextSize=13;label.Parent=bb
local timer=0;local viewed,lastContext=nil,nil
connect(Run.Heartbeat,function(dt)
	timer+=dt;if timer<.25 then return end;timer=0
	local s=flight:getState();local char=player.Character
	local root=char and char:FindFirstChild("HumanoidRootPart")
	local ctx={}
	if s and s.Phase=="Docked"and root and profile then
		local world=Workspace:FindFirstChild(WorldConfig.WorldModelName)
		ctx=Context.Resolve(world,WorldConfig,root.Position,player:GetAttribute("TT_V12OwnerKey"),profile.PlotId,profile.Generation)
		local nearest=nil
		for _,dto in ipairs(plots)do if dto.PlotId==ctx.ViewedPlotId then nearest=dto;break end end
		local key=nearest and nearest.PlotId..":"..tostring(nearest.Generation)..":"..tostring(nearest.Revision)
		if key~=viewed then viewed=key;ui:setViewedPlot(nearest)end
	elseif viewed~=nil then viewed=nil;ui:setViewedPlot(nil)end
	local key=tostring(ctx.NearDock)..":"..tostring(ctx.NearForge)..":"..tostring(ctx.NearBuild)..":"..tostring(ctx.NearRegister)..":"..tostring(ctx.NearTankId)..":"..tostring(ctx.NearSocketId)..":"..tostring(ctx.OwnPlot)
	if key~=lastContext then lastContext=key;ui:setContext(ctx)end

	local target=player:GetAttribute("TT_V12LocalRouteTarget")
	local pos=if s and s.Phase~="Docked"then s.Position else root and root.Position
	if destination and typeof(target)=="Vector3"and typeof(pos)=="Vector3"then
		local dist=(target-pos).Magnitude;routePart.Position=target+Vector3.new(0,if s and s.Phase~="Docked"then 0 else 4,0)
		bb.Enabled=dist>5;label.Text=string.format("%s • %d studs",if s and s.Phase~="Docked"then "HOME DOCK"else destination,math.floor(dist+.5))
	else bb.Enabled=false end
end)
local pg=player:WaitForChild("PlayerGui");pg:SetAttribute("TT_SubmarineClientReady",true)
script.Destroying:Connect(function()
	for _,c in ipairs(connections)do c:Disconnect()end
	flight:destroy();capture:Destroy();ui:destroy();routePart:Destroy()
	pg:SetAttribute("TT_SubmarineClientReady",nil)
end)
