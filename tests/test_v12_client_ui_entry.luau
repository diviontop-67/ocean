-- Execute the actual deployed LocalScript, accepted input controller, shared
-- world/catalog/context and actual UI controller/reducer/views. Engine and
-- long-running art/audio components are explicit doubles; this is not Studio.
-- Exact deployment manifest is used for module resolution, so an absent or
-- mis-mapped dependency fails instead of falling back to a relative require.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local NativeRequire=require
local DeviceRules=NativeRequire('../src/subcapture/CaptureRules')
local Vector2,Vector3,CFrame,UDim,UDim2,Color3=rb.Vector2,rb.Vector3,rb.CFrame,rb.UDim,rb.UDim2,rb.Color3
local Enum=rb.Enum
local checks=0
local function check(value,why)checks+=1;assert(value,why or 'check '..checks)end
local function signal()
 local s={Handlers={}}
 function s:Connect(fn)local entry={Fn=fn,Live=true};table.insert(self.Handlers,entry);return {Disconnect=function()entry.Live=false end}end
 function s:Once(fn)local c;c=self:Connect(function(...)c:Disconnect();fn(...)end);return c end
 function s:Fire(...)for _,entry in ipairs(table.clone(self.Handlers))do if entry.Live then entry.Fn(...)end end end
 function s:Count()local n=0;for _,e in ipairs(self.Handlers)do if e.Live then n+=1 end end;return n end
 return s
end
local classes={RemoteEvent={BaseRemoteEvent=true},UnreliableRemoteEvent={BaseRemoteEvent=true},Frame={GuiObject=true},ImageLabel={GuiObject=true},TextLabel={GuiObject=true},TextButton={GuiObject=true,GuiButton=true},TextBox={GuiObject=true},ScrollingFrame={GuiObject=true},ViewportFrame={GuiObject=true},CanvasGroup={GuiObject=true},Model={PVInstance=true},Part={PVInstance=true,BasePart=true},MeshPart={PVInstance=true,BasePart=true}}
local signals={InputBegan=true,InputEnded=true,InputChanged=true,Activated=true,SelectionGained=true,SelectionLost=true,MouseEnter=true,MouseLeave=true,Changed=true,Destroying=true,ChildAdded=true,ChildRemoved=true,AncestryChanged=true}
local function fixture(mode,allowed,place,universe,dimensions,passFixture,startup)
 local size=dimensions or (if mode=='Touch' then Vector2.new(390,844)else Vector2.new(1366,768))
 local methods={};local mt={}
 function methods:IsA(c)return self.ClassName==c or (classes[self.ClassName] and classes[self.ClassName][c])==true end
 function methods:GetChildren()return table.clone(self._children)end
 function methods:GetDescendants()local a={};local function rec(n)for _,c in ipairs(n._children)do table.insert(a,c);rec(c)end end;rec(self);return a end
 function methods:FindFirstChild(n,recursive)for _,x in ipairs(if recursive then self:GetDescendants()else self._children)do if x.Name==n then return x end end end
 function methods:FindFirstChildOfClass(c)for _,x in ipairs(self._children)do if x.ClassName==c then return x end end end
 function methods:IsDescendantOf(o)local p=self.Parent;while p do if p==o then return true end;p=p.Parent end;return false end
 function methods:GetPropertyChangedSignal(k)local name='prop:'..k;if not self._signals[name]then self._signals[name]=signal()end;return self._signals[name]end
 function methods:GetAttribute(k)return self._attributes[k]end
 function methods:SetAttribute(k,v)self._attributes[k]=v end
 function methods:GetAttributeChangedSignal(k)return self:GetPropertyChangedSignal('attr:'..k)end
 function methods:WaitForChild(n)return assert(self:FindFirstChild(n),'deployed missing '..self.Name..'.'..n)end
 function methods:Destroy()self.Destroying:Fire();for _,x in ipairs(table.clone(self._children))do x:Destroy()end;self.Parent=nil end
 function methods:ClearAllChildren()for _,x in ipairs(self:GetChildren())do x:Destroy()end end
 function methods:Clone()local c=setmetatable({_children={},_attributes=table.clone(self._attributes),_props=table.clone(self._props),_signals={}},mt);c._props.Parent=nil;for _,d in ipairs(self._children)do d:Clone().Parent=c end;return c end
 function methods:GetBoundingBox()return CFrame.new(),Vector3.new(6.5,6,12)end
 function methods:GetPivot()return CFrame.new()end
 function methods:PivotTo()end
 mt.__index=function(self,key)
  if methods[key]then return methods[key]end
  if key=='AbsoluteSize'then return self._props._AbsoluteSize or size-Vector2.new(8,48)end
  if key=='AbsolutePosition'then return self._props._AbsolutePosition or Vector2.zero end
  if signals[key]then self._signals[key]=self._signals[key]or signal();return self._signals[key]end
  if self._props[key]~=nil then return self._props[key]end
  return self:FindFirstChild(key)
 end
 mt.__newindex=function(self,key,value)
  if key=='Parent'then local old=self._props.Parent;if old then local i=table.find(old._children,self);if i then table.remove(old._children,i)end end;if value then table.insert(value._children,self)end end
  self._props[key]=value
  -- Native BasePart CFrame and Position are coupled; GUI Position remains UDim2.
  if self:IsA('BasePart')and key=='Position'and typeof(value)=='Vector3' then local old=self._props.CFrame;self._props.CFrame=if typeof(old)=='CFrame'then CFrame.new(value)*(old-old.Position)else CFrame.new(value)
  elseif self:IsA('BasePart')and key=='CFrame'and typeof(value)=='CFrame'then self._props.Position=value.Position end
 end
 local function instance(c)
  return setmetatable({_children={},_attributes={},_signals={},_props={ClassName=c,Name=c,Visible=true,Enabled=true,Size=UDim2.fromOffset(100,100),Position=UDim2.new(),AnchorPoint=Vector2.zero,Rotation=0,BackgroundColor3=Color3.fromRGB(255,255,255),BackgroundTransparency=0,ZIndex=1,LayoutOrder=0,CanvasPosition=Vector2.zero}},mt)
 end
 local function add(parent,class,name)local o=instance(class);o.Name=name;o.Parent=parent;return o end
 local world=instance('Workspace');world:SetAttribute('TT_GameplayExperience',if allowed then 'SubmarineV12'else 'Legacy');world:SetAttribute('TT_SubmarineRuntimeReady',true);world:SetAttribute('TT_SubmarineQA',passFixture~=true);world:SetAttribute('TT_V12WorldSessionId','ui-entry-world')
 local now=1000;function world:GetServerTimeNow()return now end
 local cam={ViewportSize=size,CFrame=CFrame.new(10,10,200)};function cam:WorldToViewportPoint(pos)return Vector3.new(size.X/2,size.Y/2,10),true end
 world.CurrentCamera=cam
 local players=instance('Players');local player=add(players,'Player','TestPlayer');players.LocalPlayer=player;player.UserId=7;player:SetAttribute('TT_V12OwnerKey',7);player:SetAttribute('VoyageMode','Game');player.CharacterRemoving=signal()
 local pg=add(player,'PlayerGui','PlayerGui');pg.ScreenOrientation=Enum.ScreenOrientation.Sensor;pg.CurrentScreenOrientation=if mode=='Touch' then Enum.ScreenOrientation.Portrait else Enum.ScreenOrientation.LandscapeLeft;local char=add(world,'Model','Character');player.Character=char
 local humanoid=add(char,'Humanoid','Humanoid');humanoid.Health=100
 local hrp=add(char,'Part','HumanoidRootPart');hrp.Position=Vector3.new(0,6.5,0);hrp.CFrame=CFrame.new(hrp.Position)
 local input={InputEnded=signal(),InputChanged=signal(),InputBegan=signal(),LastInputTypeChanged=signal(),WindowFocusReleased=signal(),WindowFocused=signal(),TextBoxFocused=signal(),TouchEnabled=mode=='Touch',KeyboardEnabled=mode=='Keyboard',GamepadEnabled=mode=='Gamepad'}
 function input:GetFocusedTextBox()return nil end;function input:GetLastInputType()return if mode=='Touch' then Enum.UserInputType.Touch elseif mode=='Gamepad' then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard end
 function input:GetPropertyChangedSignal(k)return signal()end;function input:GetMouseLocation()return size*.5 end;function input:GetGamepadState()return self.PadState or {}end;function input:IsMouseButtonPressed()return self.MouseHeld==true end;function input:IsKeyDown(k)return self.KeysDown and self.KeysDown[k.Name]==true or false end
 local gui={SelectedObject=nil,TouchControlsEnabled=true};function gui:GetGuiInset()return Vector2.new(4,36),Vector2.new(4,12)end;function gui:GetPropertyChangedSignal()return signal()end
 local run={Heartbeat=signal(),RenderStepped=signal(),RenderBindings={}};function run:IsStudio()return not (startup and startup.LiveClient==true)end;function run:IsClient()return true end;function run:BindToRenderStep(k,p,f)self.RenderBindings[k]=f end;function run:UnbindFromRenderStep(k)self.RenderBindings[k]=nil end
 local rs=instance('ReplicatedStorage');local tt=add(rs,'Folder','TempestTide');local v12=add(tt,'Folder','V12');local remotes=add(v12,'Folder','Remotes');local templates=add(v12,'Folder','Templates')
 if passFixture then for _,name in ipairs({'Creatures','Modules','Submarines'})do add(templates,'Folder',name)end end
 local remote={};for _,name in ipairs({'SubInput','SubRelease','SubAction','SubState','SubResult','SubCaptureRequest','SubCaptureState','SubCaptureResult','AquariumAction','AquariumOwnerState','AquariumOwnerResult','AquariumPlotsRequest','AquariumPlotsState','AquariumUnloadResult','ResearchState','WorldEventState','MerchantOpen','MerchantState','PassState','PassPromptRequest','PassPromptResult'})do
  local r=add(remotes,if name=='SubInput'then 'UnreliableRemoteEvent'else 'RemoteEvent',name);r.Messages={};r.OnClientEvent=signal();function r:FireServer(...)table.insert(self.Messages,table.pack(...))end;remote[name]=r
 end
 local nonce=0;local services={Workspace=world,Players=players,ReplicatedStorage=rs,UserInputService=input,RunService=run,GuiService=gui,HttpService={GenerateGUID=function()nonce+=1;return 'client-entry-'..nonce end},TweenService={Create=function()return {Play=function()end,Cancel=function()end,Completed=signal()}end}}
 -- Private platform double: the configured ID below is fixture-only.
 -- No actual MarketplaceService exists for nil/QA tests, and every native
 -- prompt in this non-QA-shaped test is just an append to a local table.
 local platform=if passFixture then {Price=150,OnSale=true,Quotes={},Prompts={}}else nil
 if platform then
  function platform:GetProductInfoAsync(id,infoType)assert(id==123456 and infoType==Enum.InfoType.GamePass);table.insert(self.Quotes,id);if self.Fail then error('simulated platform quote unavailable')end;return {TargetId=id,IsForSale=self.OnSale,PriceInRobux=self.Price}end
  function platform:PromptGamePassPurchase(who,id)assert(who==player and id==123456);table.insert(self.Prompts,{Player=who,PassId=id})end
  services.MarketplaceService=platform
 end
 local serviceReads={};local game={PlaceId=place or 12345,GameId=universe or 56789};function game:GetService(k)serviceReads[k]=(serviceReads[k]or 0)+1;return assert(services[k],'unexpected service '..k)end
 local deployment=serde.decode('json',fs.readFile('tools/v12_deployment_manifest.json'))
 local paths={};local nameToInstance={};for _,r in ipairs(deployment.sources)do
  local group,name=r.destination:match('^game%.ReplicatedStorage%.([^%.]+)%.([^%.]+)$')
  if group and name then local folder=rs:FindFirstChild(group)or add(rs,'Folder',group);local n=add(folder,'ModuleScript',name);paths[n]=r.source;nameToInstance[name]=n end
 end
 local loaded,started,stopped={}, {}, {};local handles={};local cues={}
 local function visual(name)
  local V={};function V.new(opts)
   local o={Options=opts};handles[name]=o
   function o:Start()started[name]=(started[name]or 0)+1;if startup and startup.FailStart==name then error('simulated presentation start failure')end end
   function o:Stop()stopped[name]=(stopped[name]or 0)+1 end
   function o:SetSession(s)self.Session=s end;function o:Impact()return 0 end;function o:CurrentDescriptor()return nil end
   function o:ApplySnapshot(doc,sid)self.Event=doc;return true end
   function o:OnEventCue(...)end;function o:OnControlEffect(...)end;function o:OnVehicleState(state,callback)self.LastVehicle=state end
   function o:OnCaptureView(view,state)self.LastCapture=view end;function o:OnOwnerReceipt(ack)self.LastOwnerAck=ack end;function o:OnUnloadReceipt(receipt)self.LastUnload=receipt;self.UnloadCalls=(self.UnloadCalls or 0)+1 end
   function o:CrashBurst(...)end;function o:Burst(...)end
   function o:PlayCue(key,...)table.insert(cues,key);return true end
   return o
  end;return V
 end
 local overrides={};for _,n in ipairs({'VisitorPresentation','WorldVisualLOD','AquariumExhibitPresentation','WorldEventPresentation','AmbientSchoolPresentation','OceanDecorativePresentation','WorldAudio','WorldMusic','WorldAmbience','WorldSurfacePresentation'})do overrides[n]=visual(n)end
 overrides.SubmarineCameraController={new=function(opts)local c={Options=opts,Suppressions=0,release=function()end,destroy=function()end,update=function()end,orbitBy=function()end,zoomBy=function()end};function c:SuppressSoftFocus()self.Suppressions+=1 end;handles.Camera=c;return c end}
 overrides.SubmarineRigClient={new=function()local o={};handles.Rig=o;function o:GetCaptureMarkers(root,id,uid)self.MarkerRequest={Root=root,VehicleId=id,OwnerUserId=uid};return nil end;function o:AcceptSonar(root,actor,at)self.SonarRequest={Root=root,Actor=actor,At=at};return true end;function o:Destroy()o.Dead=true end;return o end}
 overrides.SubmarineHangarPreview={Attach=function()return false end,SelectTemplate=require("../src/submarine/SubmarineHangarPreview").SelectTemplate};overrides.SubmarinePodPresentation={MarkerPose=function()return nil end};overrides.SubmarineModuleRig={FindOrigin=function()return nil end,SelectTemplate=require("../src/submarine/SubmarineModuleRig").SelectTemplate}
 -- Actual capture authority/reducer have dedicated tests. Here this strict
 -- bridge emits only deliberate capture callbacks and records their payload.
 overrides.SubCaptureClient={ValidateTemplates=function(folder)return folder~=nil and not (startup and startup.PendingAssets)end,new=function(opts)
  local o={Options=opts,View={Phase='IDLE',Creatures={}},Requests={}};handles.Capture=o
  function o:GetView()return self.View end;function o:ObserveVehicle(s)self.Observed=s end
  function o:Emit(v)
   local actor=self.Options.VehicleState()
   if actor and v.SessionId==actor.ExpeditionId then
    if v.ActionScope==nil then v.ActionScope={OwnerUserId=actor.OwnerUserId,WorldSessionId=actor.WorldSessionId,VehicleId=actor.VehicleId,Generation=actor.Generation,ExpeditionId=actor.ExpeditionId,FrameId=actor.FrameId}end
    if v.SensorAvailable==nil then v.SensorAvailable=true end
    if v.ManualTargetVisible==nil then v.ManualTargetVisible=v.SelectedTarget~=nil end
    if v.Phase=='AIM'and v.CaptureEnabled==true and v.Volume==nil then v.Volume=DeviceRules.ToWorld(actor.Pose,DeviceRules.DefaultAim(actor.FrameId),DeviceRules.Device(actor.FrameId),v.ActiveAbility,v.RoleScale)end
   end
   self.View=v;self.Options.OnState(v)
  end
  function o:GetSonarProjection()return self.SonarProjection end
  function o:GetGuideVisibleTarget(id)return self.GuideTargets and self.GuideTargets[id]or nil end
  function o:Send(action,extra)table.insert(self.Requests,{Action=action,Extra=extra});return true,#self.Requests end
  function o:GetVisibleFocus(allowed)self.LastFocusAllowed=allowed;return nil end
  function o:AimDelta(...)self.LastAim=table.pack(...);return true end;function o:SelectAtScreenPoint(p,space)self.LastSelect=p;self.LastSelectSpace=space;return false end
  function o:Destroy()self.Dead=true end;return o
 end}
 local function localRequire(node)
  if loaded[node]then return loaded[node]end
  local path=assert(paths[node],'unexpected require '..tostring(node))
  if overrides[node.Name]then loaded[node]=overrides[node.Name];return loaded[node]end
  local chunk=assert(loadstring(fs.readFile(path),path));local env={game=game,workspace=world,script=node,require=localRequire,Instance={new=instance},Enum=Enum,Vector2=Vector2,Vector3=Vector3,CFrame=CFrame,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=rb.ColorSequence,NumberSequence=rb.NumberSequence,NumberSequenceKeypoint=rb.NumberSequenceKeypoint,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end},task={wait=function()error('unexpected blocking wait')end,delay=function()end,defer=function(f,...)f(...)end,spawn=function(f,...)f(...)end}}
  setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local value=chunk()
  if passFixture and node.Name=='MonetizationCatalog'then local configured=table.clone(value);configured.ConfiguredIds=table.freeze({DoubleMoney=123456});value=table.freeze(configured)end
  if node.Name=='OverhaulUIController'or node.Name=='SubmarineClientController'then local new=value.new;value.new=function(opts)local result=new(opts);handles[node.Name]=result;return result end end
  loaded[node]=value;return value
 end
 local W=localRequire(nameToInstance.WorldConfig);local model=add(world,'Model',W.WorldModelName);local f=add(model,'Folder','Plots')
 local own=add(f,'Model','Plot01');own:SetAttribute('PlotId','Plot01');own:SetAttribute('OwnerUserId',7);own:SetAttribute('PlotGeneration',1);own:SetAttribute('Occupied',true)
 local others=add(f,'Model','Plot02');others:SetAttribute('PlotId','Plot02');others:SetAttribute('OwnerUserId',8);others:SetAttribute('PlotGeneration',2);others:SetAttribute('Occupied',true)
 local function marker(p,n,pos)local x=add(p,'Part',n);x.Position=pos;return x end
 for _,plot in ipairs({own,others})do local marks=add(plot,'Folder','Markers');local pos=W.GetPlot(plot.Name).Position;marker(marks,'Entrance',pos+Vector3.new(0,3,0));marker(marks,'Register',pos+Vector3.new(0,3,4));local c=marker(marks,'AquariumContractor',pos+Vector3.new(10,3,-36));c:SetAttribute('MerchantId','AquariumContractor')end
 marker(model,'BoardingPoint',W.BoardingPoint);marker(model,'ServicesPoint',W.ServicesPoint);marker(model,'ResearchPoint',W.ResearchPoint)
 local merchants=add(model,'Folder','Merchants');for _,row in ipairs(W.Merchants)do local m=add(merchants,'Model',row.Id);m:SetAttribute('MerchantId',row.Id);local point=marker(m,'Interact',row.Interact);point:SetAttribute('MerchantId',row.Id)end
 local carrierFolder=add(world,'Folder','V12Submarines');local carrier=add(carrierFolder,'Model','FixtureSub');carrier:SetAttribute('TT_V12VehicleId','sub-entry');carrier:SetAttribute('TT_V12OwnerUserId',7);carrier:SetAttribute('TT_V12Generation',2);carrier:SetAttribute('TT_V12FrameId','GUPPY-01');local carrierRoot=add(carrier,'Part','SubRoot');carrierRoot.CFrame=CFrame.new(185,-10,-48);carrierRoot.Position=carrierRoot.CFrame.Position
 local scriptNode=instance('LocalScript');scriptNode.Name='SubmarineClient';if startup and startup.HudRasterQA then scriptNode:SetAttribute('TT_AllowLocalHudRasterQA',true)end;local scriptChunk=assert(loadstring(fs.readFile('src/submarine/SubmarineClient.client.luau'),'actual entry'))
 local startupWaits=0
 if startup and startup.MissingRemote then remote.SubState.Parent=nil end
 local wrongKind=nil
 if startup and startup.WrongRemoteName then
  local name=startup.WrongRemoteName;local expected=remote[name];expected.Parent=nil
  wrongKind=add(remotes,if expected:IsA('UnreliableRemoteEvent')then 'RemoteEvent'else 'UnreliableRemoteEvent',name)
 end
 local function startupWait()
  assert(startup,'unexpected blocking wait')
  startupWaits+=1
  check(next(started)==nil and not handles.OverhaulUIController and pg.ScreenOrientation==Enum.ScreenOrientation.Sensor,'preflight wait acquires no UI, visuals or landscape preference')
  if startup.Cancel then scriptNode.Destroying:Fire();return end
  if startup.MissingRemote then remote.SubState.Parent=remotes;startup.MissingRemote=false end
  if wrongKind and startupWaits>=81 then
   check(pg:GetAttribute('TT_SubmarineClientError')=='ClientReplicaPending'and pg:GetAttribute('TT_SubmarineClientReady')==false,'wrong sibling remote class waits safely and reports replica status')
   wrongKind:Destroy();wrongKind=nil;remote[startup.WrongRemoteName].Parent=remotes
  end
  if startup.PendingAssets and startupWaits>=84 then
   check(pg:GetAttribute('TT_SubmarineClientError')=='ClientAssetsPending','bounded delayed asset status reaches local loader without false readiness')
   startup.PendingAssets=false
  end
 end
 local env={game=game,workspace=world,script=scriptNode,require=localRequire,Instance={new=instance},Vector2=Vector2,Vector3=Vector3,CFrame=CFrame,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=rb.ColorSequence,NumberSequence=rb.NumberSequence,NumberSequenceKeypoint=rb.NumberSequenceKeypoint,Enum=Enum,task={wait=startupWait,delay=function()end,defer=function(f,...)f(...)end,spawn=function(f,...)f(...)end}}
 setmetatable(env,{__index=getfenv()});setfenv(scriptChunk,env);scriptChunk()
 return {World=world,WorldConfig=W,Player=player,Gui=pg,GuiService=gui,Root=hrp,CarrierRoot=carrierRoot,Carrier=carrier,CarrierFolder=carrierFolder,StartupWaits=startupWaits,Input=input,Run=run,Remotes=remote,Handle=handles,Started=started,Stopped=stopped,Cues=cues,Script=scriptNode,WorldModel=model,Templates=templates,AddFixture=add,Marketplace=platform,ServiceReads=serviceReads,Tick=function(dt)now+=dt;run.Heartbeat:Fire(dt);run.RenderStepped:Fire(dt)end,Now=function()return now end,Require=function(n)return localRequire(assert(nameToInstance[n],n))end}
end
-- Exact private disabled/original-place/universe guards before runtime
-- resources, listeners or remote writes; not a real deployed place.
for _,row in ipairs({{false,123,456},{true,98704929584390,456},{true,123,10791409101}})do
 local f=fixture('Touch',row[1],row[2],row[3]);check(next(f.Started)==nil and f.Handle.OverhaulUIController==nil,'protected place/mode starts no runtime');check(f.Gui.ScreenOrientation==Enum.ScreenOrientation.Sensor,'protected legacy/original place never changes orientation');check(#f.Remotes.AquariumPlotsRequest.Messages==0,'guard sends no remote')
end
local function state(revision,phase,expedition)
 local position=Vector3.new(185,-10,-48)
 return {WorldSessionId='ui-entry-world',OwnerUserId=7,Generation=2,VehicleId='sub-entry',InputEpoch=3,Revision=revision,ExpeditionId=expedition,Phase=phase,FrameId='GUPPY-01',Pose=CFrame.new(position),Position=position,DockPosition=position,DockId='Plot01',DockBusy=false,CanBoard=phase=='Docked',CanDock=false,Hull=100,HullMax=100,Shield=50,ShieldMax=50,RegionId='StormglassBasin',WaterType='Freshwater',DepthMeters=10,AutoStabilise=true}
end
-- Actual deployed UI controller and LocalScript integration of original HD
-- Style B sprites. Native-shaped verified static image holders are injected
-- with test-only URIs; actual IsLoaded simulated, never external requests.
do
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local ui=f.Handle.OverhaulUIController;local raster=ui.HudRaster;local R=f.Remotes
 check(raster and raster.Enabled and not raster.LocalQA and raster.Count==0 and not f.ServiceReads.EncodingService and not f.ServiceReads.AssetService,'actual default client native art, optional verified-static readiness only')
 local Profile=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local raw=Profile.New(7,1000);raw.Generation=1;raw.PlotId='Plot01';assert(Rules.Milestone(raw,'Boarded',true,1000));assert(Rules.Milestone(raw,'Moved',true,1000));assert(Rules.Milestone(raw,'Sonar','PEBBLEFIN',1000));assert(Rules.ApplyOwner(raw,'SkipTutorial',{},1001));local dto=Rules.View(raw,1001);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
 R.AquariumOwnerState.OnClientEvent:Fire(dto);local trip='sub-entry:trip:raster';R.SubState.OnClientEvent:Fire(state(1,'Flight',trip))
 local target={Id='rasterfish',SpeciesId='PEBBLEFIN',Name='Pebblefin',State='CRUISE',Guard=60,GuardMax=60,Stagger=0,StaggerThreshold=45,Length=3.6,CanCatchNow=false,Position=Vector3.new(185,-10.45,-59)}
 local view={SessionId=trip,ExpeditionId=trip,ServerTime=f.Now(),Phase='IDLE',Creatures={target},SelectedTarget=target,CanEnter=true,ManualTargetVisible=true,SonarReadyAt=0,PodCount=0,PodCapacity=3,Control={Slots={{Slot=1,ItemId='Gear_7_1',WeaponId='BubbleRepeater',Intent='Tap',Phase='Ready',ReadyAt=0,CanUseSelected=true}}}}
 f.Handle.Capture:Emit(view)
 check(ui.Layout.StyleB and ui.HudStatus.Hull.Icon:GetAttribute('TT_StyleBSprite')=='Health' and ui.Buttons.Weapon1.Icon:GetAttribute('TT_StyleBSprite')=='BubbleRepeater','actual admitted HUD source selects approved HD keys')
 local folder=f.AddFixture(f.Templates,'Folder','HudAtlases');local manifest=f.Require('HudAtlasManifest')
 for i=1,2 do local h=f.AddFixture(folder,'ImageLabel','HudAtlas'..i);local p=manifest.Pages[i];h.Image='rbxassetid://12345'..i;h:SetAttribute('TT_VerifiedHudAtlas',true);h:SetAttribute('TT_HudAtlasPNG_SHA256',p.PngSHA256);h:SetAttribute('TT_HudAtlasWidth',p.Width);h:SetAttribute('TT_HudAtlasHeight',p.Height)end
 local before=#f.Handle.Capture.Requests;f.Tick(1.5)
 local health=ui.HudStatus.Hull.Icon;local attack=ui.Buttons.Weapon1.Icon;local h=raster.Bindings[health];local k=raster.Bindings[attack]
 check(h and k and not h.Ready and not k.Ready and h.Label.ImageTransparency==1 and k.Label.ImageTransparency==1,'actual late atlas binds into existing icon containers only while native fallback remains')
 check(h.Label.Parent==health and k.Label.Parent==attack and k.Label.Active==false and k.Label.Interactable==false and k.Label.ImageRectOffset==Vector2.new(manifest.Icons.BubbleRepeater.X,manifest.Icons.BubbleRepeater.Y),'actual loaded-art geometry exact and noninteractive')
 h.Label.IsLoaded=true;k.Label.IsLoaded=true;view.ServerTime=f.Now();f.Handle.Capture:Emit(view);f.Tick(.20)
 check(h.Ready and k.Ready and h.Label.ImageTransparency==0 and k.Label.ImageTransparency==0 and ui.Buttons.Weapon1.Object.Active,'actual visible raster replaces glyph only, button remains authorized')
 check(#f.Handle.Capture.Requests==before and not f.ServiceReads.EncodingService and not f.ServiceReads.AssetService,'static presentation cannot send gameplay or decode editable pixels')
 check(ui:open('Inventory',true),'actual cargo opens');local header=ui.ModalHeadingIcon;local close=ui.Close.Icon
 check(raster.Bindings[header]and raster.Bindings[close]and raster.Bindings[header].Key=='Cargo'and raster.Bindings[close].Key=='Close','actual compact cargo header/close source keys share pages')
 ui:open(nil,true);check(not raster.Bindings[header]and not raster.Bindings[close]and header:GetAttribute('TT_StyleBSprite')==nil,'actual cargo close releases temporary raster labels')
 folder:Destroy();f.Tick(1.5);check(not raster.Bindings[health]and not raster.Bindings[attack]and h.Label.Parent==nil and k.Label.Parent==nil,'withdrawn actual template returns native fallback')
 f.Script.Destroying:Fire();check(raster.Stopped and raster.Count==0 and raster.DesiredCount==0 and ui.HudRaster==nil,'actual entry cleanup owns all raster state')
end
do
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390),false,{HudRasterQA=true})
 local ui=f.Handle.OverhaulUIController
 check(ui.AllowLocalHudRasterQA and ui.HudRaster and ui.HudRaster.LocalQA,'explicit private Studio QA attribute reaches actual client only')
 check(ui.HudRaster.Count==0 and f.ServiceReads.EncodingService~=nil and not f.ServiceReads.AssetService,'unavailable native encoding fails open before editable image creation')
 f.Script.Destroying:Fire()
 local live=fixture('Touch',true,nil,nil,Vector2.new(844,390),true,{HudRasterQA=true,LiveClient=true})
 local controller=live.Handle.OverhaulUIController
 check(not controller.AllowLocalHudRasterQA and controller.HudRaster and not controller.HudRaster.LocalQA and not live.ServiceReads.EncodingService,'live client cannot activate native dynamic generation with local QA attribute')
 live.Script.Destroying:Fire()
end
local function key(k)return {UserInputType=Enum.UserInputType.Keyboard,KeyCode=Enum.KeyCode[k],Position=Vector3.zero}end
local function researchProducer(f,readProfile)
 local service=NativeRequire('../src/aquarium/ResearchProgressionService')
 local function private()
  local profile=table.clone(readProfile());profile.Tutorial={Skipped=true};return profile
 end
 return service.new({World=f.WorldConfig,WorldId='ui-entry-world',Now=f.Now,
  Vehicle={GetState=function(_,uid)assert(uid==7);return f.Handle.SubmarineClientController:getState()end,GetPlotGeneration=function()return 1 end,IsActive=function()local s=f.Handle.SubmarineClientController:getState();return s.Phase=='Flight'or s.Phase=='Capture'end},
  Aquarium={GetAdmission=function(_,uid)assert(uid==7);return {PlotId='Plot01',Generation=1}end,GetResearchState=private}})
end
do
 -- Exact optional verified source-image holder, no real uploaded ID implied.
 -- This is a test-only private instance URI and visual adapter, never native
 -- import approval or a request sent to any server.
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local ui=f.Handle.OverhaulUIController
 local resolve=ui.Actions.getCreatureImage;local a=f.AddFixture;local initial=#f.Remotes.AquariumAction.Messages
 check(type(resolve)=='function' and resolve('PEBBLEFIN')==nil,'missing collection preview folder uses honest fallback')
 local bad=a(f.Templates,'Model','CollectionPreviews');local invalid=a(bad,'ImageLabel','PEBBLEFIN');invalid:SetAttribute('TT_VerifiedCollectionPreview',true);invalid.Image='rbxassetid://123'
 check(resolve('PEBBLEFIN')==nil,'wrong preview folder class rejected');bad:Destroy()
 local folder=a(f.Templates,'Folder','CollectionPreviews');local image=a(folder,'ImageLabel','PEBBLEFIN');image.Image='rbxassetid://123'
 check(resolve('PEBBLEFIN')==nil,'unverified picture rejected');image:SetAttribute('TT_VerifiedCollectionPreview',true)
 for _,uri in ipairs({'','rbxassetid://0','https://example.invalid/p.png','rbxassetid://+123','rbxassetid://123/456'})do image.Image=uri;check(resolve('PEBBLEFIN')==nil,'noncanonical picture URI rejected')end
 image.Image='rbxassetid://123';check(resolve('PEBBLEFIN')==image and resolve('pebblefin')==nil and resolve('DARTFIN')==nil,'exact verified canonical holder only')
 local dupe=a(folder,'ImageLabel','PEBBLEFIN');dupe.Image='rbxassetid://456';dupe:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('PEBBLEFIN')==nil,'ambiguous holder names fail closed');dupe:Destroy()
 local nested=a(folder,'Folder','Nested');local nonlocalImage=a(nested,'ImageLabel','DARTFIN');nonlocalImage.Image='rbxassetid://123';nonlocalImage:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('DARTFIN')==nil,'nested/unrelated preview rejected')
 local wrong=a(folder,'Folder','DARTFIN');wrong:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('DARTFIN')==nil,'wrong holder class rejected');wrong:Destroy()
 local decal=a(folder,'Decal','DARTFIN');decal.Texture='rbxassetid://123';decal:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('DARTFIN')==decal,'verified decal holder accepted')
 local button=a(folder,'ImageButton','BRISTLEBACK');button.Image='rbxassetid://123';button:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('BRISTLEBACK')==button,'verified image button holder accepted')
 local fake=a(folder,'ImageLabel','PRIVATE_UNKNOWN');fake.Image='rbxassetid://123';fake:SetAttribute('TT_VerifiedCollectionPreview',true);check(resolve('PRIVATE_UNKNOWN')==nil,'unknown species cannot expose a private image')
 check(#f.Remotes.AquariumAction.Messages==initial and #f.Remotes.SubAction.Messages==0 and #f.Handle.Capture.Requests==0,'picture resolver never mutates or requests gameplay')
 local getIcon=ui.Actions.getPassIcon;check(getIcon('PassDoubleMoney')==nil,'missing optional pass picture uses code-native fallback')
 local iconFolder=a(f.Templates,'Folder','PassIcons');local icon=a(iconFolder,'ImageLabel','PassDoubleMoney');icon.Image='rbxassetid://123';check(getIcon('PassDoubleMoney')==nil,'unverified pass picture rejected');icon:SetAttribute('TT_VerifiedPassIcon',true);check(getIcon('PassDoubleMoney')==icon and getIcon('PassMutationChance')==nil,'exact verified supported pass art only')
 local twin=a(iconFolder,'ImageLabel','PassDoubleMoney');twin.Image=icon.Image;twin:SetAttribute('TT_VerifiedPassIcon',true);check(getIcon('PassDoubleMoney')==nil,'ambiguous pass art rejected');twin:Destroy()
 icon.Image='rbxassetid://0';check(getIcon('PassDoubleMoney')==nil,'zero-ID pass icon rejected')
 f.Script.Destroying:Fire()
end
do
 -- Real deployed LocalScript, controller, reducer and native-shaped widget
 -- callbacks with a privately injected configured catalog/platform double.
 -- This never calls a real MarketplaceService or charges actual Robux.
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390),true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local mock=f.Marketplace
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local raw=P.New(7,1000);local p=Rules.View(raw,1000);p.Generation=1;p.PlotId='Plot01';p.Revision=10
 local function dto(rev,status,checking,trial)
  local offer={Key='DoubleMoney',Status=status,PassId=123456,Multiplier=if status=='Owned'then 2 elseif status=='NotOwned'then 1 else nil,CanPrompt=status=='NotOwned'and not checking and not trial,Checking=checking==true,TrialActive=trial==true}
  return {SchemaVersion=1,OwnerUserId=7,WorldSessionId='ui-entry-world',PlotId='Plot01',Generation=1,Revision=rev,Offers={DoubleMoney=offer}}
 end
 local function statePass(...)R.PassState.OnClientEvent:Fire(dto(...))end
 local function permit(req,rev,other)
  local result={WorldSessionId='ui-entry-world',OwnerUserId=7,PlotId='Plot01',Generation=1,Key='DoubleMoney',Serial=req.Serial,Accepted=true,PassId=123456,PassRevision=rev,ExpiresAt=f.Now()+5}
  for k,v in pairs(other or {})do result[k]=v end;R.PassPromptResult.OnClientEvent:Fire(result)
 end
 local function lastRequest()local messages=R.PassPromptRequest.Messages;return messages[#messages]and messages[#messages][1]end
 local function clickBuy()
  local buy=assert(ui.Body:FindFirstChild('BuyPass',true),'actual BuyPass CTA');check(buy:IsA('GuiButton')and buy.Active,'actual on-sale pass CTA');local n=#R.PassPromptRequest.Messages;buy.Activated:Fire();check(#R.PassPromptRequest.Messages==n+1,'one real explicit click requests server permit');local req=lastRequest();local count=0;for _ in pairs(req)do count+=1 end;check(count==4 and req.Key=='DoubleMoney'and req.PlotId=='Plot01'and req.Generation==1 and type(req.Serial)=='number','exact bounded request contains no price, ID or entitlement');return req
 end
 R.SubState.OnClientEvent:Fire(state(1,'Docked'));statePass(1,'NotOwned',false,false);check(ui.Model:passOffer()==nil and #mock.Quotes==0 and #mock.Prompts==0,'early pass before accepted profile cannot expose or prompt')
 R.AquariumOwnerState.OnClientEvent:Fire(p);R.AquariumPlotsState.OnClientEvent:Fire({{PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=10,Occupied=true,Name='My aquarium'}});f.Root.Position=f.WorldConfig.GetPlot('Plot01').Position+Vector3.new(0,3,0);f.Tick(.26)
 check(ui.Model:passHarbor()and ui.Model:hasPasses()and #mock.Quotes==0,'exact private harbor admission consumes early pass; no join-time quote')
 permit({Serial=91},1);check(#mock.Prompts==0,'no unsolicited server permit can prompt')
 check(ui:open('More',true),'voluntary harbor More opened');local morePass=assert(ui.Body:FindFirstChild('Passes',true));morePass.Activated:Fire();check(ui.Model.Panel=='Passes'and #mock.Quotes==1 and ui.Model:passOffer().PriceInRobux==150 and #mock.Prompts==0,'actual user opens shop and local platform price lazily, never auto prompt')
 local req=clickBuy();statePass(2,'NotOwned',true,false);statePass(3,'NotOwned',false,false);permit(req,3);check(#mock.Prompts==1 and #mock.Quotes==2,'state-first exact permit opens one mock native prompt after price recheck');permit(req,3);check(#mock.Prompts==1,'duplicate consumed permit cannot prompt')
 f.Tick(9);req=clickBuy();permit(req,5);check(#mock.Prompts==1,'permit-first waits for final matching state revision');statePass(4,'NotOwned',true,false);check(#mock.Prompts==1,'Checking interim state cannot prompt');statePass(5,'NotOwned',false,false);check(#mock.Prompts==2,'final pass-state revision releases exactly one deliberate permit');permit(req,5);check(#mock.Prompts==2,'no replay after alternate arrival order')
 f.Tick(9);req=clickBuy();mock.Price=199;permit(req,6);statePass(6,'NotOwned',false,false);check(#mock.Prompts==2 and ui.Model:passOffer().PriceInRobux==199,'changed actual regional price requires new explicit click, no surprise prompt')
 req=clickBuy();permit(req,7,{PassId=123457});statePass(7,'NotOwned',false,false);check(#mock.Prompts==2,'wrong pass ID cannot prompt')
 req=clickBuy();ui:open(nil,true);permit(req,8);statePass(8,'NotOwned',false,false);check(#mock.Prompts==2,'closed shop cancels still-current request')
 check(ui:open('Passes',true),'voluntary reopen pass shop');req=clickBuy();permit(req,10);f.Tick(6);statePass(10,'NotOwned',false,false);check(#mock.Prompts==2,'expired permit before matching state never prompts')
 -- No simulator can grant ownership; a genuine server status change only
 -- updates local display. Even a trial with CanPrompt forced true is gated.
 R.PassState.OnClientEvent:Fire(dto(11,'NotOwned',false,true));check(not ui.Model:passOffer().CanPrompt and not ui.Actions.requestPass('DoubleMoney'),'active trial never prompts')
 statePass(12,'Owned',false,false);check(not ui.Model:passOffer().CanPrompt and not ui.Actions.requestPass('DoubleMoney'),'already owned never prompts')
 statePass(13,'NotOwned',false,false);check(ui.Model:passOffer()~=nil,'real NotOwned status restores optional shop')
 local changed=dto(14,'NotOwned',false,false);changed.PlotId='Plot02';R.PassState.OnClientEvent:Fire(changed);check(ui.Model.PassState.Revision==13,'foreign same-generation plot pass state cannot replace accepted state')
 R.SubState.OnClientEvent:Fire(state(2,'Flight','sub-entry:trip:1'));f.Tick(.26);check(ui.Model.Panel~='Passes'and not ui.Actions.requestPass('DoubleMoney')and #mock.Prompts==2,'actual dive closes shop; no paid prompt at sea')
 check(#R.AquariumAction.Messages==0 and ui.Model.Private.Coins==p.Coins,'mock platform prompt never grants or requests currency/owner mutation')
 f.Script.Destroying:Fire()
end
do
 local f=fixture('Touch',true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local p=Rules.View(P.New(7,1000),1000);p.Generation=1;p.PlotId='Plot01';p.Revision=1;R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(p)
 local base={SchemaVersion=1,OwnerUserId=7,WorldSessionId='ui-entry-world',PlotId='Plot01',Generation=1,Revision=1,Offers={DoubleMoney={Key='DoubleMoney',Status='Disabled',CanPrompt=false,Multiplier=1}}}
 R.PassState.OnClientEvent:Fire(base);check(not ui.Model:hasPasses()and not ui.Actions.refreshPassQuote('DoubleMoney')and not ui.Actions.requestPass('DoubleMoney')and f.Marketplace==nil,'shipped nil IDs and explicit QA never query or prompt')
 base.Revision=2;base.Offers.DoubleMoney={Key='DoubleMoney',Status='NotOwned',CanPrompt=true,PassId=123456,Multiplier=1};R.PassState.OnClientEvent:Fire(base);check(not ui.Model:hasPasses()and #R.PassPromptRequest.Messages==0,'malformed configured offer cannot appear in shipped disabled QA')
 f.Script.Destroying:Fire()
end
for _,mode in ipairs({'Keyboard','Touch','Gamepad'})do
 local f=fixture(mode,true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local flight=f.Handle.SubmarineClientController;local capture=f.Handle.Capture
 check(ui and ui.Live and flight and flight.Started and capture,'actual entry started real UI/input '..mode)
 check(ui.Abilities==f.Require('SubmarineConfig').Abilities,'actual UI receives canonical frame ability timing catalog, not a duplicate table')
 check(f.Gui:GetAttribute('TT_SubmarineClientReady')==false and #R.AquariumPlotsRequest.Messages==1,'startup requests actual owner state, no premature Ready')
 check(f.Gui.ScreenOrientation==(if mode=='Touch'then Enum.ScreenOrientation.LandscapeSensor else Enum.ScreenOrientation.Sensor),'actual accepted gameplay requests landscape only on touch-capable devices')
 if mode=='Touch'then check(f.Gui.CurrentScreenOrientation==Enum.ScreenOrientation.Portrait,'orientation preference does not pretend actual device rotation or overwrite readonly reported state')end
 for _,k in ipairs({'WorldAudio','WorldMusic','WorldAmbience','WorldSurfacePresentation','VisitorPresentation','WorldVisualLOD','AquariumExhibitPresentation','AmbientSchoolPresentation','OceanDecorativePresentation','WorldEventPresentation'})do check(f.Started[k]==1,'one presentation start '..k)end
 local raw=NativeRequire('../src/aquarium/AquariumProfile').New(7,500);raw.Generation=1;raw.PlotId='Plot01';raw.Preferences.ReducedMotion=true
 local p=NativeRequire('../src/aquarium/AquariumRules').View(raw,1000);p.Generation=1;p.PlotId='Plot01';p.Revision=10
 R.SubState.OnClientEvent:Fire(state(1,'Docked'))
 R.AquariumOwnerState.OnClientEvent:Fire(p)
 check(flight:getState() and ui.Model.Vehicle and ui.Model.Vehicle.Revision==1,'actual vehicle callback reaches UI')
 check(ui.Model.Private and ui.Model.Private.Revision==10,'actual owner callback reaches UI')
 f.Tick(.26);check(f.Gui:GetAttribute('TT_SubmarineClientReady')==true,'actual matching accepted owner, vehicle and direct root establish Ready')
 local stale=table.clone(p);stale.Revision=9;stale.ControlBindings=table.clone(p.ControlBindings);stale.ControlBindings.Forward='U'
 R.AquariumOwnerState.OnClientEvent:Fire(stale);check(ui.Model.Private==p and flight.Bindings.Forward==p.ControlBindings.Forward,'stale profile cannot change physical input bindings')
 local wrong=state(2,'Flight','foreign');wrong.OwnerUserId=999;R.SubState.OnClientEvent:Fire(wrong);check(flight:getState().Phase=='Docked'and ui.Model.Vehicle.Phase=='Docked','foreign vehicle ignored')
 local world=f.WorldModel;local point=world.Merchants.FrameDealer.Interact;f.Root.Position=point.Position;f.Tick(.26)
 check(ui.Model.Context.NearMerchantId=='FrameDealer','actual context from physical marker')
 check(not ui:open('Hangar'),'direct dealer panel denied before real talk')
 check(ui:requestMerchant('FrameDealer'),'real UI talk routes exact adapter')
 local sent=R.MerchantOpen.Messages[#R.MerchantOpen.Messages][1]
 check(sent.MerchantId=='FrameDealer'and sent.Generation==1 and sent.OwnerUserId==nil and sent.Position==nil,'only exact merchant request identity')
 local mb={WorldSessionId='ui-entry-world',OwnerUserId=7,PlotId='Plot01',Generation=1,Revision=1,Accepted=true,ActiveMerchantId='FrameDealer',NearMerchantId='FrameDealer',MerchantExpiresAt=f.Now()+90}
 R.MerchantState.OnClientEvent:Fire(mb);check(ui.Model.Panel=='Hangar','actual ack opens exactly one dealer')
 local browse=ui.Body:FindFirstChild('Choice_shop',true)
 check(browse and ui.Conversation.Id=='FrameDealer','actual dealer offers browse')
 browse.Activated:Fire()
 local body=ui.Wide or ui.Body;local abilityInfo=body:FindFirstChild('AbilityInfo',true);local tip=body:FindFirstChild('AbilityTooltip',true)
 check(abilityInfo and tip and not tip.Visible and abilityInfo.Size.Y.Offset>=44,'actual garage ability info is compact accessible and initially hidden')
 local remoteBefore=#R.SubAction.Messages;local ownerBefore=#R.AquariumAction.Messages
 if mode=='Keyboard'then abilityInfo.Parent.MouseEnter:Fire();check(tip.Visible,'actual keyboard hover reveals effect');abilityInfo.Parent.MouseLeave:Fire();check(not tip.Visible,'hover departure hides tooltip')
 elseif mode=='Gamepad'then abilityInfo.SelectionGained:Fire();check(tip.Visible,'actual console focus reveals effect');abilityInfo.SelectionLost:Fire();check(not tip.Visible,'console focus loss hides tooltip')end
 abilityInfo.Activated:Fire();check(tip.Visible,'actual pointer/tap/console ability info opens')
 local timing=tip:FindFirstChild('ActualAbilityTiming',true);local effect=tip:FindFirstChild('ActualAbilityEffect',true)
 check(timing and timing.Text:find('3s active',1,true)and timing.Text:find('25s cooldown',1,true)and timing.Text:find('Capture mode',1,true)and effect and effect.Text=='Steadier claw aiming during capture.','actual GUPPY effect and exact canonical duration/cooldown')
 abilityInfo.Activated:Fire();check(not tip.Visible and #R.SubAction.Messages==remoteBefore and #R.AquariumAction.Messages==ownerBefore,'ability info closes without gameplay or purchase request')
 check(not ui:open('Gear'),'cannot switch category from dealer')
 f.Root.Position=world.BoardingPoint.Position;f.Tick(.26);check(ui.Model.Panel==nil,'actual departure closes dealer')
 -- No position/owner mutation or transmission by guide actions.
 local before=f.Root.Position;local actionsBefore=#R.SubAction.Messages
 check(ui.Actions.guideStation('Board'),'real Board waypoint adapter');f.Tick(.26)
 local route=f.World:FindFirstChild('TT_V12LocalRoute');check(route~=nil,'one local route object');check(f.Root.Position==before and #R.SubAction.Messages==actionsBefore,'route never teleports or sends action')
 check(not ui.Actions.visit('Plot02'),'no current accepted public peer row, no fabricated route')
 R.AquariumPlotsState.OnClientEvent:Fire({{PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=10,Occupied=true,Name='My aquarium'},{PlotId='Plot02',OwnerUserId=8,Generation=2,Revision=1,Occupied=true,Name='Peer aquarium'}})
 check(ui.Actions.visit('Plot02'),'map visitor adapter exact occupied real entrance');check(not ui.Actions.visit('Plot99'),'invalid plot not routed')
 local nav=ui.Actions.getNavigationState();check(nav and nav.Position==f.Root.Position and nav.OwnPlotId=='Plot01','docked chart shows actual admitted standing avatar and own plot, not launch point')
 local target=Vector3.new(300,-12,100);local beforeAction=#R.SubAction.Messages;local beforeMerchant=#R.MerchantOpen.Messages;local beforeOwner=#R.AquariumAction.Messages
 check(ui.Actions.setWaypoint(target,'SHELF'),'docked chart accepts actual reachable fresh-water waypoint')
 local pending=ui.Actions.getWaypoint();check(pending and pending.Position==target and pending.Pending==true,'pending chart route only for next launch')
 check(not ui.Actions.setWaypoint(Vector3.new(0,-10,0),'LAND')and ui.Actions.getWaypoint().Position==target,'land rejected without clearing valid route')
 check(not ui.Actions.setWaypoint(Vector3.new(265,-15,-222),'SALT')and ui.Actions.getWaypoint().Position==target,'uncertified salt destination rejected')
 check(not ui.Actions.setWaypoint(Vector3.new(300,-.01,100),'SURFACE')and ui.Actions.getWaypoint().Position==target,'surface clearance rejects impossible near-air point')
 check(not ui.Actions.setWaypoint(Vector3.new(0/0,-10,0),'INVALID')and ui.Actions.getWaypoint().Position==target,'nonfinite point rejected')
 check(#R.SubAction.Messages==beforeAction and #R.MerchantOpen.Messages==beforeMerchant and #R.AquariumAction.Messages==beforeOwner and f.Root.Position==before,'chart actions are local only')
 local exp='sub-entry:trip:1';R.SubState.OnClientEvent:Fire(state(2,'Flight',exp));check(ui.Model.Vehicle.Phase=='Flight'and capture.Observed.ExpeditionId==exp,'actual accepted trip reaches both UI and capture bridge')
 local view={SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='IDLE',Creatures={},SonarAt=f.Now(),SonarOrigin=Vector3.new(185,-10,-48),SonarRange=90,SonarReadyAt=f.Now()+8}
 capture:Emit(view);check(ui.Model.Capture==view and flight.CapturePresentation==view and f.Handle.WorldAudio.LastCapture==view,'accepted same-trip presentation routes to UI, input and audio')
 local scan=0;for _,k in ipairs(f.Cues)do if k=='Sonar.Ping'then scan+=1 end end;capture:Emit(view);local repeated=0;for _,k in ipairs(f.Cues)do if k=='Sonar.Ping'then repeated+=1 end end;check(scan==1 and repeated==1,'only one accepted scan cue')
 local staleView=table.clone(view);staleView.SessionId='sub-entry:trip:old';staleView.ExpeditionId=staleView.SessionId;capture:Emit(staleView);check(ui.Model.Capture==view and flight.CapturePresentation==view and f.Handle.WorldAudio.LastCapture==view,'stale trip cannot resurrect presentation')
 check(ui.Actions.capture('Sonar',{}) and capture.Requests[#capture.Requests].Action=='Sonar','actual UI action routes deliberate capture request')
 ui.Actions.capture('SelectCenter');check(capture.LastSelect==f.World.CurrentCamera.ViewportSize*.5 and capture.LastSelectSpace=='Viewport','gamepad center uses viewport coordinate')
 ui.Actions.capture('SelectPointer');check(capture.LastSelect==f.Input:GetMouseLocation() and capture.LastSelectSpace=='Viewport','desktop raw cursor uses viewport coordinate')
 local touchPoint=Vector2.new(122,178);ui.Actions.capture('SelectTouch',touchPoint);check(capture.LastSelect==touchPoint and capture.LastSelectSpace=='CoreUI','touch uses same core-safe InputObject coordinates without double subtract')
 local producer=researchProducer(f,function()return p end);producer:Step({7});local survey=producer:Snapshot(7)
 check(survey and #survey.Sites==2 and survey.Mode=='Active','actual Research service current accepted producer')
 R.ResearchState.OnClientEvent:Fire(survey);local oldSurvey=table.clone(survey);oldSurvey.Revision=survey.Revision-1;oldSurvey.Sites={{Id='PrivateMonster',Position=f.WorldConfig.MiremawAnchor,Available=true}};R.ResearchState.OnClientEvent:Fire(oldSurvey)
 local Env=NativeRequire('../src/aquarium/EnvironmentalEventService');local t=f.Now()-70
 local es=Env.new({World=f.WorldConfig,WorldId='ui-entry-world',Now=function()return t end,GetActors=function()return {flight:getState()}end,Seed=1})
 t=f.Now()-20;es:Step();t=f.Now();es:Step();local event=es:Snapshot();check(event.Phase=='Active','actual canonical environment event producer')
 R.WorldEventState.OnClientEvent:Fire(event);local oldEvent=table.clone(event);oldEvent.Revision=event.Revision-1;oldEvent.Center=f.WorldConfig.MiremawAnchor;R.WorldEventState.OnClientEvent:Fire(oldEvent)
 local coarse={At=f.Now(),Origin=flight:getState().Position,Range=90,EndsAt=f.Now()+5,Trip=exp,VehicleId='sub-entry',Generation=2,Owner=7,WorldSessionId='ui-entry-world',Rows={{Position=Vector3.new(205,-10,-48),SignalKind='Normal',ReturnAt=f.Now(),ExpiresAt=f.Now()+5}}}
 capture.SonarProjection=coarse
 local navFlight=ui.Actions.getNavigationState();check(navFlight.Position==flight:getState().Position and navFlight.WorldSessionId=='ui-entry-world' and navFlight.ExpeditionId==exp,'chart uses actual accepted own vehicle in flight')
 check(navFlight.OwnerUserId==7 and navFlight.Sonar==coarse and navFlight.Sonar.Rows[1].Id==nil,'central chart includes only exact locally projected anonymous sonar and own scope')
 local navSites=navFlight.SurveySites
 check(navSites and #navSites==2 and navSites[1].Id==survey.Sites[1].Id and navSites[1].Position==survey.Sites[1].Position and navSites[2].Position==survey.Sites[2].Position and navSites~=survey.Sites and navFlight.WorldEvent and navFlight.WorldEvent.EventId==event.EventId and navFlight.WorldEvent.Center==event.Center and navFlight.Creatures==nil and navFlight.OtherPlayers==nil,'chart exposes detached exact accepted own survey/public event, not stale/private targets')
 local launched=ui.Actions.getWaypoint();check(launched and launched.Pending==false and launched.Position==target,'only next launch inherits explicit docked waypoint')
 check(ui.Actions.clearWaypoint()and ui.Actions.getWaypoint()==nil,'clear deletes only local chart destination')
 check(ui.Actions.setWaypoint(target,'SHELF'),'active chart route re-established')

 -- Opening/closing a modal must neutralize accepted local input rather
 -- than continue thrust behind a UI screen. Dedicated map path added later.
 ui:open('More',true);check(flight.Context=='InteractionModal'and not flight.Enabled,'actual menu disables thrust');ui:open(nil,true);check(flight.Context~='InteractionModal'and flight.Enabled,'closing menu restores controls')
 -- Actual M/input/button→minimap→expanded chart path, not direct calls to
 -- mocked UI. The exact local nav callback is exercised by the chart button.
 check(not ui.Widgets.More.Visible and not ui.Widgets.Wallet.Visible,'no persistent more dots or wallet at sea')
 if mode=='Keyboard'then
  check(ui.Layout.MapMini and ui.MapMiniView and ui.MapMiniView.Visible and ui.Model.Panel==nil and flight.Enabled,'accepted desktop mini shown by default without modal')
  local m=key(p.ControlBindings.Map);f.Input.InputBegan:Fire(m,false);check(ui:isMapOpen()and ui.Model.Panel=='Map','physical configured M directly opens full chart')
  local panel,mini=ui.Model.Panel,ui.MapMiniOpen;f.Input.InputBegan:Fire(m,false);check(ui.Model.Panel==panel and ui.MapMiniOpen==mini,'held/repeated key does not toggle twice');f.Input.InputEnded:Fire(m)
 else
  if mode=='Touch'and ui.MapMiniView and ui.MapMiniView.Visible then ui.MapMiniView.Hit.Activated:Fire()
  elseif mode=='Touch'then check(ui.Buttons.FlightMenu.Object.Visible,'narrow touch fallback is labeled MENU');ui.Buttons.FlightMenu.Object.Activated:Fire()
  else local select={UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonSelect,Position=Vector3.zero};f.Input.InputBegan:Fire(select,false);f.Input.InputEnded:Fire(select)end
  if ui.Model.Panel=='More'then local map=ui.Body and ui.Body:FindFirstChild('Map',true);check(map and map:IsA('GuiButton'),'chart accessible from real menu');map.Activated:Fire()end
  check(ui:isMapOpen(),'actual touch/pad chart affordance opens')
 end
 if ui.Model.Panel~='Map'then check(ui.MapMiniOpen and ui.MapMiniView and ui.MapMiniView.Visible and flight.Enabled,'minimap does not mask flight');ui.MapMiniView.Hit.Activated:Fire()end
 check(ui.Model.Panel=='Map'and ui.MapChart and flight.Context=='InteractionModal'and not flight.Enabled,'expanded native chart releases input')
 f.Tick(.26);check(not route.RouteMarker.Enabled,'physical waypoint marker hidden while chart expanded')
 local chart=ui.MapChart;local Rules=f.Require('OverhaulUIMapRules');local target2=Vector3.new(330,-10,160);local u,v=Rules.Project(chart.Bounds,target2)
 check(u and v,'actual chart contains authored destination')
 local beforeSelect=#R.SubAction.Messages;local beforeSelectOwner=#R.AquariumAction.Messages;local beforeSelectRoot=f.CarrierRoot.CFrame
 if mode=='Gamepad'then
  chart.Cursor={U=u,V=v};chart.Hit.Activated:Fire({UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.zero})
 else
  -- Native InputObject.Position and GuiBase2d.AbsolutePosition share the
  -- same CoreUISafeInsets origin despite a nonzero GetGuiInset(4,36).
  local topLeft=Vector2.new(44,87);local dimensions=Vector2.new(260,248);chart.Canvas._AbsolutePosition=topLeft;chart.Canvas._AbsoluteSize=dimensions
  local point=topLeft+Vector2.new(u*dimensions.X,v*dimensions.Y)
  local event={UserInputType=if mode=='Touch'then Enum.UserInputType.Touch else Enum.UserInputType.MouseButton1,KeyCode={Name='Unknown'},Position=Vector3.new(point.X,point.Y,0)}
  chart.Hit.InputBegan:Fire(event);chart.Hit.Activated:Fire(event)
 end
 local chartPin=ui.Actions.getWaypoint();check(chartPin and math.abs(chartPin.Position.X-target2.X)<.05 and math.abs(chartPin.Position.Z-target2.Z)<.05,'native chart pointer/pad picks exact world XZ (no double inset)')
 check(#R.SubAction.Messages==beforeSelect and #R.AquariumAction.Messages==beforeSelectOwner and f.CarrierRoot.CFrame==beforeSelectRoot,'actual chart interaction is local-only')
 if mode=='Keyboard'then
  local rectP,rectS=chart.Canvas.AbsolutePosition,chart.Canvas.AbsoluteSize;local pt=rectP+Vector2.new(u*rectS.X,v*rectS.Y)
  local function click()local event={UserInputType=Enum.UserInputType.MouseButton1,KeyCode={Name='Unknown'},Position=Vector3.new(pt.X,pt.Y,0)};chart.Hit.InputBegan:Fire(event);chart.Hit.Activated:Fire(event)end
  click();check(ui.Actions.getWaypoint()==nil,'actual mouse double-click same accepted pin clears')
  click();check(ui.Actions.getWaypoint()~=nil,'third mouse click makes a fresh waypoint')
  f.Input.InputBegan:Fire(key('Delete'),false);check(ui.Actions.getWaypoint()==nil,'keyboard Delete clears local chart pin');click();check(ui.Actions.getWaypoint()~=nil,'new explicit click after Delete works')
 end
 if mode=='Keyboard'then local m=key(p.ControlBindings.Map);f.Input.InputBegan:Fire(m,false);f.Input.InputEnded:Fire(m)
 elseif mode=='Gamepad'then f.Input.InputBegan:Fire({UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonB,Position=Vector3.zero},false)
 else ui.Close.Object.Activated:Fire()end
 check(ui.Model.Panel==nil and ui.MapChart==nil and flight.Enabled and ((ui.Layout.VoyageHud and ui.Layout.MapMini~=nil and ui.MapMiniView and ui.MapMiniView.Visible)or not ui:isMapOpen()),'actual control closes expanded chart and restores input and eligible automatic mini')
 check(ui.Actions.getWaypoint()~=nil,'closing chart preserves local chosen pin')
 if mode=='Touch'then
  local stick=ui.Joysticks.LeftStick;check(stick and stick.Object.Visible,'real movement joystick visible')
  stick.Object._AbsolutePosition=Vector2.new(40,590);stick.Object._AbsoluteSize=Vector2.new(100,100)
  local center=Vector2.new(90,640);local touch={UserInputType=Enum.UserInputType.Touch,KeyCode={Name='Unknown'},Position=Vector3.new(center.X,center.Y,0)}
  stick.Object.InputBegan:Fire(touch);check(stick.X==0 and stick.Y==0,'centered touch is exactly neutral despite nonzero safe inset')
  touch.Position=Vector3.new(center.X+19,center.Y-19,0);f.Input.InputChanged:Fire(touch,false);f.Tick(.06)
  local q=R.SubInput.Messages[#R.SubInput.Messages][1];check(math.abs(q.Surge-.5)<.02 and math.abs(q.Strafe-.5)<.02,'actual touch diagonal sends correct positive normalized axes')
  f.Input.InputEnded:Fire(touch);f.Tick(.06);local q2=R.SubInput.Messages[#R.SubInput.Messages][1];check(q2.Surge==0 and q2.Strafe==0,'touch release clears actual motion axes')
 end
 if mode=='Keyboard'then
  f.Input.InputBegan:Fire(key(p.ControlBindings.Forward),false);f.Tick(.06);local sentInput=R.SubInput.Messages[#R.SubInput.Messages];check(sentInput and sentInput[1].Surge==1,'physical key reaches actual bounded flight input');f.Input.InputEnded:Fire(key(p.ControlBindings.Forward));f.Tick(.06)
  check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0,'key release clears axis')
 end
 -- Accepted crash/new expedition clears local chart state even if the
 -- same carrier generation is reused. No movement/action request follows.
 local crash=state(3,'Crash',exp);crash.Hull=0;crash.CrashSequence=1;crash.CrashEndsAt=f.Now()+2.4
 R.SubState.OnClientEvent:Fire(crash);check(ui.Actions.getWaypoint()==nil and ui.Actions.getNavigationState()==nil and not ui:isMapOpen() and not ui:open('Map',true),'crash clears waypoint/overlay and denies any chart re-open')
 R.SubState.OnClientEvent:Fire(state(4,'Docked',exp));R.SubState.OnClientEvent:Fire(state(5,'Flight','sub-entry:trip:2'));check(ui.Actions.getWaypoint()==nil,'same vehicle new trip no stale waypoint')
 f.Script.Destroying:Fire();check(not ui.Live and not flight.Started and capture.Dead and f.Handle.Rig.Dead,'entry teardown recovers all owners');check(f.Gui:GetAttribute('TT_SubmarineClientReady')==nil,'ready flag cleared');check(f.Gui.ScreenOrientation==Enum.ScreenOrientation.Sensor,'local teardown restores original orientation preference');check(f.Run.Heartbeat:Count()==0 and f.Run.RenderStepped:Count()==0 and next(f.Run.RenderBindings)==nil,'no retained frame listeners')
 for k in pairs(f.Started)do check(f.Stopped[k]==1,'exactly one presentation stop '..k)end
 check(f.World:FindFirstChild('TT_V12LocalRoute')==nil,'local marker teardown')
end
do
-- Appended independent actual accepted profile/remap scenario, using the real
-- LocalScript native-shaped fixture above and real ProfileStore/AquariumService.
local P=NativeRequire('../src/aquarium/AquariumProfile')
local C=NativeRequire('../src/aquarium/AquariumCatalog')
local A=NativeRequire('../src/aquarium/AquariumService')
local S=NativeRequire('../src/aquarium/ProfileStore')
local now=1000;local db={Rows={},Writes=0};local serial=0
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local r=fn(P.Copy(self.Rows[k]));if not r then return nil end;self.Rows[k]=P.Copy(r);self.Writes+=1;if self.After then self.After=false;error('simulated after-write lost owner acknowledgment')end;return P.Copy(r)end
local raw=P.New(7,now,{Version=1,Status='Complete'});raw.ControlBindings={Forward='M',Reverse='S',StrafeLeft='A',StrafeRight='D',Rise='Space',Dive='LeftControl',RollLeft='Q',RollRight='E',ReLevel='X',SearchLight='L',CaptureToggle='LeftShift',Sonar='I',Ability='F',Menu='K'};raw.Preferences.GamepadPreset='Southpaw';raw.Preferences.ReducedMotion=true;raw.Preferences.HighContrast=true;raw.Preferences.HudScale=1.15;db.Rows.User_7={Data=P.Copy(raw)}
local store=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()serial+=1;return 'real-entry-review-'..serial end,JobId='real-entry-review',LegacyReader=function()error('existing source must not re-read old archive')end})
local service=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function(uid,action)return uid==7 and (action=='RemapControl'or action=='ResetControls'or action=='UpdatePreferences')end,IsDocked=function()return true end,CanCapture=function()return false end})
local admitted,ad=service:Admit(7);check(admitted,tostring(ad));local private=service:GetOwnerState(7);check(private.ControlBindings.Forward=='M'and private.ControlBindings.Menu=='K'and private.ControlBindings.Map~='M'and C.ValidBindings(private.ControlBindings),'real durable migrated DTO custom M survives');local oldMap=private.ControlBindings.Map
local f=fixture('Keyboard',true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local flight=f.Handle.SubmarineClientController
R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(private);check(flight.Bindings.Forward=='M'and flight.Bindings.Menu=='K'and flight.Bindings.Map==oldMap,'real accepted profile applies exact remapped keyboard map');check(flight.GamepadPreset=='Southpaw'and ui.Settings.HighContrast==true and ui.Settings.HudScale==1.15,'actual persisted accessibility preferences applied')
check(ui:open('Settings',true),'actual Settings modal opens');check(flight.Context=='InteractionModal' and not flight.Enabled,'settings neutralizes input')
local function rowButton(name,label)
 local found=ui.Body and ui.Body:FindFirstChild(name,true);check(found~=nil,'real SETTINGS row '..name)
 local b=found:FindFirstChild('Action',true);check(b and b:IsA('GuiButton'),'actual Settings action '..name);check(b.Size.Y.Offset>=44,'touch target at least 44px '..name)
 local has=false;for _,e in ipairs(found:GetDescendants())do if e:IsA('TextLabel')and e.Text==label then has=true end end;check(has,'actual key text '..label..' visible in '..name);return b
end
local change=rowButton('Map',oldMap);rowButton('Menu','K');rowButton('Forward','M')
local requests=#R.AquariumAction.Messages;local subActions=#R.SubAction.Messages;local captures=#f.Handle.Capture.Requests
change.Activated:Fire();f.Input.InputBegan:Fire(key('M'),false);f.Input.InputEnded:Fire(key('M'))
check(#R.AquariumAction.Messages==requests+1,'exact real keyboard remap request from widget');local command=R.AquariumAction.Messages[#R.AquariumAction.Messages][1];check(command.Action=='RemapControl'and command.Payload.Action=='Map'and command.Payload.Key=='M'and command.Generation==ad.Generation and command.Sequence==private.NextSequence,'real central request exact action/generation/sequence');check(#R.SubAction.Messages==subActions and #f.Handle.Capture.Requests==captures and ui.Model.Panel=='Settings','rebind key never activates flight/map/capture')
check(flight.Bindings.Map==oldMap and flight.Bindings.Forward=='M','no optimistic physical input remap')
db.After=true;local pending=service:ApplyOwner(7,command);check(not pending.Ok and pending.Reason=='SavePending','actual durable write with lost ack');R.AquariumOwnerResult.OnClientEvent:Fire(pending);check(ui.Model.Pending and flight.Bindings.Map==oldMap,'pending confirmation retains actual old physical binding');rowButton('Map',oldMap)
f.Tick(2);ui:retryOwner();local retry=R.AquariumAction.Messages[#R.AquariumAction.Messages][1];check(retry.RequestId==command.RequestId and retry.Sequence==command.Sequence and retry.Payload.Key=='M','actual same request retry')
local confirmed=service:ApplyOwner(7,retry);check(confirmed.Ok and confirmed.Result.SwappedAction=='Forward'and confirmed.Result.SwappedKey==oldMap,'actual committed exact atomic swap');R.AquariumOwnerResult.OnClientEvent:Fire(confirmed);check(ui.Model.Pending==nil and flight.Bindings.Map=='M'and flight.Bindings.Forward==oldMap and flight.Bindings.Menu=='K','confirmed owner receipt updates physical input once');rowButton('Map','M');rowButton('Forward',oldMap);rowButton('Menu','K')
-- Delayed old accepted state or duplicate receipt cannot restore old controls.
local stale=P.Copy(private);R.AquariumOwnerState.OnClientEvent:Fire(stale);check(flight.Bindings.Map=='M'and flight.Bindings.Forward==oldMap,'stale profile cannot restore prior controls');R.AquariumOwnerResult.OnClientEvent:Fire(confirmed);check(flight.Bindings.Map=='M','duplicate confirmed receipt not replayed as new mapping')
ui:open(nil,true);local exp='sub-entry:trip:1';R.SubState.OnClientEvent:Fire(state(2,'Flight',exp));check(flight.Context~='InteractionModal'and flight.Enabled,'actual settings close restores accepted input')
-- Old Map fallback now controls the mapped movement action, not the chart.
f.Input.InputBegan:Fire(key(oldMap),false);f.Tick(.06);check(flight.Sources.Surge and flight.Sources.Surge['Key_'..oldMap]==1,'previous Map key now real Forward source after swap');f.Input.InputEnded:Fire(key(oldMap));check(not flight.Sources.Surge['Key_'..oldMap],'actual movement release neutral')
local beforeMap=#R.SubAction.Messages;local beforeCapture=#f.Handle.Capture.Requests;local beforeOwner=#R.AquariumAction.Messages
f.Input.InputBegan:Fire(key('M'),false);f.Input.InputEnded:Fire(key('M'))
check(not flight.Sources.Surge or not flight.Sources.Surge.Key_M,'confirmed Map key no longer generates Forward movement');check(#R.SubAction.Messages==beforeMap and #f.Handle.Capture.Requests==beforeCapture and #R.AquariumAction.Messages==beforeOwner,'map opening is local only, no gameplay or owner request')
-- Ensure the actual Map controller shows either the explicitly requested
-- compact map or the chart fallback, rather than accepting a silent dead key.
local mapShown=ui:isMapOpen() and ui.Model.Panel=='Map'
check(mapShown,'confirmed physical key actually opens map or chart');f.Input.InputBegan:Fire(key('M'),false);f.Input.InputEnded:Fire(key('M'))
ui:open(nil,true);check(ui:open('Settings',true),'reopen settings with exact new map');local resetRow=ui.Body:FindFirstChild('Restore original keys',true);check(resetRow~=nil,'actual reset controls row');resetRow:FindFirstChild('Action',true).Activated:Fire();local reset=R.AquariumAction.Messages[#R.AquariumAction.Messages][1];check(reset.Action=='ResetControls','actual reset controls owner command');local ack=service:ApplyOwner(7,reset);check(ack.Ok);R.AquariumOwnerResult.OnClientEvent:Fire(ack);check(flight.Bindings.Map=='M'and flight.Bindings.Menu=='T'and flight.Bindings.Forward=='W','actual confirmed reset control map restored');rowButton('Map','M');rowButton('Menu','T');rowButton('Forward','W')
f.Script.Destroying:Fire();check(not ui.Live and not flight.Started,'actual teardown')
end
do
-- Actual compact touch/gamepad controls through current production LocalScript.
local P=NativeRequire('../src/aquarium/AquariumProfile')
local RDomain=NativeRequire('../src/aquarium/AquariumRules')
local MapRules=NativeRequire('../src/overhaul_ui/OverhaulUIMapRules')
local function namedCount(root,name)local n=0;for _,e in ipairs(root:GetDescendants())do if e.Name==name then n+=1 end end;return n end
local function gamepad(k)return {UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode[k],Position=Vector3.zero}end
for _,trial in ipairs({{Mode='Touch',W=320,H=590},{Mode='Touch',W=900,H=400},{Mode='Gamepad',W=320,H=590}})do
 local f=fixture(trial.Mode,true,nil,nil,Vector2.new(trial.W,trial.H));local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local flight=f.Handle.SubmarineClientController;local capture=f.Handle.Capture
 local raw=P.New(7,1000);raw.Preferences.HighContrast=true;raw.Preferences.HudScale=1.15;raw.Preferences.ReducedMotion=true
 local exp='sub-entry:trip:1';local got,fish=RDomain.SecureSpecimen(raw,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',1000,nil,'ui-entry-world:7:2:trip:1');check(got,'actual unpaid starter profile catches')
 local p=RDomain.View(raw,1000);p.Generation=1;p.PlotId='Plot01';local v=state(1,'Flight',exp);v.DockId='Plot01'
 R.SubState.OnClientEvent:Fire(v);R.AquariumOwnerState.OnClientEvent:Fire(p)
 check(ui.Model.Private and ui.Model.Vehicle and ui.Model.Vehicle.Phase=='Flight','accepted actual starter owner state');check(ui.Model.Panel==nil and ui.MapChart==nil,'expanded chart initially hidden')
 local initialActions=#R.SubAction.Messages;local initialOwner=#R.AquariumAction.Messages;local initialCapture=#capture.Requests;local ownRoot=f.CarrierRoot.Position;local char=f.Root.Position
 if trial.Mode=='Touch'and trial.W==320 then
  check(ui.Layout.Map==nil,'narrow touch has no unsafe direct map clutter');check(not ui.Widgets.More.Visible and not ui.Widgets.Wallet.Visible,'no persistent at-sea menu dots or wallet')
  if ui.MapMiniView and ui.MapMiniView.Visible then ui.MapMiniView.Hit.Activated:Fire()else check(ui.Buttons.FlightMenu.Object.Visible and ui.Buttons.FlightMenu.Object.Size.Y.Offset>=44,'actual fallback MENU clear thumb target');ui.Buttons.FlightMenu.Object.Activated:Fire()end
 elseif trial.Mode=='Touch'then
  check(ui.Layout.MapMini~=nil and ui.MapMiniView and ui.MapMiniView.Visible and ui:isMapOpen(),'landscape touch minimap now visible by default');check(ui.MapMiniView.Hit.Size.X.Offset>=44 or ui.Layout.MapMini.W>=44,'minimap safe whole hit area');ui.MapMiniView.Hit.Activated:Fire()
 else
  f.Input.InputBegan:Fire(gamepad('ButtonSelect'),false);f.Input.InputEnded:Fire(gamepad('ButtonSelect'))
 end
 if ui.Model.Panel=='More'then local button=ui.Body:FindFirstChild('Map',true);check(button and button:IsA('GuiButton')and button.Selectable,'Map in actual More route');check(button.Size.Y.Offset>=44,'More Map target thumb sized');button.Activated:Fire()end
 check(ui.Model.Panel=='Map'and ui.MapChart and ui.MapChart.Visible,'actual full chart reached '..trial.Mode);check(flight.Context=='InteractionModal'and not flight.Enabled,'chart suppresses actual flight control');local chart=ui.MapChart
 check(namedCount(ui.Screen,'NavigationChart')==1 and namedCount(ui.Screen,'WaypointCanvas')==1 and namedCount(ui.Screen,'ClearWaypoint')==0,'one chart, one input; no redundant Clear panel')
 if trial.Mode=='Gamepad'then
  check(f.GuiService.SelectedObject==chart.Hit,'actual chart focus lands on usable canvas');chart.Hit.SelectionGained:Fire();local u=chart.Cursor.U;f.Input.InputBegan:Fire(gamepad('DPadRight'),true);check(chart.Cursor.U>u,'actual dpad moves focus cursor without vehicle input');chart.Hit.Activated:Fire()
 else
  local desired=Vector3.new(245,-12,95);local u,v0=MapRules.Project(chart.Bounds,desired);local a=chart.Canvas.AbsolutePosition;local s=chart.Canvas.AbsoluteSize
  local input={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.new(a.X+u*s.X,a.Y+v0*s.Y,0)}
  chart.Hit.InputBegan:Fire(input);chart.Hit.Activated:Fire(input)
 end
 local mark=ui.Actions.getWaypoint();check(mark and typeof(mark.Position)=='Vector3','actual touch/gamepad waypoint stored locally '..trial.Mode)
 check(#R.SubAction.Messages==initialActions and #R.AquariumAction.Messages==initialOwner and #capture.Requests==initialCapture and f.CarrierRoot.Position==ownRoot and f.Root.Position==char,'waypoint path has no remote mutation or teleport')
 local chosen=mark.Position;local chartRef=ui.MapChart;for _=1,3 do ui:refreshModal();f.Tick(.18)end;check(ui.MapChart==chartRef and namedCount(ui.Screen,'NavigationChart')==1,'live chart updates preserve same canvas, no duplicate')
 if trial.Mode=='Touch'then
  -- Invalid land tap cannot clear or replace valid water waypoint. Drag on
  -- the chart is deliberately not interpreted as an accidental waypoint.
  local u,v0=MapRules.Project(chart.Bounds,f.WorldConfig.Island.Center);local a=chart.Canvas.AbsolutePosition;local s=chart.Canvas.AbsoluteSize
  local input={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.new(a.X+u*s.X,a.Y+v0*s.Y,0)};chart.Hit.InputBegan:Fire(input);chart.Hit.Activated:Fire(input);check(ui.Actions.getWaypoint().Position==chosen,'invalid land tap retains exact previous mark')
  local start={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.new(10,12,0)};local finish={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.new(80,90,0)};chart.Hit.InputBegan:Fire(start);chart.Hit.Activated:Fire(finish);check(ui.Actions.getWaypoint().Position==chosen,'drag ignored')
  local wu,wv=MapRules.Project(chart.Bounds,chosen);local point=Vector3.new(a.X+wu*s.X,a.Y+wv*s.Y,0)
  local first={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=point}
  chart.Hit.InputBegan:Fire(first);chart.Hit.Activated:Fire(first);check(ui.Actions.getWaypoint()and ui.Actions.getWaypoint().Position==chosen,'first same-pin tap after invalid/drag reset keeps marker')
  local second={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.ButtonA,Position=point}
  chart.Hit.InputBegan:Fire(second);chart.Hit.Activated:Fire(second);check(ui.Actions.getWaypoint()==nil,'actual double-tap same accepted pin clears locally');ui.Close.Object.Activated:Fire()
 else
  f.Input.InputBegan:Fire(gamepad('ButtonX'),true);check(ui.Actions.getWaypoint()==nil,'actual gamepad X clears local mark');f.Input.InputBegan:Fire(gamepad('ButtonB'),false)
 end
 check(ui.Model.Panel==nil and ui.MapChart==nil and chart.Destroyed and namedCount(ui.Screen,'NavigationChart')==0,'actual close destroys chart and restores UI');check(flight.Context~='InteractionModal'and flight.Enabled,'controls restore after chart close')
 -- Actual read-only specimen/cargo screens open and release their bounded
 -- previews with no new paid assets, purchase or mutation. Glyph fallback is
 -- intentional in this fixture (no approved native specimen imports).
 check(ui:open('Index',true),'actual index screen opened');local function viewportCount()local n=0;for _,x in ipairs(ui.Screen:GetDescendants())do if x:IsA('ViewportFrame')then n+=1 end end;return n end
 local function discoveredTile()return assert(ui.Body:FindFirstChild('Discovery_PEBBLEFIN',true),'actual accepted discovered gallery card')end
 local tile=discoveredTile();local hit=assert(tile:FindFirstChild('InspectDiscovery'));check(hit:IsA('TextButton')and hit.Active and hit.Size==UDim2.fromScale(1,1),'entire actual discovered picture tile is accessible')
 check(tile:FindFirstChild('CollectionArtwork_PEBBLEFIN',true)~=nil and tile:FindFirstChild('CollectionImage_PEBBLEFIN',true)==nil,'missing imported artwork stays explicit native fallback')
 local unknown=assert(ui.Body:FindFirstChild('Undiscovered_2',true));check(unknown:FindFirstChild('UnknownArtwork')~=nil and unknown:FindFirstChild('InspectDiscovery')==nil,'unknown card cannot activate or reveal species')
 local previews=f.AddFixture(f.Templates,'Folder','CollectionPreviews');local picture=f.AddFixture(previews,'ImageLabel','PEBBLEFIN');picture.Image='rbxassetid://123';picture:SetAttribute('TT_VerifiedCollectionPreview',true)
 ui:refreshModal();tile=discoveredTile();check(tile:FindFirstChild('CollectionImage_PEBBLEFIN',true)~=nil,'verified exact holder renders actual picture node')
 hit=tile:FindFirstChild('InspectDiscovery');hit.Activated:Fire();check(ui.IndexSelectedSpecies=='PEBBLEFIN'and ui.Body:FindFirstChild('DiscoveryDetail',true)~=nil,'actual gallery whole-card activation opens exact discovered detail')
 check(viewportCount()<=1,'index selected detail bounded native preview');ui:refreshModal();ui:refreshModal();check(viewportCount()<=1,'index refresh no duplicate preview')
 local back=assert(ui.Body:FindFirstChild('CloseDiscovery',true));back.Activated:Fire();check(ui.IndexSelectedSpecies==nil and discoveredTile()~=nil,'actual Back restores picture grid')
 check(#R.SubAction.Messages==initialActions and #R.AquariumAction.Messages==initialOwner and #capture.Requests==initialCapture,'gallery browse and inspection do not mutate gameplay');ui:open(nil,true)
 check(ui:open('Inventory',true),'actual sealed-cargo panel opened at sea');check(not ui.Model:canOwnerAction('Sell',{SpecimenId=fish.SpecimenId,Confirm=true})and viewportCount()<=1,'cargo read-only with bounded preview');ui:open(nil,true)
 -- During actual retriever busy state map must automatically close or stay
 -- unavailable. Existing map controls never interrupt active capture.
 if trial.Mode=='Touch'and ui.MapMiniView and ui.MapMiniView.Visible then ui.MapMiniView.Hit.Activated:Fire()elseif trial.Mode=='Touch'and ui.Layout.Map then ui.Buttons.Map.Object.Activated:Fire()else ui:open('Map',true)end;check(ui:isMapOpen(),'map can reopen once')
 local cap=state(2,'Capture',exp);cap.DockId='Plot01';R.SubState.OnClientEvent:Fire(cap);capture:Emit({SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='RETRIEVING',Creatures={},Saving=true});check(not ui:isMapOpen()and not ui:open('Map',true),'retrieving blocks chart and clears local overlay')
 if trial.Mode=='Touch'and trial.H>trial.W then f.Gui.ScreenOrientation=Enum.ScreenOrientation.Portrait end -- another owner now has a newer preference
 f.Script.Destroying:Fire();check(not ui.Live and not flight.Started and f.Run.Heartbeat:Count()==0 and f.Run.RenderStepped:Count()==0,'real teardown releases all connections')
 if trial.Mode=='Touch'and trial.H>trial.W then check(f.Gui.ScreenOrientation==Enum.ScreenOrientation.Portrait,'teardown does not overwrite another owner newer orientation')end
 print('Actual compact '..trial.Mode..' '..trial.W..'x'..trial.H..(if trial.H>trial.W and trial.Mode=='Touch'then ' transient rotation fallback'else '')..': map route, real selection/clear/close, input safety, bounded collection PASS')
end

end
do
 local P=NativeRequire('../src/aquarium/AquariumProfile')
 local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local Domain=NativeRequire('../src/aquarium/AquariumConstructionDomain')
 local domain=Domain.new({PricingApprovalSHA256=Domain.SourceSHA256})
 for _,size in ipairs({Vector2.new(320,590),Vector2.new(900,400),Vector2.new(1366,768)})do
  local f=fixture(if size.X<1000 then 'Touch' else 'Keyboard',true,nil,nil,size)
  local R=f.Remotes;local ui=f.Handle.OverhaulUIController
  local p=P.New(7,1000,nil,domain)
  local function send(rev)
   local dto=Rules.View(p,1010,domain);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=rev
   R.AquariumOwnerState.OnClientEvent:Fire(dto);f.Tick(.55)
  end
  local function click()ui.Buttons.Objective.Object.Activated:Fire()end
  R.SubState.OnClientEvent:Fire(state(1,'Docked'))
  R.AquariumPlotsState.OnClientEvent:Fire({{PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=10,Occupied=true,Name='My aquarium'}})
  local dock=f.WorldModel.BoardingPoint
  f.Root.Position=dock.Position
  for i,milestone in ipairs({'Boarded','Moved','Sonar'})do
   assert(Rules.Milestone(p,milestone,if i==3 then 'PEBBLEFIN' else true,1000+i))
   send(9+i)
   local step=({'Move','Sonar','Capture'})[i]
   local cue=ui.Model:guidance(ui.Input,f.Now(),ui.Catalog)
   local before=#R.SubAction.Messages
   local label=ui.Buttons.Objective.Text.Text
   click()
   print('reboard',size.X,size.Y,step,label,cue and cue.Widget,#R.SubAction.Messages-before,ui.Model.Panel)
   check(ui.Model.Panel==nil and ui:_objective()=='BOARD YOUR SUB','unfinished dive must reboard instead of opening quests')
   check(cue and cue.Widget=='Primary' and label:find('BOARD') and ui.Model:tutorial().Id==step,'reboard cue and saved progress')
   if i==1 then check(#R.SubAction.Messages==before+1,'objective actually boards')end
  end
  R.SubState.OnClientEvent:Fire(state(2,'Flight','sub-entry:trip:1'));f.Tick(.26)
  check(ui:_objective()=='CATCH A FISH','resume original capture in flight')
  assert(Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',1005))
  assert(Rules.Unload(p,1006))
  R.SubState.OnClientEvent:Fire(state(3,'Docked'))
  local plot=f.WorldModel.Plots.Plot01;local marker=plot.Markers.AquariumContractor
  f.Root.Position=f.WorldConfig.GetPlot('Plot01').Position+Vector3.new(20,3,0)
  send(13)
  local cue=ui.Model:guidance(ui.Input,f.Now(),ui.Catalog)
  local label=ui.Buttons.Objective.Text.Text
  check(ui.Model:tutorial().Id=='Choose' and ui:_objective()=='BUILD YOUR TANK' and label:find('BUILD'),'unbuilt starter tank label')
  check(cue and cue.Target=='Merchant' and cue.TargetId=='AquariumContractor','guide own contractor')
  local requests=#R.MerchantOpen.Messages;local writes=#R.AquariumAction.Messages
  click();f.Tick(.55)
  local route=f.World:FindFirstChild('TT_V12LocalRoute')
  check(route and (route.Position-marker.Position-Vector3.new(0,3,0)).Magnitude<.01 and #R.MerchantOpen.Messages==requests,'far away only routes')
  f.Root.Position=marker.Position;f.Tick(.55)
  local actor=f.Player.Character.Humanoid
  actor.Health=0;f.Tick(.55);click()
  check(#R.MerchantOpen.Messages==requests and not ui.Model:guidance(ui.Input,f.Now(),ui.Catalog),'dead actor')
  actor.Health=100;f.Tick(.55)
  local ctx=ui.Model.Context
  ui.Model:setContext({OwnPlot=true,NearMerchantUnavailableId='AquariumContractor'})
  check(not ui:_openObjective() and not ui.Model:guidance(ui.Input,f.Now(),ui.Catalog),'unavailable merchant')
  ui.Model:setContext(ctx)
  plot:SetAttribute('PlotGeneration',2);click();f.Tick(.55)
  check(#R.MerchantOpen.Messages==requests and not route.RouteMarker.Enabled,'stale generation')
  plot:SetAttribute('PlotGeneration',1);plot:SetAttribute('OwnerUserId',8);f.Tick(.55);click()
  check(#R.MerchantOpen.Messages==requests,'other owner')
  plot:SetAttribute('OwnerUserId',7);f.Tick(.55)
  marker.Parent=nil;click();f.Tick(.55)
  check(#R.MerchantOpen.Messages==requests and not route.RouteMarker.Enabled,'lost marker')
  marker.Parent=plot.Markers;f.Tick(.55)
  click();click()
  check(#R.MerchantOpen.Messages==requests+1 and ui.Model.Panel==nil,'one request before greeting')
  local talk=R.MerchantOpen.Messages[requests+1][1]
  check(talk.MerchantId=='AquariumContractor' and talk.Generation==1,'own contractor request')
  R.MerchantState.OnClientEvent:Fire({WorldSessionId='ui-entry-world',OwnerUserId=7,PlotId='Plot01',Generation=1,Revision=1,Accepted=true,ActiveMerchantId='AquariumContractor',NearMerchantId='AquariumContractor',MerchantExpiresAt=f.Now()+90})
  check(ui.Model.Panel=='Build' and #R.AquariumAction.Messages==writes,'accepted contractor opens without purchase')
  check(not ui:_openObjective() and not ui.Model:guidance(ui.Input,f.Now(),ui.Catalog),'modal owns input')
  print('construction',size.X,size.Y,label,cue.TargetId,'one request, zero purchases')
  f.Script.Destroying:Fire()
 end
end
do
 -- Real post-tutorial aquarium objective callbacks use existing physical
 -- contractor/register markers and original owner/merchant authority. No
 -- direct panel purchase, invented position, auto collection from distance.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local f=fixture('Keyboard',true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController
 local raw=P.New(7,1000);local exp='ui-entry-world:7:2:trip:31'
 local ok,fish=Rules.SecureSpecimen(raw,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',1000,nil,exp);check(ok,'actual found specimen')
 check(Rules.Unload(raw,1000,exp),'actual normal unload');check(Rules.ApplyOwner(raw,'Exhibit',{SpecimenId=fish.SpecimenId,TankId='TankStarterA'},1000),'actual exhibited specimen')
 check(Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'actual allowed post-catch tutorial skip')
 local function acceptedProfile(rev,time)local dto=Rules.View(raw,time);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=rev;return dto end
 R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(acceptedProfile(10,1000))
 R.AquariumPlotsState.OnClientEvent:Fire({{PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=10,Occupied=true,Name='My aquarium'}})
 local plot=f.WorldModel.Plots.Plot01;local marker=plot.Markers.AquariumContractor;local register=plot.Markers.Register
 local center=f.WorldConfig.GetPlot('Plot01').Position;f.Root.Position=center+Vector3.new(20,3,0);f.Tick(.26)
 check(ui.Model:mode()=='Aquarium'and ui.Model.Context.OwnPlot and not ui.Model.Context.NearMerchantId,'actual same-owner aquarium context away from merchant/register')
 check(ui.WalletText.Text=='15.0K' and ui.WalletRate.Text=='+10/s','real starter wallet and public exhibit average')
 local galleryBefore=#R.AquariumAction.Messages
 check(ui:open('Animals',true),'actual owner aquarium collection opens');local specimenTile=assert(ui.Body:FindFirstChild(fish.SpecimenId,true));local specimenHit=assert(specimenTile:FindFirstChild('Details'));check(specimenHit:IsA('TextButton')and specimenHit.Active and specimenHit.Size==UDim2.fromScale(1,1),'actual whole aquarium specimen card activates')
 specimenHit.Activated:Fire();check(ui.Model.SelectedSpecimen==fish.SpecimenId and ui.Body:FindFirstChild('SpecimenDetail_'..fish.SpecimenId,true)~=nil,'actual exact owned specimen detail selected')
 local closeSpecimen=assert(ui.Body:FindFirstChild('CloseSpecimen',true));closeSpecimen.Activated:Fire();check(ui.Model.SelectedSpecimen==nil and ui.Body:FindFirstChild(fish.SpecimenId,true)~=nil,'actual Back restores owned collection cards')
 check(#R.AquariumAction.Messages==galleryBefore,'owner gallery inspection cannot automatically sell or exhibit');ui:open(nil,true)
 check(ui:_objective()=='UNLOCK REEF WING'and ui.Buttons.Objective.Object.Visible,'real aquarium build objective shown after tutorial')
 local ownerBefore=#R.AquariumAction.Messages;local merchantBefore=#R.MerchantOpen.Messages
 ui.Buttons.Objective.Object.Activated:Fire();f.Tick(.26)
 local route=f.World:FindFirstChild('TT_V12LocalRoute');check(route and (route.Position-marker.Position-Vector3.new(0,3,0)).Magnitude<.01,'actual unlock objective marks own contractor')
 check(ui.Model.Panel==nil and #R.MerchantOpen.Messages==merchantBefore and #R.AquariumAction.Messages==ownerBefore,'no distant merchant or purchase bypass')
 f.Root.Position=marker.Position;f.Tick(.26);check(ui.Model.Context.NearMerchantId=='AquariumContractor','actual physical own contractor reached')
 ui.Buttons.Objective.Object.Activated:Fire();local talk=R.MerchantOpen.Messages[#R.MerchantOpen.Messages][1]
 check(#R.MerchantOpen.Messages==merchantBefore+1 and talk.MerchantId=='AquariumContractor' and talk.Generation==1 and ui.Model.Panel==nil,'near explicit objective uses existing strict merchant request then waits')
 R.MerchantState.OnClientEvent:Fire({WorldSessionId='ui-entry-world',OwnerUserId=7,PlotId='Plot01',Generation=1,Revision=1,Accepted=true,ActiveMerchantId='AquariumContractor',NearMerchantId='AquariumContractor',MerchantExpiresAt=f.Now()+90})
 check(ui.Model.Panel=='Build'and #R.AquariumAction.Messages==ownerBefore,'only accepted real contractor response opens build, no spend')
 local choice=ui.Body:FindFirstChild('Choice_shop',true)
 check(choice and ui.Conversation.Id=='AquariumContractor','accepted greeting before builder')
 choice.Activated:Fire()
 check(ui.Conversation.Browsing and not ui.Body:FindFirstChild('Choice_shop',true) and #R.AquariumAction.Messages==ownerBefore,'browse without spending')
 ui:open(nil,true);f.Root.Position=center+Vector3.new(20,3,0);f.Tick(180)
 local collected=acceptedProfile(11,f.Now());check(collected.Aquarium.UnclaimedCoins>0,'actual exhibit income accrued through real profile rules')
 R.AquariumOwnerState.OnClientEvent:Fire(collected);check(ui:_objective()=='COLLECT INCOME'and not ui.Model.Context.NearRegister,'actual earned income objective away from register')
 ui.Buttons.Objective.Object.Activated:Fire();f.Tick(.26)
 check((route.Position-register.Position-Vector3.new(0,3,0)).Magnitude<.01 and #R.AquariumAction.Messages==ownerBefore,'actual income objective routes register, no distant collect')
 f.Root.Position=register.Position;f.Tick(.26);check(ui.Model.Context.NearRegister,'actual exact register range reached')
 ui.Buttons.Objective.Object.Activated:Fire();local collect=R.AquariumAction.Messages[#R.AquariumAction.Messages][1]
 check(#R.AquariumAction.Messages==ownerBefore+1 and collect.Action=='CollectIncome'and collect.Generation==1 and next(collect.Payload)==nil,'explicit actual objective uses existing exact CollectIncome request when near')
 check(ui.Model.Private.Coins==collected.Coins,'no optimistic coin credit')
 f.Script.Destroying:Fire()
end

do
 -- The ordinary at-sea objective is deliberately not a permanent HUD; its
 -- route handler still resolves the actual home berth if explicitly invoked.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local f=fixture('Keyboard',true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController
 local raw=P.New(7,1000);local exp='ui-entry-world:7:2:trip:32'
 check(Rules.SecureSpecimen(raw,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',1000,nil,exp),'actual sealed current cargo')
 check(Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'actual tutorial skipped after first catch')
 local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
 local flight=state(1,'Flight',exp);flight.Position=Vector3.new(300,-12,100);flight.Pose=CFrame.new(flight.Position)
 f.CarrierRoot.CFrame=flight.Pose;R.SubState.OnClientEvent:Fire(flight);R.AquariumOwnerState.OnClientEvent:Fire(dto)
 check(ui:_objective()=='BRING IT HOME','actual partial cargo return context')
 local subBefore=#R.SubAction.Messages;local ownerBefore=#R.AquariumAction.Messages
 check(ui:_openObjective(),'existing explicit return callback')
 local waypoint=ui.Actions.getWaypoint();check(waypoint and waypoint.Position==flight.DockPosition and #R.SubAction.Messages==subBefore and #R.AquariumAction.Messages==ownerBefore,'actual home berth route only, not teleport or purchase')
 check(not ui.Widgets.Objective.Visible and not ui.Root:FindFirstChild('HomeDock',true),'ordinary objective hidden; no additional permanent Home button')
 ui.Actions.clearWaypoint();check(not ui.Widgets.More.Visible and not ui.Widgets.Wallet.Visible,'desktop voyage has no persistent More or wallet')
 local menu=key(dto.ControlBindings.Menu);f.Input.InputBegan:Fire(menu,false);f.Input.InputEnded:Fire(menu);local home=ui.Body:FindFirstChild('HomeDock',true)
 check(ui.Model.Panel=='More'and home and home:IsA('GuiButton')and home.Size.Y.Offset>=44,'one existing menu direct Home dock action for partial cargo')
 home.Activated:Fire();local direct=ui.Actions.getWaypoint();check(ui.Model.Panel==nil and direct and direct.Position==flight.DockPosition and #R.SubAction.Messages==subBefore and #R.AquariumAction.Messages==ownerBefore,'one actual More action closes menu and plots correct berth locally')
 f.Script.Destroying:Fire()
end

do
 -- Low-health return must also be discoverable even with empty cargo, while
 -- the same menu has no redundant Home action when physically docked.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local R=f.Remotes;local ui=f.Handle.OverhaulUIController
 local raw=P.New(7,1000);check(Rules.Milestone(raw,'Boarded',true,1000),'actual starting board evidence');check(Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'real allowed tutorial skip')
 local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
 R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(dto);ui.Buttons.More.Object.Activated:Fire()
 check(ui.Model.Panel=='More'and not ui.Body:FindFirstChild('HomeDock',true),'docked menu has no redundant Home action');ui:open(nil,true)
 local v=state(2,'Flight','ui-entry-world:7:2:trip:42');v.Hull=15;v.Position=Vector3.new(300,-12,100);v.Pose=CFrame.new(v.Position);f.CarrierRoot.CFrame=v.Pose;R.SubState.OnClientEvent:Fire(v)
 local n=#R.SubAction.Messages;local own=#R.AquariumAction.Messages
 check(not ui.Widgets.More.Visible and not ui.Widgets.Wallet.Visible and ui.MapMiniView and ui.MapMiniView.Visible,'mobile voyage uses actual mini rather than persistent dots/wallet')
 ui.MapMiniView.Hit.Activated:Fire();check(ui.Model.Panel=='Map'and ui.ChartMenu.Object.Visible and ui.ChartMenu.Object.Size.Y.Offset>=44,'actual expanded chart header MENU route')
 ui.ChartMenu.Object.Activated:Fire();local home=ui.Body:FindFirstChild('HomeDock',true);check(home and ui.Model.Panel=='More'and dto.PodCount==0,'low health / empty cargo chart MENU exposes Home route')
 home.Activated:Fire();local route=ui.Actions.getWaypoint();check(route and route.Position==v.DockPosition and ui.Model.Panel==nil and #R.SubAction.Messages==n and #R.AquariumAction.Messages==own,'actual landscape touch Home action uses accepted dock without authority mutation')
 f.Script.Destroying:Fire()
end

do
 -- Latest HUD removes ordinary at-sea objective and fish identity/timer
 -- panels, not the real accepted manual capture controls or server window.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 for _,mode in ipairs({'Keyboard','Touch','Gamepad'})do
  local f=fixture(mode,true,nil,nil,if mode=='Touch'then Vector2.new(844,390)else nil);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local capture=f.Handle.Capture
  local raw=P.New(7,1000);check(Rules.Milestone(raw,'Boarded',true,1000),'actual first boarding proof');check(Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'actual allowed skip for ordinary HUD')
  local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
  local exp='ui-entry-world:7:2:trip:41';R.SubState.OnClientEvent:Fire(state(1,'Flight',exp));R.AquariumOwnerState.OnClientEvent:Fire(dto)
  local selected={Id='local-fish',SpeciesId='PEBBLEFIN',Name='Pebblefin',Rarity='Common',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1,Length=2,CanCatchNow=true,Position=Vector3.new(190,-10,-48)}
  local view={SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='IDLE',Creatures={selected},SelectedTarget=selected,CanEnter=true,CanCatchNow=true,SonarReadyAt=f.Now()+10}
  capture:Emit(view);local b=ui.Buttons.Primary
  check(not ui.Widgets.Objective.Visible and not ui.Widgets.Target.Visible,'ordinary at-sea objective and target identity are not displayed')
  check(b.Object.Visible and b.Enabled and b.Object.Size.X.Offset>=44 and b.Object.Size.Y.Offset>=44,'actual valid Deploy contextual capture action has accessible usable area')
  local before=#capture.Requests
  if mode=='Keyboard'then local k=key(dto.ControlBindings.CaptureToggle);f.Input.InputBegan:Fire(k,false);f.Input.InputEnded:Fire(k)
  elseif mode=='Gamepad'then local k={UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonY,Position=Vector3.zero};f.Input.InputBegan:Fire(k,false);f.Input.InputEnded:Fire(k)
  else b.Object.Activated:Fire()end
  local entered=capture.Requests[#capture.Requests];check(#capture.Requests==before+1 and entered.Action=='Enter'and entered.Extra.TargetId=='local-fish','actual mapped/manual Deploy accepted request')
  R.SubState.OnClientEvent:Fire(state(2,'Capture',exp));local aim={SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='AIM',Creatures={selected},SelectedTarget=selected,Target=selected,CanEnter=true,CaptureEnabled=true,WindowActive=true,WindowDuration=6,CaptureDeadline=f.Now()+6,SonarReadyAt=f.Now()+10}
  capture:Emit(aim);local timer=f.Require('OverhaulUIModel').captureTimer(ui.Model.Capture,f.Now())
  check(timer and timer.Remaining==6 and not ui.Widgets.Target.Visible and not ui.Widgets.Objective.Visible,'real accepted capture timer remains while normal fish identity/countdown HUD stays hidden')
  check(b.Object.Visible and b.Enabled,'actual valid Grab remains contextual')
  local count=#capture.Requests
  if mode=='Keyboard'then local pointer={UserInputType=Enum.UserInputType.MouseButton1,KeyCode={Name='Unknown'},Position=Vector3.zero};f.Input.InputBegan:Fire(pointer,false);f.Input.InputEnded:Fire(pointer)
  elseif mode=='Gamepad'then local k={UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.zero};f.Input.InputBegan:Fire(k,false);f.Input.InputEnded:Fire(k)
  else b.Object.Activated:Fire()end
  local grab=capture.Requests[#capture.Requests];check(#capture.Requests==count+1 and grab.Action=='Grab'and grab.Extra.TargetId==nil,'manual Grab exact request without new target authority')
  capture:Emit({SessionId=exp,ExpeditionId=exp,ServerTime=f.Now()+.1,Phase='MISSED',Creatures={},Reason='CaptureWindowExpired',WindowActive=false,CaptureEnabled=false})
  check(not b.Object.Visible,'accepted expiry hides inactive capture action')
  local expired=#capture.Requests;b.Object.Activated:Fire();check(#capture.Requests==expired,'hidden/disabled expired action cannot emit new request')
  check(ui.Model.Capture.Phase=='MISSED','actual expiry accepted, no fake success')
  f.Script.Destroying:Fire()
 end
end

do
 -- Actual real keyboard/mouse and gamepad entry routing. The capture
 -- projection is a test double here; server proof is exercised separately
 -- through the exact deployed Bootstrap/real capture service.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 for _,mode in ipairs({'Keyboard','Gamepad'})do
  local f=fixture(mode,true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local flight=f.Handle.SubmarineClientController;local cap=f.Handle.Capture
  local raw=P.New(7,1000);Rules.ApplyOwner(raw,'SkipTutorial',{},1000)
  local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
  local exp='sub-entry:trip:challenge';R.AquariumOwnerState.OnClientEvent:Fire(dto);R.SubState.OnClientEvent:Fire(state(1,'Capture',exp))
  local fish={Id='timing-fish',SpeciesId='PEBBLEFIN',State='CRUISE',Guard=0,GuardMax=0,CanCatchNow=true,Position=Vector3.new(185,-10,-57),Length=2}
  local aim={SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='AIM',Creatures={fish},Target=fish,SelectedTarget=fish,CaptureEnabled=true,CanCatchNow=true,WindowActive=true,CaptureDeadline=f.Now()+9,WindowDuration=9,SonarReadyAt=f.Now()+10}
  cap:Emit(aim)
  local primary=if mode=='Keyboard'then {UserInputType=Enum.UserInputType.MouseButton1,KeyCode={Name='Unknown'},Position=Vector3.zero} else {UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonA,Position=Vector3.zero,UserInputState=Enum.UserInputState.Begin}
  local function count(action,held)
   local n=0;for _,v in ipairs(cap.Requests)do if v.Action==action and (held==nil or v.Extra.Held==held)then n+=1 end end;return n
  end
  f.Input.InputBegan:Fire(primary,false)
  check(count('Grab')==1,'physical Aim grab action enters exact existing request')
  local v=table.clone(aim);v.Phase='CHALLENGE';v.PhaseStartedAt=f.Now();v.PhaseEndsAt=f.Now()+7
  v.Challenge={Id='exact-challenge-1',Target01=.54,BandCenter01=.5,BandWidth01=.43,Progress01=.02,TimeLeft01=1,Held=false,StartedAt=f.Now(),EndsAt=f.Now()+7,ServerTime=f.Now()}
  cap:Emit(v)
  check(ui.Model.Capture.Phase=='CHALLENGE'and flight:_challengeActive(),'actual accepted skill snapshot reaches both UI and input arbitration')
  f.Input.InputBegan:Fire(primary,false) -- duplicate platform begin while original Grab is held
  f.Tick(.18)
  check(count('ChallengeHold')==0 and count('Grab')==1,'held pre-skill grab never starts challenge, no auto-progress request')
  f.Input.InputEnded:Fire(primary)
  check(count('ChallengeHold')==0,'old grab release does not synthesize new skill input')
  f.Input.InputBegan:Fire(primary,false)
  check(count('ChallengeHold',true)==1,'fresh physical press starts exact accepted challenge')
  local first=cap.Requests[#cap.Requests]
  check(first.Extra.ChallengeId=='exact-challenge-1'and first.Extra.Held==true and first.Extra.Progress01==nil and first.Extra.TargetId==nil,'exact immutable ID+bool request, no client progress or fish selection')
  f.Input.InputBegan:Fire(primary,false)
  check(count('ChallengeHold',true)==1,'same physical press cannot restart or duplicate hold')
  f.Tick(.20)
  check(count('ChallengeHold',true)==2,'bounded held heartbeat from real UI frame, not one per render')
  local subCount=#R.SubAction.Messages;local reqCount=#cap.Requests
  check(not ui.Actions.useAbility() and #R.SubAction.Messages==subCount,'direct local ability route blocked without vehicle request')
  for _,a in ipairs({'Sonar','Slot1','SelectCenter','EaseBegin','Ability','Grab','Enter','Control'})do check(not ui.Actions.capture(a,{}),'challenge blocks non-skill action '..a)end
  check(#cap.Requests==reqCount,'no old capture/control request leaks across lane')
  -- Actual manual right-stick steering is available, and it does not drive
  -- reticle/network skill. Mouse right-button steering also suppresses focus.
  local suppress=f.Handle.Camera.Suppressions
  if mode=='Gamepad'then
   f.Input.PadState={{UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.Thumbstick2,Position=Vector3.new(.8,-.6,0),UserInputState=Enum.UserInputState.Change}}
   f.Tick(.06);check(flight.Sources.Yaw and (flight.Sources.Yaw.Pad or 0)>.1 and f.Handle.Camera.Suppressions>suppress,'actual right stick steers vehicle, not aim during challenge')
   f.Input.PadState={}
  else
   local alt={UserInputType=Enum.UserInputType.MouseButton2,KeyCode={Name='Unknown'},Position=Vector3.zero}
   f.Input.InputBegan:Fire(alt,false);check(flight.MouseMode=='Steer' and f.Handle.Camera.Suppressions>suppress,'manual mouse steering overrides soft focus');f.Input.InputEnded:Fire(alt)
  end
  f.Input.InputEnded:Fire(primary);check(count('ChallengeHold',false)==1,'same physical source releases challenge once')
  f.Input.InputEnded:Fire(primary);check(count('ChallengeHold',false)==1,'duplicate release does not send another')
  -- R2 on gamepad uses the same deliberate edge lane but not heave/gear.
  local hold=if mode=='Gamepad'then {UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonR2,Position=Vector3.new(0,0,1),UserInputState=Enum.UserInputState.Begin}else primary
  f.Input.InputBegan:Fire(hold,false);local heldCount=count('ChallengeHold',true)
  check(heldCount>=3,'second deliberate press owns challenge')
  -- UI focus loss releases held state. Actual re-entry polls the still-held
  -- physical device; it cannot create a new press until a real release.
  if mode=='Keyboard'then f.Input.MouseHeld=true else f.Input.PadState={hold}end
  f.Tick(.06);f.Input.WindowFocusReleased:Fire();check(count('ChallengeHold',false)==2,'focus release sends one exact false intent')
  f.Input.WindowFocused:Fire();f.Input.InputBegan:Fire(hold,false);check(count('ChallengeHold',true)==heldCount,'held input after focus reacquire cannot restart')
  if mode=='Keyboard'then f.Input.MouseHeld=false else f.Input.PadState={}end
  f.Input.InputEnded:Fire(hold);f.Input.InputBegan:Fire(hold,false);check(count('ChallengeHold',true)==heldCount+1,'new real press after focus release works')
  f.Input.InputEnded:Fire(hold)
  local beforeCancel=count('Cancel')
  local cancel=if mode=='Keyboard'then key(dto.ControlBindings.CaptureCancel)else {UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonY,Position=Vector3.zero}
  f.Input.InputBegan:Fire(cancel,false);f.Input.InputEnded:Fire(cancel);check(count('Cancel')==beforeCancel+1,'actual mapped challenge cancel routes existing action')
  -- Exact visual-only providers are wired, even with these mock clients.
  local co=f.Handle.Camera.Options;check(co.SoftFocusEnabledProvider()==true and co.SoftFocusProvider(false)==nil and cap.LastFocusAllowed==false,'central exact focus allow flag forwarded')
  check(cap.Options.GetCaptureMarkers(f.CarrierRoot,'sub-entry',7)==nil and f.Handle.Rig.MarkerRequest.Root==f.CarrierRoot and f.Handle.Rig.MarkerRequest.VehicleId=='sub-entry','central exact rig marker query only, missing marker gives nil')
  f.Script.Destroying:Fire()
 end
end

do
 -- Actual touch InputObject identity, independent of the new accepted
 -- challenge phase and unrelated simultaneous movement touches.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 for _,size in ipairs({Vector2.new(844,390),Vector2.new(720,320),Vector2.new(640,360)})do
  local f=fixture('Touch',true,nil,nil,size);local ui=f.Handle.OverhaulUIController;local cap=f.Handle.Capture
  local raw=P.New(7,1000);Rules.ApplyOwner(raw,'SkipTutorial',{},1000);local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
  local exp='sub-entry:trip:touch-challenge';f.Remotes.AquariumOwnerState.OnClientEvent:Fire(dto);f.Remotes.SubState.OnClientEvent:Fire(state(1,'Capture',exp))
  local fish={Id='touch-fish',SpeciesId='DARTFIN',State='CRUISE',CanCatchNow=true,Guard=0,GuardMax=0,Position=Vector3.new(185,-10,-57),Length=2}
  local aim={SessionId=exp,ExpeditionId=exp,ServerTime=f.Now(),Phase='AIM',Creatures={fish},Target=fish,SelectedTarget=fish,CaptureEnabled=true,CanCatchNow=true,WindowActive=true,CaptureDeadline=f.Now()+9,WindowDuration=9,SonarReadyAt=f.Now()+10}
  cap:Emit(aim)
  local primary=ui.Buttons.Primary.Object;local cancel=ui.Buttons.Secondary.Object
  local function touch(x,y)return {UserInputType=Enum.UserInputType.Touch,KeyCode={Name='Unknown'},Position=Vector3.new(x,y,0)}end
  local old=touch(32,32);local another=touch(48,48)
  primary.InputBegan:Fire(old)
  local v=table.clone(aim);v.Phase='CHALLENGE';v.PhaseStartedAt=f.Now();v.PhaseEndsAt=f.Now()+8
  v.Challenge={Id='touch-challenge-1',Target01=.56,BandCenter01=.5,BandWidth01=.38,Progress01=.03,TimeLeft01=1,Held=false,StartedAt=f.Now(),EndsAt=f.Now()+8,ServerTime=f.Now()}
  cap:Emit(v);check(ui.Widgets.Challenge.Visible,'actual compact landscape skill lane visible')
  local function holds(held)local n=0;for _,r in ipairs(cap.Requests)do if r.Action=='ChallengeHold'and r.Extra.Held==held then n+=1 end end;return n end
  local baseline=#cap.Requests
  primary.InputBegan:Fire(old);f.Input.InputEnded:Fire(another);check(#cap.Requests==baseline,'same pre-challenge pointer and unrelated touch do not start skill')
  f.Input.InputEnded:Fire(old);primary.Activated:Fire();check(#cap.Requests==baseline,'release/Activated before new deliberate press cannot become skill action')
  local live=touch(64,64);primary.InputBegan:Fire(live);check(holds(true)==1 and ui.ChallengeHold~=nil,'actual fresh touch hold begins accepted current skill')
  primary.InputBegan:Fire(live);f.Input.InputEnded:Fire(another);check(holds(true)==1 and holds(false)==0,'duplicate begin and other finger release do not affect owned hold')
  f.Tick(.18);check(holds(true)==2,'actual UI heartbeat while holding touch')
  f.Input.InputEnded:Fire(live);primary.Activated:Fire();check(holds(false)==1 and holds(true)==2 and ui.ChallengeHold==nil,'actual matching touch release sends false exactly once, Activated suppressed')
  f.Input.InputEnded:Fire(live);check(holds(false)==1,'duplicate release has no nonce or extra false')
  local fresh=touch(72,72);primary.InputBegan:Fire(fresh);check(holds(true)==3,'new independent touch can hold again')
  cancel.Activated:Fire()
  check(holds(false)==2 and cap.Requests[#cap.Requests].Action=='Cancel'and ui.ChallengeHold==nil,'actual 44px Cancel releases then sends original cancel')
  cap:Emit({SessionId=exp,ExpeditionId=exp,ServerTime=f.Now()+.05,Phase='MISSED',Creatures={},Reason='SkillFailed',CaptureEnabled=false})
  f.Input.InputEnded:Fire(fresh);primary.Activated:Fire();check(holds(false)==2 and holds(true)==3 and not ui.Widgets.Challenge.Visible,'skill exits and stale touch cannot affect another phase')
  f.Script.Destroying:Fire()
 end
end

do
 -- Actual accepted ecology DTO → existing optional More/Bait UI → one
 -- exact capture action. The actual server and client authority have their
 -- separate full fixtures; this bridge records only local intent.
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 for _,size in ipairs({Vector2.new(844,390),Vector2.new(720,320),Vector2.new(640,360)})do
  local f=fixture('Touch',true,nil,nil,size);local ui=f.Handle.OverhaulUIController;local cap=f.Handle.Capture;local R=f.Remotes
  local raw=P.New(7,1000);Rules.ApplyOwner(raw,'SkipTutorial',{},1000);local dto=Rules.View(raw,1000);dto.Generation=1;dto.PlotId='Plot01';dto.Revision=10
  local trip='sub-entry:trip:bait';local v=state(1,'Flight',trip);R.AquariumOwnerState.OnClientEvent:Fire(dto);R.SubState.OnClientEvent:Fire(v)
  local base={SessionId=trip,ExpeditionId=trip,ServerTime=f.Now(),Phase='IDLE',Creatures={},CaptureEnabled=true,SonarReadyAt=f.Now()+5,SonarAt=f.Now(),SonarOrigin=v.Position,SonarRange=90,
   LureRecipes={PEBBLEFIN=true,DARTFIN=false,MIREMAW=true},LureReadyAt=0} -- intentionally invalid boss key never actionable
  cap:Emit(base);check(ui:open('More',true),'actual optional menu opens')
  local route=ui.Body:FindFirstChild('Bait',true);check(route~=nil,'actual accepted own recipe exposes optional bait route');route.Activated:Fire();check(ui.Model.Panel=='Bait','one explicit tap enters bait panel')
  check(ui.Body:FindFirstChild('BaitRecipe_PEBBLEFIN',true)~=nil and ui.Body:FindFirstChild('BaitRecipe_DARTFIN',true)==nil and ui.Body:FindFirstChild('BaitRecipe_MIREMAW',true)==nil,'actual starter only, locked and boss recipes not shown')
  local before=#cap.Requests;local ownerBefore=#R.AquariumAction.Messages;local subBefore=#R.SubAction.Messages
  check(not ui.Actions.capture('DeployLure',{SpeciesId='MIREMAW'})and not ui.Actions.capture('DeployLure',{SpeciesId='DARTFIN'})and not ui.Actions.capture('DeployLure',{SpeciesId='PEBBLEFIN',Position=Vector3.zero}),'direct local boss/locked/fabricated placement rejected')
  local button=assert(ui.Body:FindFirstChild('DeployLure',true));button.Activated:Fire()
  local req=cap.Requests[#cap.Requests];check(#cap.Requests==before+1 and req.Action=='DeployLure'and req.Extra.SpeciesId=='PEBBLEFIN' and req.Extra.Position==nil and ui.LurePending~=nil,'actual CTA sends exactly one lawful optional lure intent, pending not active')
  button.Activated:Fire();check(#cap.Requests==before+1,'pending CTA cannot duplicate request')
  check(ui.Model.Panel=='Bait' and ui.Model:lureState(f.Now()).Active==nil,'no optimistic lure or fake attraction before accepted descriptor')
  local fake=table.clone(base);fake.SessionId='old-trip';fake.ExpeditionId='old-trip';fake.ServerTime=f.Now()+.02
  cap:Emit(fake);check(ui.LurePending~=nil and not ui.Actions.capture('DeployLure',{SpeciesId='PEBBLEFIN'}),'old-trip capture projection cannot clear pending or send')
  f.Tick(.1)
  local confirmed=table.clone(base);confirmed.ServerTime=f.Now();confirmed.LureReadyAt=f.Now()+45
  confirmed.Lure={Id='lure/test-1',SpeciesId='PEBBLEFIN',OwnerUserId=7,WorldSessionId='ui-entry-world',Generation=v.Generation,VehicleId=v.VehicleId,ExpeditionId=trip,Position=v.Position,StartedAt=f.Now(),EndsAt=f.Now()+12}
  cap:Emit(confirmed)
  check(ui.Model.Panel==nil and ui.LurePending==nil and ui.Model:lureState(f.Now()).Active.Id=='lure/test-1','accepted exact current server descriptor closes bait panel; no fake reward')
  check(not ui.Actions.capture('DeployLure',{SpeciesId='PEBBLEFIN'})and #cap.Requests==before+1 and #R.AquariumAction.Messages==ownerBefore and #R.SubAction.Messages==subBefore,'actual active cooldown; no owner wallet/vehicle mutation')
  local co=cap.Options.OnAcceptedSonar
  check(type(co)=='function' and co(f.CarrierRoot,v,base.SonarAt) and f.Handle.Rig.SonarRequest.Root==f.CarrierRoot and f.Handle.Rig.SonarRequest.Actor==v and f.Handle.Rig.SonarRequest.At==base.SonarAt,'exact accepted visual sonar callback passes real root/current actor/time, no gameplay input')
  R.SubState.OnClientEvent:Fire(state(2,'Capture',trip));local challenge=table.clone(confirmed);challenge.Phase='AIM';challenge.ServerTime=f.Now()+.01;cap:Emit(challenge)
  check(not ui.Actions.capture('DeployLure',{SpeciesId='PEBBLEFIN'})and not ui:open('Bait',true),'capture phase cannot enter bait route or request')
  f.Script.Destroying:Fire()
 end
end

print('PASS actual V1.2 LocalScript, real controller/UI and exact manifest bindings',checks)

-- Actual deployed startup preflight and streaming recovery (headless
-- replica arrival simulation, not a native network/Studio benchmark).
do
 local late=fixture('Touch',true,nil,nil,Vector2.new(844,390),true,{MissingRemote=true,PendingAssets=true})
 check(late.StartupWaits>=84 and late.Gui:GetAttribute('TT_SubmarineClientError')==nil and late.Gui:GetAttribute('TT_SubmarineClientReady')==false,'delayed exact assets/remotes recover without false Ready')
 check(late.Started.WorldAudio==1 and late.Started.WorldEventPresentation==1 and late.Handle.OverhaulUIController.Live,'late replica starts each actual owner once')
 late.Script.Destroying:Fire();check(late.Run.Heartbeat:Count()==0 and next(late.Run.RenderBindings)==nil,'late preflight teardown clears owners')
 -- Actual native channel classes are distinct BaseRemoteEvent siblings.
 -- Wrong kind in either direction must never bypass the startup gate.
 for _,name in ipairs({'SubInput','SubState'})do
  local corrected=fixture('Touch',true,nil,nil,Vector2.new(844,390),false,{WrongRemoteName=name})
  local input,update=corrected.Remotes.SubInput,corrected.Remotes.SubState
  check(input:IsA('UnreliableRemoteEvent')and not input:IsA('RemoteEvent')and update:IsA('RemoteEvent')and not update:IsA('UnreliableRemoteEvent'),'actual distinct input vs reliable channel classes')
  check(corrected.StartupWaits==81 and corrected.Handle.OverhaulUIController.Live and corrected.Started.WorldAudio==1 and corrected.Gui:GetAttribute('TT_SubmarineClientError')==nil,'exact channel replacement recovers readiness path after wrong kind')
  corrected.Script.Destroying:Fire()
 end
 local canceled=fixture('Touch',true,nil,nil,nil,true,{MissingRemote=true,Cancel=true})
 check(canceled.StartupWaits==1 and next(canceled.Started)==nil and canceled.Gui.ScreenOrientation==Enum.ScreenOrientation.Sensor and #canceled.Remotes.AquariumPlotsRequest.Messages==0,'destroy during initial replica wait never acquires resources')
 local failed=fixture('Touch',true,nil,nil,nil,false,{FailStart='WorldAmbience'})
 check(failed.Gui:GetAttribute('TT_SubmarineClientError')=='ClientInitializationFailed'and failed.Gui:GetAttribute('TT_SubmarineClientReady')~=true,'partial initialization fails visibly without Ready')
 check(failed.Stopped.WorldAudio==1 and failed.Stopped.WorldAmbience==1 and failed.Gui.ScreenOrientation==Enum.ScreenOrientation.Sensor and failed.Run.Heartbeat:Count()==0,'partial initialized owners clean up and restore landscape')
end
for _,mode in ipairs({'Keyboard','Gamepad','Touch'})do
 local f=fixture(mode,true,nil,nil,Vector2.new(844,390));local R=f.Remotes;local flight=f.Handle.SubmarineClientController;local cap=f.Handle.Capture;local ui=f.Handle.OverhaulUIController
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local p=Rules.View(P.New(7,1000),1000);p.Generation=1;p.PlotId='Plot01';p.Revision=1
 local active=state(1,'Flight','sub-entry:trip:stream');R.SubState.OnClientEvent:Fire(active)
 f.Tick(1.6);check(f.Gui:GetAttribute('TT_SubmarineClientReady')==false and #R.AquariumPlotsRequest.Messages==2,'missing owner produces bounded explicit resync and never Ready')
 R.AquariumOwnerState.OnClientEvent:Fire(p);f.Tick(.26);check(f.Gui:GetAttribute('TT_SubmarineClientReady')==true,'exact confirmed local state ready')
 if mode=='Keyboard'then f.Input.KeysDown={W=true};f.Input.InputBegan:Fire(key('W'),false)
 elseif mode=='Gamepad'then f.Input.PadState={{KeyCode=Enum.KeyCode.Thumbstick1,Position=Vector3.new(0,1,0),UserInputState=Enum.UserInputState.Change}}
 else flight:setHeldAxis('Surge',1,'Touch:LeftStick')end
 f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge>.9,'active motion exists before stream gap')
 local before=#R.SubInput.Messages;local releases=#R.SubRelease.Messages;local acts=#R.SubAction.Messages;local n=#cap.Requests
 local old=f.CarrierRoot;old.Parent=nil
 f.Tick(.26);f.Tick(.26)
 check(#R.SubInput.Messages==before and #R.SubRelease.Messages==releases+1 and flight:getReadyRoot()==nil and f.Gui:GetAttribute('TT_SubmarineClientReady')==false,'missing exact root clears and releases once, no movement or Ready')
 check(not flight:invoke('UseAbility') and not ui.Actions.capture('Sonar',{})and #R.SubAction.Messages==acts and #cap.Requests==n,'missing root blocks deliberate gameplay action')
 local malformed=f.AddFixture(f.CarrierFolder,'Model','OtherOwner');malformed:SetAttribute('TT_V12VehicleId','sub-entry');malformed:SetAttribute('TT_V12OwnerUserId',999);malformed:SetAttribute('TT_V12Generation',2);malformed:SetAttribute('TT_V12FrameId','GUPPY-01');f.AddFixture(malformed,'Part','SubRoot')
 check(flight:getModel()==nil,'matching vehicle ID alone cannot bind another owner')
 local replacement=f.AddFixture(f.Carrier,'Part','SubRoot');replacement.CFrame=old.CFrame
 f.Tick(.26);check(flight:getReadyRoot()==replacement and f.Gui:GetAttribute('TT_SubmarineClientReady')==true and R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0,'same exact carrier rebinds with neutral motion')
 if mode=='Keyboard'then
  f.Input.InputBegan:Fire(key('W'),false);f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0,'held stream-gap keyboard cannot reactivate')
  f.Input.KeysDown.W=false;f.Input.InputEnded:Fire(key('W'));f.Input.KeysDown.W=true;f.Input.InputBegan:Fire(key('W'),false)
 elseif mode=='Gamepad'then
  f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0,'held stream-gap analog cannot reactivate')
  f.Input.PadState={};f.Tick(.06);f.Input.PadState={{KeyCode=Enum.KeyCode.Thumbstick1,Position=Vector3.new(0,1,0),UserInputState=Enum.UserInputState.Change}}
 else flight:setHeldAxis('Surge',1,'Touch:LeftStick')end
 f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge>.9,'fresh deliberate gesture after exact recovery')
 before=#R.SubInput.Messages;releases=#R.SubRelease.Messages;f.Player.GameplayPaused=true;f.Tick(.26);f.Tick(.26)
 check(#R.SubInput.Messages==before and #R.SubRelease.Messages==releases+1 and flight:getReadyRoot()==nil,'native gameplay pause releases once even when root exists')
 f.Player.GameplayPaused=false;f.Tick(.26);check(flight:getReadyRoot()==replacement and R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0,'native pause resumes exact carrier neutral')
 f.Script.Destroying:Fire();check(f.Run.Heartbeat:Count()==0 and next(f.Run.RenderBindings)==nil,'stream recovery teardown releases actual central owners')
end
print("V1.2 STREAM-SAFE ACTUAL CLIENT ENTRY cumulative",checks,"checks")

-- Actual native-control ownership and hidden target route boundaries.
do
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local cap=f.Handle.Capture
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local raw=P.New(7,1000);check(Rules.Milestone(raw,'Boarded',true,1000),'actual board proof');check(Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'actual skip for isolated input')
 local p=Rules.View(raw,1000);p.Generation=1;p.PlotId='Plot01';p.Revision=1
 R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(p);f.Tick(.26)
 check(f.GuiService.TouchControlsEnabled==true,'standing avatar keeps native Roblox controls')
 local trip='sub-entry:trip:touch-controls';R.SubState.OnClientEvent:Fire(state(2,'Flight',trip))
 check(f.GuiService.TouchControlsEnabled==false,'accepted occupied carrier disables duplicate native touch controls')
 local stick=ui.Joysticks.LeftStick;local layout=ui.Layout
 check(stick and stick.Object.Visible and layout.VoyageHud and layout.LeftStick.Y>layout.Status.Y+layout.Status.H and layout.LeftStick.Y>=layout.Pods.Y+layout.Pods.H,'landscape left joystick physically below transparent raised status/cargo')
 check(not ui.Widgets.Index.Visible and not ui.Widgets.Map.Visible and not ui.Widgets.Journal.Visible,'no redundant mobile left shortcut rail')
 stick.Object._AbsolutePosition=Vector2.new(layout.LeftStick.X,layout.LeftStick.Y);stick.Object._AbsoluteSize=Vector2.new(layout.LeftStick.W,layout.LeftStick.H)
 local center=stick.Object.AbsolutePosition+stick.Object.AbsoluteSize*.5
 local touch={UserInputType=Enum.UserInputType.Touch,KeyCode={Name='Unknown'},Position=Vector3.new(center.X,center.Y,0)}
 f.Input.InputBegan:Fire(touch,true);stick.Object.InputBegan:Fire(touch);f.Tick(.06)
 check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==0 and R.SubInput.Messages[#R.SubInput.Messages][1].Strafe==0,'stationary actual thumbstick sends neutral')
 touch.Position=touch.Position+Vector3.new(17,-17,0);f.Input.InputChanged:Fire(touch,false);f.Tick(.06)
 local move=R.SubInput.Messages[#R.SubInput.Messages][1];check(move.Surge>.25 and move.Strafe>.25,'real landscape left joystick steers via normalized actual input packet')
 f.Input.InputEnded:Fire(touch);f.Tick(.06);local neutral=R.SubInput.Messages[#R.SubInput.Messages][1];check(neutral.Surge==0 and neutral.Strafe==0,'actual landscape joystick release neutralizes input')

 ui:open('More',true);check(f.GuiService.TouchControlsEnabled==false,'carrier modal never restores duplicate native stick')
 ui:open(nil,true);f.Player.GameplayPaused=true;f.Tick(.26);check(f.GuiService.TouchControlsEnabled==false,'streamed occupied carrier keeps native movement disabled')
 f.Player.GameplayPaused=false;f.Tick(.26)
 local hidden={Id='hidden-fish',Position=Vector3.new(211,-10,-48),SpeciesId='PEBBLEFIN',CanCatchNow=true}
 cap:Emit({SessionId=trip,ExpeditionId=trip,ServerTime=f.Now(),Phase='IDLE',Creatures={hidden},SonarReadyAt=f.Now()+6,ManualTargetVisible=false})
 check(ui.Actions.guideTutorial('Creature',hidden.Id,hidden.Position,'SELECT FISH'),'pending tutorial identity only')
 f.Tick(.26);local route=f.World:FindFirstChild('TT_V12LocalRoute')
 check(not route.RouteMarker.Enabled and route.Position~=hidden.Position,'raw hidden registry never creates visible exact arrow')
 -- Actual native visibility test belongs to capture module; this bridge
 -- proves central uses only its explicit LOS/manual-selection projection.
 local visiblePoint=Vector3.new(207,-11,-47);cap.GuideTargets={[hidden.Id]=visiblePoint}
 f.Tick(.26);check(route.RouteMarker.Enabled and route.Position==visiblePoint,'explicit actual guide projection alone moves visible marker')
 cap.GuideTargets=nil;f.Tick(.26);check(not route.RouteMarker.Enabled,'lost visible manual target immediately hides guide at next cadence')
 ui.Actions.clearTutorialGuide()
 R.SubState.OnClientEvent:Fire(state(3,'Capture',trip));check(f.GuiService.TouchControlsEnabled==false,'capture stays native-control-free')
 R.SubState.OnClientEvent:Fire(state(4,'Docking',trip));check(f.GuiService.TouchControlsEnabled==false,'docking transition still occupied')
 R.SubState.OnClientEvent:Fire(state(5,'Docked',trip));check(f.GuiService.TouchControlsEnabled==true,'real accepted docking restores original avatar controls')
 f.GuiService.TouchControlsEnabled=false
 R.SubState.OnClientEvent:Fire(state(6,'Flight','sub-entry:trip:touch-controls2'));check(f.GuiService.TouchControlsEnabled==false,'preexisting native-disabled preference respected')
 R.SubState.OnClientEvent:Fire(state(7,'Crash','sub-entry:trip:touch-controls2'));check(f.GuiService.TouchControlsEnabled==false,'crash sinking never adds native stick')
 R.SubState.OnClientEvent:Fire(state(8,'Recall','sub-entry:trip:touch-controls2'));check(f.GuiService.TouchControlsEnabled==false,'recall still occupied')
 R.SubState.OnClientEvent:Fire(state(9,'Docked','sub-entry:trip:touch-controls2'));check(f.GuiService.TouchControlsEnabled==false,'prior disabled setting restored exactly on return')
 f.GuiService.TouchControlsEnabled=true
 R.SubState.OnClientEvent:Fire(state(10,'Flight','sub-entry:trip:touch-controls3'));check(f.GuiService.TouchControlsEnabled==false,'third actual trip acquires again')
 f.Input.TouchEnabled=false;f.Tick(.26);check(f.GuiService.TouchControlsEnabled==true,'touch device availability transition restores prior native preference')
 f.Input.TouchEnabled=true;f.Tick(.26);check(f.GuiService.TouchControlsEnabled==false,'touch device returns, active carrier reacquires')
 f.Script.Destroying:Fire();check(f.GuiService.TouchControlsEnabled==true,'teardown restores previous native controls')
end

-- Both physical controls route through the actual Controller and deployed
-- LocalScript. Native InputBegan is marked processed over the GUI; no
-- overlapping free-screen selection or second manual gear packet.
do
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local cap=f.Handle.Capture
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local raw=P.New(7,1000);Rules.Milestone(raw,'Boarded',true,1000);Rules.ApplyOwner(raw,'SkipTutorial',{},1000)
 -- Advanced existing collector fixture: actual accepted gear inventory uses
 -- the Kraken fixed Tether plus Arc, not a configurable loadout.
 local Gear=NativeRequire('../src/aquarium/GearCatalog')
 raw.Tier=4;raw.Coins=5000;raw.ActiveFrame='KRAKEN-04';raw.OwnedFrames['KRAKEN-04']=P.Copy(raw.OwnedFrames['GUPPY-01']);check(Gear.GrantFrame(raw,'KRAKEN-04')and Gear.Validate(raw,7),'exact canonical fixed Kraken gear grant')
 local load=raw.Gear.Loadouts['KRAKEN-04']
 local p=Rules.View(raw,1000);p.Generation=1;p.PlotId='Plot01';p.Revision=1
 f.Carrier:SetAttribute('TT_V12FrameId','KRAKEN-04')
 local trip='sub-entry:trip:attack';local function collector(rev,phase)local v=state(rev,phase,trip);v.FrameId='KRAKEN-04';return v end
 R.SubState.OnClientEvent:Fire(collector(1,'Flight'));R.AquariumOwnerState.OnClientEvent:Fire(p)
 local hostile={Id='manual-target',SpeciesId='DARTFIN',State='CRUISE',Guard=60,GuardMax=60,Stagger=0,StaggerThreshold=45,Length=3.6,CanCatchNow=false,Position=Vector3.new(185,-10.45,-59)}
 local slots={{Slot=1,ItemId=load.Slot1,WeaponId='TetherHarpoon',Intent='Tap',Phase='Ready',ReadyAt=f.Now()-1,CanUseSelected=true},
  {Slot=2,ItemId=load.Slot2,WeaponId='ArcLance',Intent='Hold',Phase='Ready',ReadyAt=f.Now()-1,CanUseSelected=true}}
 local function view(phase,target,manual,enabled)
  return {SessionId=trip,ExpeditionId=trip,ServerTime=f.Now(),Phase=phase,Creatures={target},SelectedTarget=target,Target=if phase=='AIM'then target else nil,
   CanEnter=true,ManualTargetVisible=manual,CanCatchNow=target.CanCatchNow,CaptureEnabled=enabled,WindowActive=phase=='AIM',WindowDuration=9,CaptureDeadline=f.Now()+9,SonarReadyAt=f.Now()+8,Control={Slots=slots}}
 end
 local function pointer()return {UserInputType=Enum.UserInputType.Touch,KeyCode={Name='Unknown'},Position=Vector3.new(735,285,0)}end
 local function count(action,intent)local n=0;for _,request in ipairs(cap.Requests)do if request.Action==action and (not intent or request.Extra.Intent==intent)then n+=1 end end;return n end
 cap:Emit(view('IDLE',hostile,false,false));check(not ui:attackAction()and count('Control')==0,'server registry alone never enables touch attack without manual visibility')
 cap:Emit(view('IDLE',hostile,true,false))
 local attack=ui.Buttons.Weapon1;local attack2=ui.Buttons.Weapon2
 check(ui.Layout.DirectAttacks and attack.Object.Visible and attack.Enabled and attack2.Object.Visible and attack2.Enabled and attack.Object.Size.X.Offset>=56 and not ui.Widgets.Attack.Visible,'actual two distinct direct gadget controls, no duplicate generic Attack')
 check(attack.Icon:GetAttribute('TT_HudIconArtKey')=='TetherHarpoon' and attack2.Icon:GetAttribute('TT_HudIconArtKey')=='ArcLance' and attack.Text.Text=='TETHER','actual fixed item icons and labels, no generic fist mislabel')
 local tap=pointer();f.Input.InputBegan:Fire(tap,true);attack.Object.InputBegan:Fire(tap);attack.Object.InputBegan:Fire(tap);f.Input.InputEnded:Fire(tap);attack.Object.Activated:Fire(tap)
 check(count('Control','Tap')==1 and cap.Requests[#cap.Requests].Extra.Slot==1 and cap.Requests[#cap.Requests].Extra.TargetId==hostile.Id and cap.LastSelect==nil,'one deliberate touch Tap exact accepted selected slot/target, no free selection')
 local hold=pointer();local other=pointer();f.Input.InputBegan:Fire(hold,true);attack2.Object.InputBegan:Fire(hold);attack2.Object.InputBegan:Fire(hold)
 check(count('Control','Hold')==1 and cap.Requests[#cap.Requests].Extra.Slot==2,'one actual Arc hold, duplicate press does not retrigger')
 f.Input.InputBegan:Fire(other,true);attack2.Object.InputBegan:Fire(other);f.Input.InputEnded:Fire(other);check(count('Control','Release')==0 and count('Control','Hold')==1,'a second physical pointer cannot release or duplicate the first Arc')
 f.Tick(.15);check(count('Control','Hold')==2,'real held Arc refresh through actual UI heartbeat')
 f.Input.InputEnded:Fire(hold);attack2.Object.Activated:Fire(hold);check(count('Control','Release')==1 and count('Control','Tap')==1 and count('Control','Hold')==2,'matching pointer releases once; trailing Activated never fires extra Tap/Hold')
 -- Actual accepted visible exposed target now supports contextual capture.
 local exposed=table.clone(hostile);exposed.State='STUNNED';exposed.CanCatchNow=true;exposed.StunnedUntil=f.Now()+4
 for _,slot in ipairs(slots)do slot.CanUseSelected=false end
 f.Tick(.26);cap:Emit(view('IDLE',exposed,true,false))
 local primary=ui.Buttons.Primary;check(primary.Object.Visible and primary.Enabled,'actual capture contextual button offered for exposed manual target')
 local press=pointer();f.Input.InputBegan:Fire(press,true);primary.Object.InputBegan:Fire(press);f.Input.InputEnded:Fire(press);primary.Object.Activated:Fire(press)
 check(count('Enter')==1 and count('Control')==4 and cap.Requests[#cap.Requests].Extra.TargetId==hostile.Id,'separate touch Capture enters exact manual target; no automatic Arc or duplicate attack')
 R.SubState.OnClientEvent:Fire(collector(2,'Capture'));cap:Emit(view('AIM',exposed,true,true))
 local grab=pointer();f.Input.InputBegan:Fire(grab,true);primary.Object.InputBegan:Fire(grab);f.Input.InputEnded:Fire(grab);primary.Object.Activated:Fire(grab)
 check(count('Grab')==1 and count('Control')==4,'actual validated capture button invokes Grab only')
 f.CarrierRoot.Parent=nil;f.Tick(.26);check(not ui.Actions.capture('Control',{TargetId=hostile.Id,Slot=2,Intent='Hold'}) and count('Control')==4,'streamed-out carrier cannot issue stale gear request')
 f.Script.Destroying:Fire()
end

do
 local f=fixture('Touch',true,nil,nil,Vector2.new(844,390));local R=f.Remotes;local audio=f.Handle.WorldAudio
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local vehicleId='ui-entry-world:7:2';local trip=vehicleId..':trip:1';f.Carrier:SetAttribute('TT_V12VehicleId',vehicleId)
 local function scoped(rev,phase,busy,exp)local st=state(rev,phase,exp or trip);st.VehicleId=vehicleId;st.DockBusy=busy;return st end
 local raw=P.New(7,1000);Rules.Milestone(raw,'Boarded',true,1000)
 local caught,fish=Rules.SecureSpecimen(raw,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',1000,nil,trip);check(caught,'actual durable fixture catch')
 Rules.ApplyOwner(raw,'SkipTutorial',{},1000)
 local function dto(rev)local out=Rules.View(raw,1000);out.Generation=1;out.PlotId='Plot01';out.Revision=rev;return out end
 R.SubState.OnClientEvent:Fire(scoped(1,'Docking',true));R.AquariumOwnerState.OnClientEvent:Fire(dto(10))
 local ok,result=Rules.Unload(raw,1002,trip);check(ok and result.UnloadedIds[1]==fish.SpecimenId,'actual fixture bank receipt')
 result.ReceiptId=vehicleId..':dock:1';result.Revision=11;result.WorldSessionId='ui-entry-world';result.OwnerUserId=7;result.VehicleId=vehicleId;result.VehicleGeneration=2;result.PlotId='Plot01';result.PlotGeneration=1;result.ReturnReason='Return'
 R.AquariumUnloadResult.OnClientEvent:Fire(result);check(audio.UnloadCalls==nil,'receipt before independent dock and owner state never plays')
 R.SubState.OnClientEvent:Fire(scoped(2,'Docked',true));R.AquariumOwnerState.OnClientEvent:Fire(dto(11))
 check(audio.UnloadCalls==nil,'banked owner data but DockBusy still cannot promote result')
 R.SubState.OnClientEvent:Fire(scoped(3,'Docked',false));check(audio.UnloadCalls==1 and audio.LastUnload.ReceiptId==result.ReceiptId and audio.LastUnload.FishCount==fish.Count,'actual exact receipt promotion gives one sound only after real confirmed profile and completed dock')
 R.AquariumUnloadResult.OnClientEvent:Fire(result);check(audio.UnloadCalls==1,'duplicate actual delivery no repeated sound')
 local ui=f.Handle.OverhaulUIController
 check(ui.DockReceiptView.Object.Visible,'settled receipt has an actionable card')
 ui.DockReceiptView.Go.Object.Activated:Fire()
 check(ui.Model.Panel=='Inventory' and ui.Body:FindFirstChild('Trip_'..fish.SpecimenId,true),'View catch opens this receipt collection')
 ui:open(nil,true);check(not ui.TripFilter and audio.UnloadCalls==1,'trip exit clears temporary filter without replay')
 local stale=table.clone(result);stale.PlotGeneration=2;stale.ReceiptId=vehicleId..':dock:2';stale.Revision=12
 R.AquariumUnloadResult.OnClientEvent:Fire(stale);check(audio.UnloadCalls==1,'foreign plot generation denied before promotion')
 R.SubState.OnClientEvent:Fire(scoped(4,'Flight',false,vehicleId..':trip:2'));R.AquariumUnloadResult.OnClientEvent:Fire(result)
 check(audio.UnloadCalls==1,'old exact trip result cannot replay in new voyage')
 f.Script.Destroying:Fire()
end
print("V1.2 WAVE1 ACTUAL CLIENT ENTRY cumulative",checks,"checks")

-- Approved desktop defaults and physical edge ownership: no implicit
-- selected-slot fallback, repeated key, cross-phase or remap activation.
do
 local f=fixture('Keyboard',true,nil,nil,Vector2.new(1366,768));local R=f.Remotes;local ui=f.Handle.OverhaulUIController;local cap=f.Handle.Capture;local flight=f.Handle.SubmarineClientController
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules');local Gear=NativeRequire('../src/aquarium/GearCatalog')
 local raw=P.New(7,1000);Rules.Milestone(raw,'Boarded',true,1000);Rules.ApplyOwner(raw,'SkipTutorial',{},1000)
 raw.Tier=4;raw.Coins=5000;raw.ActiveFrame='KRAKEN-04';raw.OwnedFrames['KRAKEN-04']=P.Copy(raw.OwnedFrames['GUPPY-01']);check(Gear.GrantFrame(raw,'KRAKEN-04')and Gear.Validate(raw,7),'exact canonical fixed Kraken gear grant')
 local load=raw.Gear.Loadouts['KRAKEN-04']
 local p=Rules.View(raw,1000);p.Generation=1;p.PlotId='Plot01';p.Revision=1
 f.Carrier:SetAttribute('TT_V12FrameId','KRAKEN-04')
 local trip='sub-entry:trip:keyboard';local function collector(rev,phase,exp)local v=state(rev,phase,exp or trip);v.FrameId='KRAKEN-04';return v end
 R.SubState.OnClientEvent:Fire(collector(1,'Flight'));R.AquariumOwnerState.OnClientEvent:Fire(p)
 check(flight.Bindings.Forward=='W'and flight.Bindings.StrafeLeft=='A'and flight.Bindings.Reverse=='S'and flight.Bindings.StrafeRight=='D'and flight.Bindings.GadgetLeft=='J'and flight.Bindings.GadgetRight=='K'and flight.Bindings.CaptureToggle=='Q'and flight.Bindings.CaptureCancel=='LeftShift'and flight.Bindings.Sonar=='R'and flight.Bindings.RollLeft=='Z'and flight.Bindings.RollRight=='C','exact accepted 18-key canonical map')
 local target={Id='manual-keyboard-target',SpeciesId='DARTFIN',State='CRUISE',Guard=60,GuardMax=60,Stagger=0,StaggerThreshold=45,Length=3.6,CanCatchNow=false,Position=Vector3.new(185,-10.45,-59)}
 local left={Slot=1,ItemId=load.Slot1,WeaponId='TetherHarpoon',Intent='Tap',Phase='Ready',ReadyAt=f.Now()-1,CanUseSelected=true}
 local right={Slot=2,ItemId=load.Slot2,WeaponId='ArcLance',Intent='Hold',Phase='Ready',ReadyAt=f.Now()-1,CanUseSelected=true}
 local function emit(phase,selected,slots,ready,enabled)
  cap:Emit({SessionId=trip,ExpeditionId=trip,ServerTime=f.Now(),Phase=phase,Creatures={selected},SelectedTarget=selected,Target=if phase=='AIM'then selected else nil,
   CanEnter=true,ManualTargetVisible=true,CanCatchNow=selected.CanCatchNow,CaptureEnabled=enabled,WindowActive=phase=='AIM',WindowDuration=9,CaptureDeadline=f.Now()+9,SonarReadyAt=ready or f.Now()-1,Control={Slots=slots}})
 end
 local function press(name,processed)
  f.Input.KeysDown=f.Input.KeysDown or {};f.Input.KeysDown[name]=true
  f.Input.InputBegan:Fire(key(name),processed==true)
 end
 local function up(name)f.Input.KeysDown[name]=false;f.Input.InputEnded:Fire(key(name))end
 local function tap(name)press(name);up(name)end
 local function count(action,intent,slot)local n=0;for _,request in ipairs(cap.Requests)do if request.Action==action and (not intent or request.Extra.Intent==intent)and (not slot or request.Extra.Slot==slot)then n+=1 end end;return n end
 emit('IDLE',target,{left})
 tap('K');check(count('Control')==0,'empty right slot never falls through to equipped left')
 press('J');press('J');up('J');check(count('Control','Tap',1)==1 and count('Control')==1,'one physical J uses exact left Tap; repeat does not fire')
 emit('IDLE',target,{left,right})
 press('K');press('K');check(count('Control','Hold',2)==1,'physical K exact right Arc Hold; repeat does not fire')
 f.Tick(.15);check(count('Control','Hold',2)==2,'actual right Arc heartbeat pinned slot')
 up('K');check(count('Control','Release',2)==1 and count('Control','Tap',1)==1,'matching K physical release exact right only')
 -- Old pointer/command held across a modal or acceptance change cannot
 -- become another tool action until a deliberate new physical edge.
 ui:open('More',true);press('J',true);ui:open(nil,true);press('J');check(count('Control','Tap',1)==1,'processed key stays consumed across modal close');up('J')
 emit('IDLE',target,{left,right})
 tap('R');check(count('Sonar')==1,'R invokes exact available accepted sonar')
 emit('IDLE',target,{left,right},f.Now()+5);tap('R');check(count('Sonar')==1,'cooling R cannot dispatch redundant sonar')
 tap('LeftShift');check(count('Cancel')==0 and count('Enter')==0,'cancel key cannot enter from ordinary Flight')
 local exposed=table.clone(target);exposed.State='STUNNED';exposed.CanCatchNow=true;exposed.StunnedUntil=f.Now()+4
 left.CanUseSelected=false;right.CanUseSelected=false
 emit('IDLE',exposed,{left,right})
 press('Q');check(count('Enter')==1 and (not flight.Sources.Roll or next(flight.Sources.Roll)==nil),'Q invokes real capture with no legacy roll axis')
 R.SubState.OnClientEvent:Fire(collector(2,'Capture'));emit('AIM',exposed,{left,right},nil,true)
 press('Q');check(count('Grab')==0,'held Q across Enter→AIM cannot auto Grab');up('Q')
 tap('Q');check(count('Grab')==1,'fresh Q in actual eligible AIM invokes Grab only')
 tap('LeftShift');check(count('Cancel')==1,'Shift dedicated cancel sends existing Cancel')
 press('Z');f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Roll==-1,'Z actual left roll');up('Z')
 press('C');f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Roll==1,'C actual right roll');up('C')
 press('W');f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==1,'WASD still actual movement');up('W')
 -- Exact accepted durable remap atomically swaps W and J; a held key
 -- cannot auto activate new direct action until physical release.
 R.SubState.OnClientEvent:Fire(collector(3,'Flight'));left.CanUseSelected=true;right.CanUseSelected=true;emit('IDLE',target,{left,right})
 local revised=table.clone(p);revised.Revision=2;revised.ControlBindings=table.clone(p.ControlBindings);revised.ControlBindings.GadgetLeft='W';revised.ControlBindings.Forward='J'
 press('W');R.AquariumOwnerState.OnClientEvent:Fire(revised)
 press('W');check(count('Control','Tap',1)==1,'accepted remap while physical key held never auto triggers gadget');up('W')
 emit('IDLE',target,{left,right});tap('W');check(count('Control','Tap',1)==2,'new confirmed W gadget binding exact left activation')
 press('J');f.Tick(.06);check(R.SubInput.Messages[#R.SubInput.Messages][1].Surge==1 and count('Control','Tap',1)==2,'old J now genuine mapped Forward only');up('J')
 -- Confirm direct desktop widgets do not duplicate controls or use the
 -- generic selected-slot fallback. Mouse uses the very same slot router.
 emit('IDLE',target,{left})
 local a,b=ui.Buttons.Weapon1,ui.Buttons.Weapon2
 check(a.Object.Visible and a.Enabled and b.Object.Visible and not b.Enabled and b.Text.Text=='UNAVAILABLE'and not ui.Widgets.Attack.Visible and a.Text.Text=='TETHER','actual direct slot widgets show truthful ready/empty, no extra ATTACK/BUB')
 check(a.Icon:GetAttribute('TT_HudIconArtKey')=='TetherHarpoon' and b.Icon:GetAttribute('TT_HudIconArtKey')=='AttackFist','actual desktop fist art bound to both independent slots')
 local function mouse()return {UserInputType=Enum.UserInputType.MouseButton1,KeyCode={Name='Unknown'},Position=Vector3.new(1250,650,0)}end
 local function click(button)local event=mouse();f.Input.InputBegan:Fire(event,true);button.Object.InputBegan:Fire(event);f.Input.InputEnded:Fire(event);button.Object.Activated:Fire(event)end
 local tapBefore=count('Control','Tap',1);local otherBefore=count('Control')
 click(b);check(count('Control')==otherBefore,'actual click empty right never triggers installed left')
 click(a);check(count('Control','Tap',1)==tapBefore+1,'actual click left fires left once')
 emit('IDLE',target,{left,right});check(b.Enabled and b.Text.Text=='HOLD ARC','actual right Arc shows accepted hold')
 local hold=mouse();local h=count('Control','Hold',2);local r=count('Control','Release',2);f.Input.InputBegan:Fire(hold,true);b.Object.InputBegan:Fire(hold);b.Object.InputBegan:Fire(hold);check(count('Control','Hold',2)==h+1,'specific pointer starts exact right hold once');f.Input.InputEnded:Fire(hold);b.Object.Activated:Fire(hold);check(count('Control','Release',2)==r+1,'specific pointer releases exact right once')
 f.Script.Destroying:Fire()
end
print("V1.2 DESKTOP KEYBOARD actual entry cumulative",checks,"checks")

do
 -- Current actual owner, real occupied peer markers and public rows.
 -- This route is purely presentational: neither a join nor owner admission.
 local f=fixture('Keyboard',true);local R=f.Remotes;local ui=f.Handle.OverhaulUIController
 local P=NativeRequire('../src/aquarium/AquariumProfile');local Rules=NativeRequire('../src/aquarium/AquariumRules')
 local raw=P.New(7,1000);raw.Tier=3
 check(Rules.Milestone(raw,'Boarded',true,1000) and Rules.ApplyOwner(raw,'SkipTutorial',{},1000),'actual player skipped after valid onboarding evidence')
 local function dto(rev)local p=Rules.View(raw,f.Now());p.Generation=1;p.PlotId='Plot01';p.Revision=rev;return p end
 local p=dto(20)
 R.SubState.OnClientEvent:Fire(state(1,'Docked'));R.AquariumOwnerState.OnClientEvent:Fire(p)
 local own={PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=20,Occupied=true,Name='My aquarium'}
 local peer={PlotId='Plot02',OwnerUserId=8,Generation=2,Revision=3,Occupied=true,Name='Peer aquarium'}
 R.AquariumPlotsState.OnClientEvent:Fire({own,peer})
 local plot=f.WorldModel.Plots.Plot02;local marker=plot.Markers.Entrance
 local route=f.World:FindFirstChild('TT_V12LocalRoute')
 local holder=f.Root.Position;local ownerWrites=#R.AquariumAction.Messages;local subWrites=#R.SubAction.Messages
 check(ui.Actions.visit('Plot02'),'actual occupied peer guide succeeds on land')
 f.Tick(.26);check(route.RouteMarker.Enabled and route.Position==marker.Position+Vector3.new(0,3,0),'actual peer marker not fabricated coordinate')
 check(f.Root.Position==holder and #R.AquariumAction.Messages==ownerWrites and #R.SubAction.Messages==subWrites,'visit route is walk guidance only')
 local replacement=table.clone(peer);replacement.Generation=3;replacement.OwnerUserId=9;replacement.Revision=1
 R.AquariumPlotsState.OnClientEvent:Fire({replacement});f.Tick(.26)
 check(not route.RouteMarker.Enabled and not ui.Actions.visit('Plot02'),'new DTO before physical model revokes stale route and old generation')
 plot:SetAttribute('PlotGeneration',3);plot:SetAttribute('OwnerUserId',9)
 check(ui.Actions.visit('Plot02'),'fresh peer matches actual occupied replacement')
 f.Tick(.26);check(route.RouteMarker.Enabled,'fresh deliberate route')
 marker.Parent=nil;f.Tick(.26);check(not route.RouteMarker.Enabled and not ui.Actions.visit('Plot02'),'missing streamed entrance clears guidance, never guessed')
 marker.Parent=plot.Markers;check(ui.Actions.visit('Plot02'),'same verified marker fresh re-request')
 local vacant={PlotId='Plot02',Generation=4,Revision=0,Occupied=false,Loading=true}
 R.AquariumPlotsState.OnClientEvent:Fire({vacant});f.Tick(.26)
 check(not route.RouteMarker.Enabled and not ui.Actions.visit('Plot02'),'vacant/loading peer cannot visit')
 f.Root.Position=f.WorldConfig.GetPlot('Plot02').Position+Vector3.new(0,3,0);f.Tick(.26)
 check(ui.Model.ViewedPlot==nil and ui.Model:mode()~='Visit','vacant/loading slot does not impersonate a real neighbor aquarium')
 f.Root.Position=holder
 local trip='sub-entry:trip:journal';R.SubState.OnClientEvent:Fire(state(2,'Flight',trip));f.Tick(.26)
 check(not ui.Actions.visit('Plot02'),'at sea no misleading peer route')
 check(ui.Actions.visit('Plot01') and ui.Actions.getWaypoint().Position==state(2,'Flight',trip).DockPosition,'actual own Home still routes real berth')
 local producer=researchProducer(f,function()return p end);producer:Step({7});local first=producer:Snapshot(7)
 R.ResearchState.OnClientEvent:Fire(first)
 check(ui.Actions.guideSite('DeepGrottoSurvey') and ui.Actions.getWaypoint().Position==f.WorldConfig.DeepSurveyPoint,'actual Tier3 pre-Kraken certified Deep survey guides exact canonical point')
 local chosen=ui.Actions.getWaypoint().Position
 local nextStop=ui:_destination();check(nextStop and nextStop.Position==chosen,'Where next uses accessible survey')
 check(not ui.Actions.guideSite('SaltwaterSurvey')and not ui.Actions.guideSite('PrivateMonster')and ui.Actions.getWaypoint().Position==chosen,'wrong water/unknown surveys preserve previous valid waypoint')
 local wrong=table.clone(first);wrong.ExpeditionId='sub-entry:trip:stale';wrong.Revision=first.Revision+10
 R.ResearchState.OnClientEvent:Fire(wrong);check(ui.Actions.guideSite('DeepGrottoSurvey'),'foreign-trip update cannot replace accepted exact live survey')
 f.Tick(3);check(not ui.Actions.guideSite('DeepGrottoSurvey') and ui.Actions.getWaypoint().Position==chosen and ui.Actions.getNavigationState().SurveySites==nil,'old live survey clock expires without invented marker')
 producer:Step({7});R.ResearchState.OnClientEvent:Fire(producer:Snapshot(7));check(ui.Actions.guideSite('DeepGrottoSurvey'),'fresh authoritative survey restores guidance')
 check(Rules.Milestone(raw,'Survey','DeepGrottoSurvey',f.Now()),'genuine durable survey completion fixture')
 p=dto(21);R.AquariumOwnerState.OnClientEvent:Fire(p)
 check(not ui.Actions.guideSite('DeepGrottoSurvey'),'accepted confirmed history overrides old live Available')
 local projection=ui.Actions.getNavigationState().SurveySites;local deep=projection and projection[2]
 check(deep and deep.Completed==true and not deep.Available and deep.Position==f.WorldConfig.DeepSurveyPoint,'chart projection merges durable completed evidence without new coordinates')
 check(#R.SubAction.Messages==subWrites and #R.AquariumAction.Messages==ownerWrites,'all chart/peer actions are local; no authority change')
 f.Script.Destroying:Fire()
end
print("V1.2 WAVE2 actual navigation/Journal entry cumulative",checks,"checks")
