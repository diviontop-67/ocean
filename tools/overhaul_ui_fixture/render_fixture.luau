-- Executable headless UI fixture: runs the production screen controller, theme,
-- reducer and view modules against a small Roblox GUI/service double. Exports
-- actual instantiated widget tree/styles. Not a Roblox Studio renderer.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local NativeRequire=require
local Layout=require('../../src/overhaul_ui/OverhaulUILayout');local Model=require('../../src/overhaul_ui/OverhaulUIModel')
local Catalog=require('../../src/aquarium/AquariumCatalog');local Profile=require('../../src/aquarium/AquariumProfile');local Rules=require('../../src/aquarium/AquariumRules')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local cf=assert(loadstring(fs.readFile("src/submarine/SubmarineConfig.luau")));setfenv(cf,setmetatable({Vector3=Vector3},{__index=getfenv()}));local Config=cf()
local function signal()local s={Functions={}};function s:Connect(fn)table.insert(self.Functions,fn);return {Disconnect=function()for i,c in ipairs(self.Functions)do if c==fn then table.remove(self.Functions,i);break end end end}end;function s:Fire(...)for _,fn in ipairs(table.clone(self.Functions))do fn(...)end end;return s end
local classes={Frame={GuiObject=true},ImageLabel={GuiObject=true},TextLabel={GuiObject=true},TextButton={GuiObject=true,GuiButton=true},TextBox={GuiObject=true},ScrollingFrame={GuiObject=true},ViewportFrame={GuiObject=true},Model={PVInstance=true},Part={PVInstance=true,BasePart=true},MeshPart={PVInstance=true,BasePart=true}}
local signals={InputBegan=true,InputEnded=true,InputChanged=true,Activated=true,SelectionGained=true,SelectionLost=true,Changed=true}
local random=0;local fixtureSize=Vector2.new(1366,768)
local methods={};local mt={}
function methods:IsA(c)return self.ClassName==c or (classes[self.ClassName] and classes[self.ClassName][c])==true end
function methods:GetChildren()return table.clone(self._children)end
function methods:GetDescendants()local a={};local function rec(n)for _,c in ipairs(n._children)do table.insert(a,c);rec(c)end end;rec(self);return a end
function methods:FindFirstChild(n,recursive)for _,x in ipairs(if recursive then self:GetDescendants() else self._children)do if x.Name==n then return x end end end
function methods:FindFirstChildOfClass(c)for _,x in ipairs(self._children)do if x.ClassName==c then return x end end end
function methods:IsDescendantOf(o)local p=self.Parent;while p do if p==o then return true end;p=p.Parent end;return false end
function methods:GetPropertyChangedSignal(k)return signal()end
function methods:GetAttribute(k)return self._attributes[k] end
function methods:SetAttribute(k,v)self._attributes[k]=v end
function methods:WaitForChild(n)return assert(self:FindFirstChild(n),n)end
function methods:Destroy()for _,x in ipairs(table.clone(self._children))do x:Destroy()end;self.Parent=nil end
function methods:Clone()local c=setmetatable({_children={},_attributes=table.clone(self._attributes),_props=table.clone(self._props),_signals={}},mt);c._props.Parent=nil;for _,d in ipairs(self._children)do d:Clone().Parent=c end;return c end
function methods:GetBoundingBox()return CFrame.new(),Vector3.new(6.5,6,12)end
function methods:GetPivot()return CFrame.new()end
function methods:PivotTo()end
mt.__index=function(self,key)
 if methods[key] then return methods[key]end
 if key=='AbsoluteSize' then return fixtureSize-Vector2.new(8,48) end
 if key=='AbsolutePosition' then return Vector2.zero end
 if signals[key] then self._signals[key]=self._signals[key] or signal();return self._signals[key]end
 return self._props[key]
end
mt.__newindex=function(self,key,value)
 if key=='Parent' then local old=self._props.Parent;if old then for i,x in ipairs(old._children)do if x==self then table.remove(old._children,i);break end end end;if value then table.insert(value._children,self)end end
 self._props[key]=value
end
local function instance(c)
 local d={ClassName=c,Name=c,Visible=true,Enabled=true,Size=UDim2.fromOffset(100,100),Position=UDim2.new(),AnchorPoint=Vector2.zero,Rotation=0,BackgroundColor3=Color3.fromRGB(255,255,255),BackgroundTransparency=0,ZIndex=1,LayoutOrder=0,CanvasPosition=Vector2.zero}
 return setmetatable({_children={},_attributes={},_props=d,_signals={}},mt)
end
local Instance={new=instance};local Enum=rb.Enum
local page=instance('PlayerGui');local player=instance('Player');player.UserId=7;page.Parent=player
local supportInput={LastInputTypeChanged=signal(),InputEnded=signal(),InputChanged=signal(),InputBegan=signal(),WindowFocusReleased=signal()}
local mode='Keyboard';function supportInput:GetFocusedTextBox()return nil end;function supportInput:GetLastInputType()return if mode=='Touch' then Enum.UserInputType.Touch elseif mode=='Gamepad' then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard end
local gui={SelectedObject=nil};function gui:GetGuiInset()return Vector2.new(4,36),Vector2.new(4,12)end
local time=1000;local world={CurrentCamera={ViewportSize=fixtureSize}};function world:GetServerTimeNow()return time end
local services={Players={LocalPlayer=player},UserInputService=supportInput,RunService={RenderStepped=signal()},GuiService=gui,HttpService={GenerateGUID=function()random+=1;return 'fixture-'..random end},TweenService={Create=function()return {Play=function()end}end}}
local game={};function game:GetService(k)return assert(services[k],k)end
local mods={OverhaulUILayout=Layout,OverhaulUIModel=Model}
local parent={};for _,key in ipairs({'OverhaulUILayout','OverhaulUIModel','OverhaulUITheme','OverhaulUIViews','OverhaulUIController'})do parent[key]=key end
local function localRequire(key)
 if mods[key] then return mods[key]end
 local code=fs.readFile('src/overhaul_ui/'..key..'.luau');local chunk=assert(loadstring(code,key));local env={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,CFrame=CFrame,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end}}
 setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local result=chunk();mods[key]=result;return result
end
local Controller=localRequire('OverhaulUIController')
local function convert(v)
 local ty=typeof(v);if ty=='UDim2' then return {v.X.Scale,v.X.Offset,v.Y.Scale,v.Y.Offset} elseif ty=='UDim' then return {v.Scale,v.Offset} elseif ty=='Vector2' then return {v.X,v.Y} elseif ty=='Color3' then return {v.R,v.G,v.B} elseif ty=='ColorSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value.R,k.Value.G,k.Value.B})end;return arr elseif ty=='EnumItem' then return tostring(v):match('([^%.]+)$') elseif type(v)=='string' or type(v)=='number' or type(v)=='boolean' then return v end;return nil
end
local keys={'ClassName','Name','Visible','Enabled','Size','Position','AnchorPoint','Rotation','BackgroundColor3','BackgroundTransparency','ZIndex','LayoutOrder','CornerRadius','Thickness','Color','Transparency','Text','Font','TextSize','TextColor3','TextWrapped','TextTruncate','TextXAlignment','TextYAlignment','Padding','PaddingLeft','PaddingRight','PaddingTop','PaddingBottom','CanvasPosition','ClipsDescendants','Selectable','Active','Scale'}
local function serialize(o)
 local props={};for _,k in ipairs(keys)do local value=convert(o[k]);if value~=nil then props[k]=value end end
 local children={};for _,c in ipairs(o:GetChildren())do table.insert(children,serialize(c))end;props.Children=children;return props
end
local function ownerState(fresh)
 local p=Profile.New(7,500);p.Generation=1;p.PlotId='Plot01';assert(Rules.Milestone(p,'Boarded',true,520));assert(Rules.Milestone(p,'Moved',true,522));assert(Rules.Milestone(p,'Sonar','PEBBLEFIN',524));if not fresh then p.Coins=475;local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',545);assert(ok);assert(Rules.Unload(p,546));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},547))end;local out=Rules.View(p,1000);out.Generation=1;out.PlotId='Plot01';return out
end
local function flightState(phase)
 return {OwnerUserId=7,WorldSessionId='fixtureWorld',Generation=2,VehicleId='fixtureSub',Revision=2,Phase=phase,CrashSequence=if phase=='Crash' then 1 else 0,CrashEndsAt=if phase=='Crash' then 1002.4 else 0,LastRecovery=if phase=='Crash' then 'Crash' else nil,FrameId='GUPPY-01',RegionId='StormglassBasin',WaterType='Freshwater',DepthMeters=18,Hull=if phase=='Crash' then 0 else 92,HullMax=100,Shield=34,ShieldMax=50,CanBoard=phase=='Docked',CanDock=false,AutoStabilise=false}
end
local target={Id='fishA',CanCatchNow=true,SpeciesId='PEBBLEFIN',Name='Pebblefin',Rarity='Common',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1}
local specs={{Name='desktop_exploration',Size={1366,768},Mode='Keyboard',Phase='Flight'}, {Name='phone_capture',Size={390,844},Mode='Touch',Phase='Capture'}, {Name='landscape_capture',Size={844,390},Mode='Touch',Phase='Capture'}, {Name='aquarium_register',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true},{Name='phone_aquarium',Size={390,844},Mode='Touch',Phase='Docked',Plot=true},{Name='hangar_desktop',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar'},{Name='aquarium_build_phone',Size={390,844},Mode='Touch',Phase='Docked',Plot=true,Panel='Build'},{Name='neighbor_visit',Size={1280,720},Mode='Keyboard',Phase='Docked',Visit=true,Panel='Visit'},{Name='aquarium_animals',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Animals'},{Name='daily_rewards',Size={390,844},Mode='Touch',Phase='Docked',Plot=true,Panel='DailyRewards'},{Name='quest_log',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Quests'},{Name='garage_manta',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar',Frame='MANTA-02'}, {Name='garage_phone',Size={390,844},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='TORTOISE-03'}, {Name='crash_sink',Size={1366,768},Mode='Keyboard',Phase='Crash'}, {Name='crash_recovery',Size={390,844},Mode='Touch',Phase='Docked',Recovery=true}, {Name='expedition_cargo',Size={1366,768},Mode='Keyboard',Phase='Flight',Panel='Inventory',Cargo=true}, {Name='expansion_pad',Size={390,844},Mode='Touch',Phase='Docked',Panel='Expansion',Expansion='ReefWing',Plot=true}, {Name='comfort_settings',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Settings'}}
local function fixtureModel(name)
 local m=instance('Model');m.Name=name;local part=instance('MeshPart');part.Name='AuthoredPreviewMesh';part.Parent=m;return m
end
local out={}
for _,f in ipairs(specs)do
 fixtureSize=Vector2.new(f.Size[1],f.Size[2]);world.CurrentCamera.ViewportSize=fixtureSize;mode=f.Mode;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad'
 local ui=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,aimDelta=function()end,owner=function()end,visit=function()end,requestPlots=function()end,getFrameTemplate=function(id)if Config.Frames[id] then return fixtureModel(id)end end,getCreatureTemplate=function(id)if id=="PEBBLEFIN" then return fixtureModel(id)end end}})
 ui:start();ui:setSession('fixtureWorld');local vs=flightState(f.Phase);if f.Recovery then vs.CrashRecoveryId='Escrow_fixture';vs.CrashRecoveryPending=true;vs.DockBusy=true;vs.CanBoard=false;vs.LastRecovery='Crash'end;assert(ui:applyVehicle(vs));local os=ownerState(f.Phase~="Docked");if f.Cargo then local pp=Profile.New(7,500);pp.Generation=1;pp.PlotId='Plot01';assert(Rules.SecureSpecimen(pp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550));os=Rules.View(pp,1000);os.Generation=1;os.PlotId='Plot01' end;if f.Recovery then local pp=Profile.New(7,500);pp.Generation=1;pp.PlotId='Plot01';pp.Coins=153;local exp='fixtureWorld:7:2:trip:1';assert(Rules.SecureSpecimen(pp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550,nil,exp));assert(Rules.PrepareCrashCargo(pp,'Escrow_fixture',exp,551));os=Rules.View(pp,1000);os.Generation=1;os.PlotId='Plot01'end;assert(ui:applyProfile(os));if f.Phase=='Docked' then ui:setContext({NearHarbor=true,NearDock=true})end
 if f.Phase=='Flight' or f.Phase=='Capture' then assert(ui:applyCapture({SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase=if f.Phase=='Capture' then 'AIM' else 'IDLE',Target=if f.Phase=='Capture' then target else nil,SelectedTarget=target,CanEnter=true,Creatures={target},PodCount=0,PodCapacity=3,SonarReadyAt=990,CaptureEnabled=f.Phase=='Capture',WindowActive=f.Phase=='Capture',CaptureDeadline=1006,WindowDuration=8,Control={Slots={{Slot=1,ItemId='Gear_7_1',WeaponId='BubbleRepeater',Name='Bubble Repeater',Phase='Ready',ReadyAt=990}}}}))end
 if f.Plot then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true,Name='My aquarium'});ui:setContext({OwnPlot=true,NearRegister=true,NearBuild=true,NearForge=true,NearDock=true,NearTankId="TankStarterA"})end
 if f.Visit then ui:setViewedPlot({PlotId='Plot02',OwnerUserId=8,Generation=3,Occupied=true,Name='Coral Garden',Tanks={TankStarterA={RoomId='StarterHall',WaterType='Freshwater',SizeClass='Small',Specimen={SpeciesId='PEBBLEFIN',SizeClass='Standard',Featured=true,Count=1}}}})end
 if f.Frame then ui.Model.SelectedFrame=f.Frame end;if f.Expansion then ui.ExpansionRoom=f.Expansion;ui:setContext({OwnPlot=true,NearExpansionRoomId=f.Expansion,NearHarbor=true})end;if f.Panel then ui:open(f.Panel)end
 out[f.Name]={Size=f.Size,Tree=serialize(ui.Screen)};ui:destroy()
end
-- First-join source fixtures: use durable server progression mutations, then
-- instantiate the SAME real UI, with a route adapter that records the exact
-- requested world marker. Rasterizer labels world projection illustrative.
local function tutorialProfile(stage)
 local p=Profile.New(7,500);p.Generation=1;p.PlotId='Plot01';p.Preferences.ReducedMotion=true
 if stage>=2 then assert(Rules.Milestone(p,'Boarded',true,520))end
 if stage>=3 then assert(Rules.Milestone(p,'Moved',true,522))end
 if stage>=4 then assert(Rules.Milestone(p,'Sonar','PEBBLEFIN',524))end
 local receipt=nil;if stage>=5 then local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',540);assert(ok);receipt=r end
 if stage>=6 then assert(Rules.Unload(p,545))end
 if stage>=7 then assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterA'},548))end
 if stage>=8 then assert(Rules.ApplyOwner(p,'CollectIncome',{},980));for _,quest in ipairs({'FirstContact','FirstCapture','BringItHome','YourFirstExhibit'})do Rules.ApplyOwner(p,'ClaimQuest',{Kind='Achievements',QuestId=quest},981)end end
 if stage>=9 then assert(Rules.ApplyOwner(p,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'},982))end
 local dto=Rules.View(p,1000);dto.Generation=1;dto.PlotId='Plot01';return dto
end
local walkthrough={{'tutorial_01_board',1,'Keyboard','Docked',1366,768},{'tutorial_02_move',2,'Touch','Flight',844,390},{'tutorial_03_sonar',3,'Touch','Flight',390,844},{'tutorial_04_capture',4,'Gamepad','Flight',1280,720},{'tutorial_05_return',5,'Keyboard','Flight',1280,720},{'tutorial_06_exhibit',6,'Touch','Docked',390,844},{'tutorial_07_collect',7,'Gamepad','Docked',1280,720},{'tutorial_08_upgrade',8,'Keyboard','Docked',1366,768},{'tutorial_09_complete',9,'Keyboard','Docked',1280,720}}
for _,f in ipairs(walkthrough)do
 local name,stage,device,phase,w,h=table.unpack(f);fixtureSize=Vector2.new(w,h);world.CurrentCamera.ViewportSize=fixtureSize;mode=device;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad';local route=nil
 local ui=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,aimDelta=function()end,owner=function()end,visit=function()return true end,guideStation=function()return true end,guideTutorial=function(kind,id,position,label)route={Kind=kind,Id=id,Text=label};return true end,clearTutorialGuide=function()route=nil end,getCreatureTemplate=function(id)if id=='PEBBLEFIN' then return fixtureModel(id)end end,getFrameTemplate=function(id)if id=='GUPPY-01' then return fixtureModel(id)end end}})
 ui:setSession('fixtureWorld');ui:start();local state=flightState(phase);state.CanBoard=stage==1;ui:applyVehicle(state);local profile=tutorialProfile(stage);ui:applyProfile(profile)
 if phase=='Flight' then local chosen=stage==4;ui:applyCapture({SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase='IDLE',SelectedTarget=chosen and target or nil,CanEnter=chosen,Creatures={target},PodCount=stage==5 and 1 or 0,PodCapacity=3,SonarReadyAt=990})end
 if stage==6 or stage==7 then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});ui:setContext({OwnPlot=true,NearTankId='TankStarterA',NearRegister=stage==7});if stage==6 then ui:open('Animals')end end
 if stage==8 then if profile.Tutorial.Target=='OwnBuildTerminal' then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});ui:setContext({OwnPlot=true,NearBuild=true});ui:open('Build')else ui:setContext({NearForge=true,NearDock=true});ui:open('Hangar')end end
 out[name]={Size={w,h},Tree=serialize(ui.Screen),WorldGuide=route,Stage=profile.Tutorial.Id,Title=profile.Tutorial.Title};ui:destroy()
end
-- Behavior tests invoke the actual constructed production GUI callbacks and
-- injected protocol adapter (not a screenshot-only mock).
local routed={};local function log(kind,a,b)table.insert(routed,{Kind=kind,Action=a,Payload=b});return true end
local function last(kind,action)local a=routed[#routed];assert(a and a.Kind==kind and a.Action==action,'Unexpected routed action '..tostring(a and a.Action));return a.Payload end
local count=0;local function check(x,msg)count+=1;assert(x,msg)end
local tested=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={invoke=function(a,b)return log('vehicle',a,b)end,setInputEnabled=function(value)log('input','Enabled',value)end,setHeldAxis=function(a,b)return log('axis',a,b)end,setContext=function(a)return log('context',a)end,capture=function(a,b)return log('capture',a,b)end,aimDelta=function()end,owner=function(cmd)return log('owner',cmd.Action,cmd)end,visit=function(id)return log('route','Visit',id)end,guideStation=function(k,id)return log('route',k,id)end,requestPlots=function()end}})
tested:setSession('fixtureWorld');tested:start();local v=flightState('Docked');check(tested:applyVehicle(v),'vehicle admitted')
local initial=Profile.New(7,500);initial.Generation=1;initial.PlotId='Plot01';local a=Rules.View(initial,1000);a.Generation=1;a.PlotId='Plot01';check(tested:applyProfile(a),'initial owner')
tested.Buttons.Primary.Object.Activated:Fire();last('vehicle','Board');check(true,'actual Board button')
v=flightState('Flight');v.Revision=3;check(tested:applyVehicle(v),'flight state')
local snap={SessionId='fixtureWorld:2:fixtureSub',ServerTime=1001,Phase='IDLE',Creatures={target},SelectedTarget=target,CanEnter=true,PodCount=0,PodCapacity=3,SonarReadyAt=990}
check(tested:applyCapture(snap),'idle state');tested.Buttons.Primary.Object.Activated:Fire();check(last('capture','Enter').TargetId==target.Id,'selected target Enter exact')
v=flightState('Capture');v.Revision=4;tested:applyVehicle(v);local cap=table.clone(snap);cap.ServerTime=1002;cap.Phase='AIM';cap.Target=target;cap.CaptureEnabled=true;tested:applyCapture(cap);tested.Buttons.Primary.Object.Activated:Fire();check(next(last('capture','Grab'))==nil,'Grab has no forbidden TargetId')
local hostile={Id='fishB',SpeciesId='BRISTLEBACK',CanCatchNow=false,Name='Bristleback',State='CRUISE',Guard=92,GuardMax=92,Stagger=0,StaggerThreshold=65,Rarity='Rare'}
v=flightState('Flight');v.Revision=5;tested:applyVehicle(v);snap=table.clone(snap);snap.ServerTime=1003;snap.SelectedTarget=hostile;snap.Creatures={hostile};snap.Control={Slots={{Slot=1,ItemId='Gear_7_1',WeaponId='BubbleRepeater',Phase='Ready',ReadyAt=990}}};tested:applyCapture(snap);tested.Buttons.Primary.Object.Activated:Fire();local sent=last('capture','Control');check(sent.TargetId==hostile.Id and sent.Intent=='Tap' and sent.Slot==1,'control Tap exact')
snap=table.clone(snap);snap.ServerTime=1004;snap.Control={Slots={{Slot=2,ItemId='Gear_7_2',WeaponId='ArcLance',Phase='Ready',ReadyAt=990}}};tested:applyCapture(snap);check(tested:selectControlSlot(2),'real slot2');local pointer={UserInputType=Enum.UserInputType.Touch};tested.Buttons.Primary.Object.InputBegan:Fire(pointer);check(last('capture','Control').Intent=='Hold','Arc contact begins');time+=.2;tested:_stepControl();check(last('capture','Control').Intent=='Hold','held Arc refresh');supportInput.InputEnded:Fire(pointer);check(last('capture','Control').Intent=='Release','Arc release');local n=#routed;tested.Buttons.Primary.Object.Activated:Fire();check(#routed==n,'release not accidental second action');time+=.4
v=flightState('Capture');v.Revision=6;tested:applyVehicle(v);local boss={Id='boss',SpeciesId='MIREMAW',Name='Miremaw',Rarity='Apex',Guard=600,GuardMax=600,Stagger=0,StaggerThreshold=150}
local tether={SessionId='fixtureWorld:2:fixtureSub',ServerTime=1005,Phase='TETHER',Target=boss,Creatures={boss},Tether={Stage=1,Tension=.45,Progress=.34,State='SAFE'},PodCount=0,PodCapacity=3};tested:applyCapture(tether);tested.Buttons.Primary.Object.InputBegan:Fire(pointer);check(last('capture','Reel').Intent=='Pull','tether pull');supportInput.InputEnded:Fire(pointer);check(last('capture','Reel').Intent=='Steady','tether steady release');tested.Buttons.Secondary.Object.InputBegan:Fire(pointer);check(last('capture','Reel').Intent=='Ease','tether ease');tested:open('More');local found=false;for _,x in ipairs(routed)do if x.Kind=='capture' and x.Action=='Reel' and x.Payload.Intent=='Steady' then found=true end end;check(found,'modal neutral');tested:open(nil)
v=flightState('Docked');v.Revision=7;tested:applyVehicle(v);local own=ownerState(false);own.Coins=1000;tested:applyProfile(own);tested:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});tested:setContext({OwnPlot=true,NearBuild=true,NearRegister=true,NearTankId='TankStarterA',NearForge=true})
tested:owner('BuyTank',{TankId='TankStarterC'});local cmd=last('owner','BuyTank');check(cmd.Payload.TankId=='TankStarterC','optional exact tank');check(tested.Model.Private.Aquarium.Tanks.TankStarterC==nil,'no optimistic tank');tested:applyOwnerReceipt({Ok=false,Reason='SavePending',Generation=1,Sequence=cmd.Sequence,RequestId=cmd.RequestId});time+=2;tested:retryOwner();check(last('owner','BuyTank').RequestId==cmd.RequestId,'same durable retry ID');tested:applyOwnerReceipt({Ok=false,Reason='InsufficientCoins',Generation=1,Sequence=cmd.Sequence,RequestId=cmd.RequestId});check(tested.Model.Pending==nil,'terminal reject clear')
tested:setViewedPlot({PlotId='Plot02',OwnerUserId=8,Generation=1,Occupied=true,Name='Guest',Coins=99999});tested:setContext({OwnPlot=false});n=#routed;tested:owner('Sell',{SpecimenId='unknown',Confirm=true});check(#routed==n,'visitor no owner mutation');check(tested.Model.ViewedPlot.Coins==nil,'no public Coins')
check(tested:changeSetting('CameraSensitivity',1.5),'actual sensitivity control');local prefCmd=last('owner','UpdatePreferences');check(prefCmd.Payload.Key=='CameraSensitivity' and prefCmd.Payload.Value==1.5,'exact preference payload');check(tested.Settings.Sensitivity==1.5 and tested.Model.Private.Preferences.CameraSensitivity~=1.5,'immediate preview no false durable state');tested:applyOwnerReceipt({Ok=false,Reason='SavePending',Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Settings.Sensitivity==1.5,'pending preference preview retained');tested:applyOwnerReceipt({Ok=false,Reason='InvalidPreference',Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Settings.Sensitivity==tested.Model.Private.Preferences.CameraSensitivity,'rejected preview restored')
check(tested:changeSetting('AimAssist',false),'actual capture guidance setting');prefCmd=last('owner','UpdatePreferences');check(player:GetAttribute('TT_SubAimAssist')==false,'canonical local guidance attribute');local pref=Profile.New(7,500);assert(Rules.ApplyOwner(pref,'UpdatePreferences',{Key='AimAssist',Value=false},1000));local confirmed=Rules.View(pref,1000);confirmed.PlotId='Plot01';confirmed.Generation=1;tested:applyOwnerReceipt({Ok=true,State=confirmed,Result={Key='AimAssist',Value=false},Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Model.Private.Preferences.AimAssist==false,'actual preference durable confirmation')
tested:owner('ClaimDailyReward',{DayKey=own.DailyRewards.DayKey,TrackIndex=own.DailyRewards.NextIndex});cmd=last('owner','ClaimDailyReward');check(cmd.Payload.DayKey==own.DailyRewards.DayKey,'global private reward exact')
-- Crash screen: authoritative zero HP suppresses all input and controls.
local crashState=flightState('Crash');crashState.Revision=8;check(tested:applyVehicle(crashState),'server crash snapshot');check(tested.CrashLayer.Visible and not tested.Root.Visible,'only crash caption visible');check(not tested:open('More') and not tested:primaryAction(),'crash blocks menus/primary');check(not tested:applyCapture(snap),'late capture rejected');check(last('input','Enabled')==false,'actual control disabled')
v=flightState('Docked');v.Revision=9;v.LastRecovery='Crash';v.CrashSequence=1;tested:applyVehicle(v);check(not tested.CrashLayer.Visible and tested.Root.Visible,'actual dock restored');check(last('input','Enabled')==true,'actual controls restored')
tested:setViewedPlot(nil);tested:setContext({NearHarbor=true});check(tested:open('Hangar'),'Garage direct docked');local arrow=tested.Wide and tested.Wide:FindFirstChild('NextFrame',true) or tested.Body and tested.Body:FindFirstChild('NextFrame',true);check(arrow~=nil,'real carousel next button');local selected=tested.Model.SelectedFrame;arrow.Activated:Fire();check(tested.Model.SelectedFrame~=selected,'actual carousel page switches');tested:open(nil)
v=flightState('Flight');v.Revision=10;tested:applyVehicle(v);tested.Buttons.Index.Object.Activated:Fire();check(tested.Model.Panel=='Inventory','actual CARGO button opens sealed inventory');check(not tested.Model:canOwnerAction('Sell',{}),'inventory read-only mid-dive');tested:open(nil)
-- Canonical cargo escrow fixture, matching actual current carrier.
local recovery=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={invoke=function(a,b)return log('vehicle',a,b)end,setInputEnabled=function(value)log('input','Enabled',value)end,setContext=function(a)return log('context',a)end,owner=function(d)return log('owner',d.Action,d)end}})
recovery:setSession('fixtureWorld');recovery:start();local rp=Profile.New(7,500);rp.Coins=153;local exp='fixtureWorld:7:2:trip:1';check(Rules.SecureSpecimen(rp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550,nil,exp),'actual recovery fish');check(Rules.PrepareCrashCargo(rp,'Escrow_widget',exp,551),'actual durable escrow');local rs=Rules.View(rp,1000);rs.Generation=1;rs.PlotId='Plot01';local rv=flightState('Docked');rv.DockBusy=true;rv.CrashRecoveryId='Escrow_widget';rv.CrashRecoveryPending=true;rv.LastRecovery='Crash';recovery:applyVehicle(rv);recovery:applyProfile(rs)
check(recovery.RecoveryPanel.Visible and recovery.RecoverButton.Enabled and recovery.LeaveButton.Enabled,'two actual explicit choices')
check(string.find(recovery.RecoverButton.Text.Text,'16 COINS')~=nil,'actual authoritative fee')
recovery.RecoverButton.Object.Activated:Fire();local recoverReq=last('owner','ResolveCrash');check(recoverReq.Payload.EscrowId=='Escrow_widget' and recoverReq.Payload.Choice=='Recover','exact explicit recover button')
check(recovery.Model.Private.Coins==153,'no optimistic debit')
recovery:applyOwnerReceipt({Ok=false,Reason='RateLimited',RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence});check(recovery.RecoveryText.Text:find('Please try again',1,true)~=nil and recovery.RecoverButton.Enabled and recovery.Model.Private.Coins==153,'rejected payment remains visible and can be explicitly retried')
recovery.RecoverButton.Object.Activated:Fire();local nextRecover=last('owner','ResolveCrash');check(nextRecover.RequestId~=recoverReq.RequestId and nextRecover.Payload.EscrowId==recoverReq.Payload.EscrowId and nextRecover.Sequence==recoverReq.Sequence,'terminal rejection permits exact new explicit retry no charge');recoverReq=nextRecover
recovery:applyOwnerReceipt({Ok=false,Reason='SavePending',RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence});time+=2;recovery:_render();recovery.RecoveryRetry.Object.Activated:Fire();check(last('owner','ResolveCrash').RequestId==recoverReq.RequestId,'same payment retry')
local success,result=Rules.ResolveCrash(rp,'Escrow_widget','Recover',1001);check(success and result.Count==1 and result.CoinsSpent==16,'actual recovery confirmed')
local updated=Rules.View(rp,1002);updated.Generation=1;updated.PlotId='Plot01';recovery:applyOwnerReceipt({Ok=true,RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence,Result=result,State=updated});check(recovery.Model.Private.Coins==137 and recovery.RecoveryPanel.Visible,'confirmed debit, carrier clearance still waiting')
rv=flightState('Docked');rv.Revision=3;recovery:applyVehicle(rv);check(not recovery.RecoveryPanel.Visible and recovery.Root.Visible,'recovery cleared after real vehicle release');recovery:destroy()
-- Touch reach is real reticle depth only in AIM, and switches back to
-- movement while STEER is selected. Focus release invalidates held reach.
mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;supportInput.GamepadEnabled=false
local axes,aims={},{};local tr=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,setHeldAxis=function(a,v,src)table.insert(axes,{Axis=a,Value=v,Source=src})end,aimDelta=function(x,y,z)table.insert(aims,z)end,capture=function()end}})
tr:setSession('fixtureWorld');tr:start();local cv=flightState('Capture');tr:applyVehicle(cv);local captureAim=table.clone(cap);captureAim.ServerTime=1010;captureAim.Phase='AIM';tr:applyCapture(captureAim)
check(tr.Buttons.Rise.Text.Text=='FAR' and tr.Buttons.Dive.Text.Text=='NEAR','AIM depth button labels')
local finger={UserInputType=Enum.UserInputType.Touch};local axisN=#axes;tr.Buttons.Rise.Object.InputBegan:Fire(finger);services.RunService.RenderStepped:Fire(.05);check(#axes==axisN and #aims>0 and aims[#aims]>0,'FAR updates aim depth, not vehicle heave')
supportInput.InputEnded:Fire(finger);local oldAim=#aims;services.RunService.RenderStepped:Fire(.05);check(#aims==oldAim,'release stops aim depth')
tr.Buttons.Dive.Object.InputBegan:Fire(finger);services.RunService.RenderStepped:Fire(.05);check(aims[#aims]<0,'NEAR updates negative depth')
supportInput.WindowFocusReleased:Fire();oldAim=#aims;services.RunService.RenderStepped:Fire(.05);check(#aims==oldAim,'focus loss clears held reach')
tr.Buttons.AimToggle.Object.Activated:Fire();check(tr.Buttons.Rise.Text.Text=='RISE','STEER restores actual movement controls');tr.Buttons.Rise.Object.InputBegan:Fire(finger);check(axes[#axes].Axis=='Heave' and axes[#axes].Value==1,'STEER Rise uses normal vehicle axis');supportInput.InputEnded:Fire(finger);tr:destroy()
-- Actual native widget paging and focus regression: 1000 owner records
-- use at most twelve rendered viewport models, including mobile, mouse
-- and controller. Exact ancestor path restores the selected record's
-- Action/Details, not the first generically named button in the next tree.
local big=Profile.New(7,500);big.Generation=1;big.PlotId='Plot01';big.NextSpecimen=Catalog.SpecimenCap+1
for i=1,Catalog.SpecimenCap do local id='Specimen_7_'..i;big.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Standard',Count=1,Quality='Secure',Location='Stored',CapturedAt=500,MassGrams=Catalog.SpecimenMassGrams('PEBBLEFIN','Standard',1)}end
big.FishIndex.PEBBLEFIN={FirstAt=500,BestSize='Standard',Count=Catalog.SpecimenCap}
local bigState=Rules.View(big,1000);bigState.Generation=1;bigState.PlotId='Plot01'
local function countViews(body)local n=0;for _,d in ipairs(body:GetDescendants())do if d:IsA('ViewportFrame') then n+=1 end end;return n end
for _,device in ipairs({'Keyboard','Touch','Gamepad'})do
 mode=device;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad';fixtureSize=if device=='Touch' then Vector2.new(390,844)else Vector2.new(1366,768);world.CurrentCamera.ViewportSize=fixtureSize
 local pager=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,getCreatureTemplate=function(id)return fixtureModel(id)end,owner=function(cmd)return log('owner',cmd.Action,cmd)end}})
 pager:setSession('fixtureWorld');pager:start();pager:applyVehicle(flightState('Docked'));pager:applyProfile(bigState);pager:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});pager:setContext({OwnPlot=true,NearHarbor=true});pager:open('Animals')
 check(countViews(pager.Body)==12 and pager.AnimalPage==1,'native bounded preview page '..device)
 local nextPage=pager.Body:FindFirstChild('NextPage',true);check(nextPage and nextPage.Selectable,'next page accessible '..device);nextPage.Activated:Fire();check(pager.AnimalPage==2 and countViews(pager.Body)==12,'actual next page bounded '..device)
 if device=='Gamepad' then
  local details={};for _,d in ipairs(pager.Body:GetDescendants())do if d.Name=='Details' and d:IsA('GuiButton') then table.insert(details,d)end end
  check(#details==12,'repeated semantic control names actual');local original=details[2];local itemName=original.Parent.Name;gui.SelectedObject=original;pager:refreshModal()
  check(gui.SelectedObject and gui.SelectedObject.Name=='Details' and gui.SelectedObject.Parent.Name==itemName,'same exact record/action ancestry restored')
  pager.AnimalFilter='Pod';pager.Model.SelectedSpecimen=nil;pager.AnimalPage=1;pager:refreshModal();check(gui.SelectedObject==pager.Close.Object,'missing exact focused record falls back safe Close')
  pager.AnimalFilter='All';pager:refreshModal()
 end
 local prev=pager.Body:FindFirstChild('PreviousPage',true);if pager.AnimalPage>1 then prev.Activated:Fire();check(pager.AnimalPage==1 and countViews(pager.Body)==12,'actual previous page bounded '..device)end
 pager.AnimalPage=84;pager.Model.SelectedSpecimen=nil;pager:refreshModal();check(countViews(pager.Body)==4,'last real page accessible '..device);check(not pager.Body:FindFirstChild('NextPage',true).Selectable,'last page disabled '..device);pager:destroy()
end
-- Real UI audio callback wiring. The local UI may only emit explicit
-- panel/select cues; durable success/error/capture remains WorldAudio.
mode='Keyboard';supportInput.TouchEnabled=false;supportInput.KeyboardEnabled=true;supportInput.GamepadEnabled=false
local cues,requests={},{}
local soundUI=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,uiCue=function(key,gain)table.insert(cues,{Key=key,Gain=gain});return true end,owner=function(d)table.insert(requests,d)end,requestPlots=function()end,getFrameTemplate=function(id)return fixtureModel(id)end}})
soundUI:setSession('fixtureWorld');soundUI:start();soundUI:applyVehicle(flightState('Docked'));soundUI:applyProfile(ownerState(false));soundUI:setContext({NearHarbor=true})
check(#cues==0,'no UI audio during boot/snapshot/context')
soundUI.Buttons.More.Object.Activated:Fire();check(#cues==1 and cues[1].Key=='UI.PanelOpen' and cues[1].Gain<1,'explicit More open once')
soundUI:refreshModal();soundUI:_render();soundUI:open('More',true);check(#cues==1,'rebuild/unchanged open never sounds')
local garageButton=soundUI.Body:FindFirstChild('Hangar',true);garageButton.Activated:Fire();check(#cues==2 and cues[2].Key=='UI.PanelOpen','explicit Garage navigation once')
local container=soundUI.Wide or soundUI.Body;local nextFrame=container:FindFirstChild('NextFrame',true);nextFrame.Activated:Fire();check(#cues==3 and cues[3].Key=='UI.Select','actual frame selection click once')
soundUI:refreshModal();check(#cues==3,'Garage rebuild no cue')
soundUI.Close.Object.Activated:Fire();check(#cues==4 and cues[4].Key=='UI.PanelClose','explicit close once')
soundUI:open('Quests');check(#cues==4,'automatic/programmatic opening silent')
local weekly=soundUI.Body:FindFirstChild('Weekly',true);weekly.Activated:Fire();check(#cues==5 and cues[5].Key=='UI.Select','actual changed quest tab sound')
soundUI.Body:FindFirstChild('Weekly',true).Activated:Fire();check(#cues==5,'unchanged tab silent')
local d=soundUI.Model.Private.DailyRewards;soundUI:owner('ClaimDailyReward',{DayKey=d.DayKey,TrackIndex=d.NextIndex});check(#requests==1 and #cues==5,'no local confirm on owner request')
local req=requests[1];soundUI:applyOwnerReceipt({Ok=false,Reason='RateLimited',RequestId=req.RequestId,Sequence=req.Sequence});check(#cues==5,'terminal owner error stays central')
check(not soundUI:uiCue('UI.Confirm') and #cues==5,'UI cannot synthesize confirmed receipt sound')
soundUI:setSession('differentWorld');check(#cues==5,'automatic session close silent')
soundUI:destroy()
print('Actual GUI callback protocol checks: '..count);tested:destroy()
fs.writeFile('assets/previews/overhaul_ui/widget_fixture.json',serde.encode('json',out))
print('Production GUI modules instantiated and serialized: '..tostring(#specs+#walkthrough)..' headless view fixtures')
