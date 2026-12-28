-- Executable headless UI fixture: runs the production screen controller, theme,
-- reducer and view modules against a small Roblox GUI/service double. Exports
-- actual instantiated widget tree/styles. Not a Roblox Studio renderer.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local NativeRequire=require
local CreatureCatalog=require('../../src/subcapture/CreatureCatalog')
local WorldConfig=require('../../src/overhaul_world/WorldConfig');local MapRules=require('../../src/overhaul_ui/OverhaulUIMapRules')
local Layout=require('../../src/overhaul_ui/OverhaulUILayout');local Model=require('../../src/overhaul_ui/OverhaulUIModel')
local Catalog=require('../../src/aquarium/AquariumCatalog');local Profile=require('../../src/aquarium/AquariumProfile');local Rules=require('../../src/aquarium/AquariumRules')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local NumberSequence,NumberSequenceKeypoint=rb.NumberSequence,rb.NumberSequenceKeypoint
local cf=assert(loadstring(fs.readFile("src/submarine/SubmarineConfig.luau")));setfenv(cf,setmetatable({Vector3=Vector3},{__index=getfenv()}));local Config=cf()
local navCode=assert(loadstring(fs.readFile("src/submarine/SubmarineMapNavigation.luau")))
setfenv(navCode,setmetatable({Vector3=Vector3,require=function(path)if path=='./SubmarineConfig' then return Config elseif path=='../overhaul_world/WorldConfig' then return WorldConfig elseif path=='../overhaul_ui/OverhaulUIMapRules' then return MapRules else return NativeRequire(path)end end},{__index=getfenv()}));local Navigation=navCode()

local function signal()local s={Functions={}};function s:Connect(fn)table.insert(self.Functions,fn);return {Disconnect=function()for i,c in ipairs(self.Functions)do if c==fn then table.remove(self.Functions,i);break end end end}end;function s:Fire(...)for _,fn in ipairs(table.clone(self.Functions))do fn(...)end end;return s end
local classes={Frame={GuiObject=true},ImageLabel={GuiObject=true},TextLabel={GuiObject=true},TextButton={GuiObject=true,GuiButton=true},TextBox={GuiObject=true},ScrollingFrame={GuiObject=true},ViewportFrame={GuiObject=true},Model={PVInstance=true},Part={PVInstance=true,BasePart=true},MeshPart={PVInstance=true,BasePart=true}}
local signals={InputBegan=true,InputEnded=true,InputChanged=true,Activated=true,SelectionGained=true,SelectionLost=true,MouseEnter=true,MouseLeave=true,Changed=true}
local random=0;local fixtureSize=Vector2.new(1366,768)
local methods={};local mt={}
methods.PerfMeter=nil -- optional counters, only enabled in the render-budget regression
function methods:IsA(c)return self.ClassName==c or (classes[self.ClassName] and classes[self.ClassName][c])==true end
function methods:GetChildren()return table.clone(self._children)end
function methods:GetDescendants()local a={};local function rec(n)for _,c in ipairs(n._children)do table.insert(a,c);rec(c)end end;rec(self);if methods.PerfMeter and self.Name=="HUD"then methods.PerfMeter.HudVisits+=#a end;return a end
function methods:FindFirstChild(n,recursive)for _,x in ipairs(if recursive then self:GetDescendants() else self._children)do if x.Name==n then return x end end end
function methods:FindFirstChildOfClass(c)for _,x in ipairs(self._children)do if x.ClassName==c then return x end end end
function methods:IsDescendantOf(o)local p=self.Parent;while p do if p==o then return true end;p=p.Parent end;return false end
function methods:GetPropertyChangedSignal(k)return signal()end
function methods:GetAttribute(k)return self._attributes[k] end
function methods:SetAttribute(k,v)self._attributes[k]=v end
function methods:WaitForChild(n)return assert(self:FindFirstChild(n),n)end
function methods:Destroy()for _,x in ipairs(table.clone(self._children))do x:Destroy()end;self.Parent=nil end
function methods:ClearAllChildren()for _,x in ipairs(self:GetChildren())do x:Destroy()end end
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
 if methods.PerfMeter and key=='Visible' and self._props[key]~=value then methods.PerfMeter.VisibilityChanges+=1 end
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
local function serviceNode(name)local a={};function a:WaitForChild(k)if k=='CreatureCatalog' then return k end;return serviceNode(k)end;return a end
local services={ReplicatedStorage=serviceNode('ReplicatedStorage'),Players={LocalPlayer=player},UserInputService=supportInput,RunService={RenderStepped=signal()},GuiService=gui,HttpService={GenerateGUID=function()random+=1;return 'fixture-'..random end},TweenService={Create=function()return {Play=function()end}end}}
local game={};function game:GetService(k)return assert(services[k],k)end
local mods={OverhaulUILayout=Layout,OverhaulUIModel=Model,CreatureCatalog=CreatureCatalog,WorldConfig=WorldConfig}
local parent={};for _,key in ipairs({'OverhaulUILayout','OverhaulUIModel','OverhaulUITheme','OverhaulUIIconArt','OverhaulUIViews','OverhaulUICollectionViews','OverhaulUICollectionViewRules','OverhaulUIJournalRules','OverhaulUIJournalViews','OverhaulUIGarageViews','OverhaulUIMapRules','OverhaulUIMapView','OverhaulUIMiniMapRules','OverhaulUIMiniMapView','OverhaulUIHudComponents','OverhaulUIHudIconArt','OverhaulDockReceiptRules','OverhaulDockReceiptView','OverhaulUIController'})do parent[key]=key end
local function localRequire(key)
 if mods[key] then return mods[key]end
 local code=fs.readFile('src/overhaul_ui/'..key..'.luau');local chunk=assert(loadstring(code,key));local env={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,NumberSequence=NumberSequence,NumberSequenceKeypoint=NumberSequenceKeypoint,CFrame=CFrame,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end}}
 setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local result=chunk();mods[key]=result;return result
end
local Controller=localRequire('OverhaulUIController')
local function convert(v)
 local ty=typeof(v);if ty=='UDim2' then return {v.X.Scale,v.X.Offset,v.Y.Scale,v.Y.Offset} elseif ty=='UDim' then return {v.Scale,v.Offset} elseif ty=='Vector2' then return {v.X,v.Y} elseif ty=='Color3' then return {v.R,v.G,v.B} elseif ty=='ColorSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value.R,k.Value.G,k.Value.B})end;return arr elseif ty=='NumberSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value,k.Envelope})end;return arr elseif ty=='EnumItem' then return tostring(v):match('([^%.]+)$') elseif type(v)=='string' or type(v)=='number' or type(v)=='boolean' then return v end;return nil
end
local keys={'ClassName','Name','Visible','Enabled','Size','Position','AnchorPoint','Rotation','BackgroundColor3','BackgroundTransparency','ZIndex','LayoutOrder','CornerRadius','Thickness','Color','Transparency','Text','Font','TextSize','TextColor3','TextStrokeColor3','TextStrokeTransparency','TextWrapped','TextScaled','MinTextSize','MaxTextSize','Image','ScaleType','AspectRatio','AspectType','DominantAxis','TextTruncate','TextXAlignment','TextYAlignment','Padding','PaddingLeft','PaddingRight','PaddingTop','PaddingBottom','CanvasPosition','ClipsDescendants','Selectable','Active','Scale'}
local function serialize(o)
 local props={};for _,k in ipairs(keys)do local value=convert(o[k]);if value~=nil then props[k]=value end end;if o:GetAttribute('MobileFraming')==true then props.MobileFraming=true end;local hd=o:GetAttribute('TT_StyleBSprite');if type(hd)=='string'then props.StyleBSprite=hd;props.StyleBSpriteDisabled=o:GetAttribute('TT_StyleBSpriteDisabled')==true end
 local children={};for _,c in ipairs(o:GetChildren())do table.insert(children,serialize(c))end;props.Children=children;return props
end
-- Rich, real banked profile data for original collection-card source previews.
-- Preconfigured owned frames and late prerequisites are explicit fixture
-- state, not a claim the screenshot earned progression in Studio.
local function ownerState(fresh,f)
 if f and not f.CleanHud then
  local now=1798317600;local p=Profile.New(7,now);p.Generation=1;p.PlotId='Plot01'
  local function own(id)if not p.OwnedFrames[id]then p.OwnedFrames[id]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../../src/aquarium/GearCatalog').GrantFrame(p,id))end end
  local function bank(id,size,i)
   local frame=if Catalog.Species[id].Water=='Saltwater'then 'MANTA-02'else 'TORTOISE-03';own(frame);assert(Rules.ApplyOwner(p,'SelectFrame',{FrameId=frame},now+i*3))
   local trip='galleryFixture:7:2:trip:'..i;local ok,r=Rules.SecureSpecimen(p,id,size,frame,1,if i%3==0 then 'Perfect'else 'Secure',now+i*3, nil,trip);assert(ok,tostring(r));assert(Rules.Unload(p,now+i*3+1,trip));return r.SpecimenId
  end
  local first,second=nil,nil
  local ids=if f.Partial then {'PEBBLEFIN','DARTFIN','BRISTLEBACK','ANCHORJAW'}else CreatureCatalog.Order
  local amount=if f.Panel=='Animals' then 12 else #ids
  for i=1,amount do
   local id=ids[(i-1)%#ids+1];local specimen=bank(id,if i<=2 then 'Standard'elseif i%3==0 then 'Small'else 'Large',i)
   if id=='PEBBLEFIN'and not first then first=specimen elseif id=='DARTFIN'and not second then second=specimen end
  end
  assert(first and second);assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=first,TankId='TankStarterA'},now+60));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=second,TankId='TankStarterB'},now+61));assert(Rules.ApplyOwner(p,'SkipTutorial',{},now+62))
  if f.Complete then
   own('KRAKEN-04');p.Tier=4;assert(Rules.ApplyOwner(p,'SelectFrame',{FrameId='KRAKEN-04'},now+70));p.OwnedFrames['KRAKEN-04'].Modules.HullReinforcement=1;p.OwnedFrames['KRAKEN-04'].Modules.PressureSeal=1;p.OwnedFrames['KRAKEN-04'].OwnedModules.HullReinforcement=1;p.OwnedFrames['KRAKEN-04'].OwnedModules.PressureSeal=1;p.Milestones.DeepGrottoSurvey=true
   assert(Rules.CanStartMiremaw(p));local exactTrip='galleryFixture:7:2:trip:50';local ok,r=Rules.SecureSpecimen(p,'MIREMAW','Standard','KRAKEN-04',1,'Perfect',now+80,nil,exactTrip);assert(ok and r.SpeciesId=='MIREMAW');assert(Rules.Unload(p,now+85,exactTrip));assert(p.Trophies.MiremawKeeper)
  else assert(Rules.ApplyOwner(p,'SelectFrame',{FrameId='GUPPY-01'},now+70))end
  local view=Rules.View(p,now+100);view.Generation=1;view.PlotId='Plot01';return view
 end
 local p=Profile.New(7,500);p.Generation=1;p.PlotId='Plot01';assert(Rules.Milestone(p,'Boarded',true,520));assert(Rules.Milestone(p,'Moved',true,522));assert(Rules.Milestone(p,'Sonar','PEBBLEFIN',524));if f and f.CleanHud then assert(Rules.ApplyOwner(p,'SkipTutorial',{},526))end;if not fresh then p.Coins=475;local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',545);assert(ok);assert(Rules.Unload(p,546));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},547))end;local out=Rules.View(p,1000);out.Generation=1;out.PlotId='Plot01';return out
end
local function flightState(phase)
 return {OwnerUserId=7,WorldSessionId='fixtureWorld',Generation=2,VehicleId='fixtureWorld:7:2',ExpeditionId=if phase=='Flight'or phase=='Capture'then 'fixtureWorld:7:2:trip:1'else nil,Position=Vector3.new(270,-18,80),Pose=CFrame.lookAt(Vector3.new(270,-18,80),Vector3.new(271,-18,80)),DockPosition=Vector3.new(185,-10,-48),DockId='Plot01',Revision=2,Phase=phase,CrashSequence=if phase=='Crash' then 1 else 0,CrashEndsAt=if phase=='Crash' then 1002.4 else 0,LastRecovery=if phase=='Crash' then 'Crash' else nil,FrameId='GUPPY-01',RegionId='StormglassBasin',WaterType='Freshwater',DepthMeters=18,Hull=if phase=='Crash' then 0 else 92,HullMax=100,Shield=34,ShieldMax=50,CanBoard=phase=='Docked',CanDock=false,DockBusy=false,AutoStabilise=false,Ability=Config.Frames['GUPPY-01'].Ability,AbilityReady=phase=='Capture',AbilityReadyAt=990,AbilityEndsAt=0}
end
-- Migrate only the explicitly named old synthetic widget fixture packets.
-- Actual later capture/service fixtures use their own exact session and are
-- left untouched. This reconstructs only the local accepted projection
-- shape from explicit test selections, canonical geometry and current carrier.
methods.ActualApplyCapture=Controller.applyCapture
methods.CaptureRules=require('../../src/subcapture/CaptureRules')
Controller.applyCapture=function(self,doc)
 if type(doc)=='table'and doc.SessionId=='fixtureWorld:2:fixtureSub' then
  local v=self.Model.Vehicle;if v and v.ExpeditionId then
   doc=table.clone(doc);doc.SessionId=v.ExpeditionId;doc.ExpeditionId=v.ExpeditionId
   if doc.ServerTime>time then time=doc.ServerTime end
   doc.ActionScope={OwnerUserId=v.OwnerUserId,WorldSessionId=v.WorldSessionId,VehicleId=v.VehicleId,Generation=v.Generation,ExpeditionId=v.ExpeditionId,FrameId=v.FrameId}
   doc.SensorAvailable=doc.Phase=='IDLE';doc.ManualTargetVisible=type(doc.SelectedTarget)=='table';doc.PodMassKg=doc.PodMassKg or 0;doc.PodMassCapacityKg=doc.PodMassCapacityKg or 18
   if doc.Phase=='AIM' then
    local rule=methods.CaptureRules;doc.Volume=doc.Volume or rule.ToWorld(v.Pose,rule.DefaultAim(v.FrameId,doc.BossMode),rule.Device(v.FrameId,doc.BossMode));if doc.WindowActive==nil then doc.WindowActive=true;doc.CaptureDeadline=time+6;doc.WindowDuration=8 end
   end
   if type(doc.Control)=='table'and type(doc.Control.Slots)=='table'then local slots={};for _,slot in ipairs(doc.Control.Slots)do local row=table.clone(slot);row.Intent=if row.WeaponId=='ArcLance'then 'Hold'else 'Tap';row.CanUseSelected=doc.ManualTargetVisible;slots[#slots+1]=row end;doc.Control={Slots=slots}end
  end
 end
 return methods.ActualApplyCapture(self,doc)
end
local target={Id='fishA',CanCatchNow=true,SpeciesId='PEBBLEFIN',Name='Pebblefin',Rarity='Common',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1}
local specs={{Name='desktop_exploration',Size={1366,768},Mode='Keyboard',Phase='Flight'}, {Name='phone_capture',Size={844,390},Mode='Touch',Phase='Capture'}, {Name='landscape_capture',Size={720,320},Mode='Touch',Phase='Capture'}, {Name='aquarium_register',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true},{Name='phone_aquarium',Size={844,390},Mode='Touch',Phase='Docked',Plot=true},{Name='hangar_desktop',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar'},{Name='aquarium_build_phone',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='Build'},{Name='neighbor_visit',Size={1280,720},Mode='Keyboard',Phase='Docked',Visit=true,Panel='Visit'},{Name='aquarium_animals',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Animals'},{Name='fish_index',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Index'},{Name='quick_access_mobile',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='More'},{Name='daily_rewards',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='DailyRewards'},{Name='quest_log',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Quests'},{Name='garage_manta',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar',Frame='MANTA-02'}, {Name='garage_ability_tip',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar',Tooltip=true}, {Name='garage_phone',Size={844,390},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='TORTOISE-03'},{Name='garage_short_landscape',Size={720,320},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='MANTA-02'},{Name='garage_kraken_landscape',Size={844,390},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='KRAKEN-04'},{Name='garage_kraken_short',Size={720,320},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='KRAKEN-04'},{Name='garage_640_landscape',Size={640,360},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='KRAKEN-04'},{Name='garage_gup_mobile',Size={844,390},Mode='Touch',Phase='Docked',Panel='Hangar'},{Name='transient_garage_portrait',Size={390,844},Mode='Touch',Phase='Docked',Panel='Hangar',Frame='TORTOISE-03'},{Name='transient_capture_portrait',Size={390,844},Mode='Touch',Phase='Capture'}, {Name='crash_sink',Size={1366,768},Mode='Keyboard',Phase='Crash'}, {Name='crash_recovery',Size={844,390},Mode='Touch',Phase='Docked',Recovery=true}, {Name='expedition_cargo',Size={1366,768},Mode='Keyboard',Phase='Flight',Panel='Inventory',Cargo=true}, {Name='expansion_pad',Size={844,390},Mode='Touch',Phase='Docked',Panel='Expansion',Expansion='ReefWing',Plot=true}, {Name='comfort_settings',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true,Panel='Settings'},{Name='merchant_frame_engineer',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='FrameEngineer'},{Name='merchant_utility_specialist',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Utility'},{Name='merchant_gear_specialist',Size={844,390},Mode='Touch',Phase='Docked',Panel='Gear'},{Name='merchant_directory',Size={844,390},Mode='Touch',Phase='Docked',Panel='Merchants'}}
table.insert(specs,{Name='phone_exploration',Size={844,390},Mode='Touch',Phase='Flight'})
table.insert(specs,{Name='style_b_desktop_clean',Size={1366,768},Mode='Keyboard',Phase='Flight',CleanHud=true})
table.insert(specs,{Name='style_b_mobile_clean',Size={844,390},Mode='Touch',Phase='Flight',CleanHud=true})
table.insert(specs,{Name='phone_640_exploration',Size={640,360},Mode='Touch',Phase='Flight'})
table.insert(specs,{Name='phone_720_exploration',Size={720,320},Mode='Touch',Phase='Flight'})
-- Promoted collection screenshots are actual landscape phone views; the
-- portrait variants elsewhere remain transient-layout safety fixtures only.
table.insert(specs,{Name='fish_index_mobile',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='Index'})
table.insert(specs,{Name='aquarium_animals_mobile',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='Animals'})
table.insert(specs,{Name='expedition_cargo_mobile',Size={844,390},Mode='Touch',Phase='Flight',Panel='Inventory',Cargo=true})
table.insert(specs,{Name='expedition_cargo_reference_desktop',Size={1914,1004},Mode='Keyboard',Phase='Flight',Panel='Inventory',Cargo=true})
-- Verified-image holder simulation is fixture-only; original PNGs are later
-- composited in offline import-preview images, not native Roblox assets.
for _,spec in ipairs(specs)do
 if spec.Name=='fish_index' or spec.Name=='fish_index_mobile'then spec.Gallery=true;spec.Complete=true;spec.GalleryArt=true
 elseif spec.Name=='aquarium_animals' or spec.Name=='aquarium_animals_mobile'then spec.Gallery=true;spec.GalleryArt=true end
end
table.insert(specs,{Name='fish_index_partial_import_landscape',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='Index',Gallery=true,Partial=true,GalleryArt=true})
table.insert(specs,{Name='fish_index_fallback_landscape',Size={844,390},Mode='Touch',Phase='Docked',Plot=true,Panel='Index',Gallery=true,Partial=true})
-- Wave 2 actual detail panels; only fixture preconfigured profile or real
-- canonical service results feed the production controller and real buttons.
for _,f in ipairs({
 {Name='aquarium_rooms_844',Size={844,390},Panel='Build',BuildTab='Rooms'},
 {Name='aquarium_tanks_720',Size={720,320},Panel='Build',BuildTab='Tanks'},
 {Name='aquarium_decor_844',Size={844,390},Panel='Build',BuildTab='Decor',ChooseSocket=true},
 {Name='aquarium_prestige_844',Size={844,390},Panel='Build',BuildTab='Prestige'},
 {Name='aquarium_manage_640',Size={640,360},Panel='Manage',ManageTab='Overview'},
 {Name='aquarium_manage_tanks_844',Size={844,390},Panel='Manage',ManageTab='Tanks'},
 {Name='aquarium_manage_prestige_720',Size={720,320},Panel='Manage',ManageTab='Prestige'},
 {Name='aquarium_supplies_844',Size={844,390},Panel='Supplies'},
 {Name='harbor_directory_844',Size={844,390},Panel='Plots',Directory=true},
 {Name='journal_tasks_720',Size={720,320},Panel='Quests'},
 {Name='journal_survey_844',Size={844,390},Panel='Research',JournalSurvey=true,Phase='Flight'},
 {Name='journal_event_720',Size={720,320},Panel='Events',JournalEvent=true,Phase='Flight'},
})do f.Mode='Touch';f.Phase=f.Phase or 'Docked';f.Plot=f.Phase=='Docked';f.AquariumComplete=true;table.insert(specs,f)end
function methods.PeerPublic()
 local p=Profile.New(8,500);local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',520,nil,'fixtureWorld:8:3:trip:1');assert(ok);assert(Rules.Unload(p,521,'fixtureWorld:8:3:trip:1'));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},522));assert(Rules.ApplyOwner(p,'RenameAquarium',{FilteredName='Coral Garden'},523))
 local row=Rules.PublicPlotView(p,1000,1000);row.PlotId='Plot02';row.Generation=3;row.Occupied=true;return row
end
function methods.SeedJournal(ui,actor,kind)
 local p=Profile.New(7,500,{Version=1,Status='Complete'});p.Generation=1;p.PlotId='Plot01';p.Tier=3;p.ResearchStars=14;p.ActiveFrame='MANTA-02';p.OwnedFrames[p.ActiveFrame]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../../src/aquarium/GearCatalog').GrantFrame(p,p.ActiveFrame));p.Revision=10
 local a=Rules.View(p,math.floor(time));a.Generation=1;a.PlotId='Plot01';assert(ui:applyProfile(a))
 actor=table.clone(actor);actor.Revision+=1;actor.FrameId=p.ActiveFrame;actor.Position=Vector3.new(WorldConfig.SaltSurveyPoint.X-30,WorldConfig.SaltSurveyPoint.Y,WorldConfig.SaltSurveyPoint.Z);actor.Pose=CFrame.new(actor.Position);actor.Velocity=Vector3.zero;actor.RegionId='SaltglassReach';actor.WaterType='Saltwater';assert(ui:applyVehicle(actor))
 local A={};function A:GetAdmission()return {UserId=7,PlotId='Plot01',Generation=1}end
 function A:GetResearchState()local r=Rules.ResearchView(p,math.floor(time));r.Generation=1;r.PlotId='Plot01';return r end
 local vehicle={};function vehicle:GetState()return actor end;function vehicle:GetPlotGeneration()return 1 end;function vehicle:IsActive()return true end
 local Research=NativeRequire('../../src/aquarium/ResearchProgressionService');local rs=Research.new({Aquarium=A,Vehicle=vehicle,World=WorldConfig,WorldId='fixtureWorld',Now=function()return time end,Spawn=function()end})
 rs:Step({7});assert(ui:applyResearch(rs:Snapshot(7)),'actual production scoped research snapshot')
 if kind=='Events'then local Event=NativeRequire('../../src/aquarium/EnvironmentalEventService');local ev=Event.new({World=WorldConfig,WorldId='fixtureWorld',Now=function()return time end,Seed=41,GetActors=function()return {actor}end});local prior=time;time+=45;ev:Step();local raw=ev:Snapshot();assert(raw.Phase=='Warning');time=raw.StartsAt+.1;ev:Step();assert(ui:applyWorldEvent(ev:Snapshot()));return prior end
end
local function fixtureModel(name)
 local m=instance('Model');m.Name=name;local part=instance('MeshPart');part.Name='AuthoredPreviewMesh';part.Parent=m;return m
end
local out={}
local function merchantState(id,revision,expires)return {WorldSessionId='fixtureWorld',OwnerUserId=7,Generation=1,PlotId='Plot01',Revision=revision or 1,Accepted=true,ActiveMerchantId=id,NearMerchantId=id,MerchantExpiresAt=expires or time+90}end
local function talk(ui,id,revision)
 assert(ui:requestMerchant(id),'fixture actual explicit request: '..id);assert(ui.Model.Panel==nil or ui.Model.Panel=='Merchants','no direct merchant modal before ack');assert(ui:applyMerchantState(merchantState(id,revision)),'fixture server ack');assert(ui.Model.Panel==Model.MerchantPanels[id],'actual category modal');return true
end
for _,f in ipairs(specs)do
 if require('@lune/process').env.TT_STYLE_B_PREVIEW=='1' and not ({desktop_exploration=true,phone_exploration=true,style_b_desktop_clean=true,style_b_mobile_clean=true,phone_capture=true,expedition_cargo=true,expedition_cargo_mobile=true})[f.Name]then continue end
 fixtureSize=Vector2.new(f.Size[1],f.Size[2]);world.CurrentCamera.ViewportSize=fixtureSize;mode=f.Mode;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad'
 local imageReads={};local ui;ui=Controller.new({Player=player,World=world,WorldConfig=WorldConfig,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,aimDelta=function()end,owner=function()end,openMerchant=function()return true end,visit=function()return true end,guideStation=function()return true end,guideSite=function(id)return id=='SaltwaterSurvey'end,setWaypoint=function()return true end,requestPlots=function()end,getNavigationState=function()local v=ui and ui.Model.Vehicle;if not v then return nil end;local d=table.clone(v);if not(f.JournalSurvey or f.JournalEvent)then d.Position=Vector3.new(270,-18,80);d.DockPosition=Vector3.new(185,-10,-48);d.Pose=CFrame.new(d.Position)end;d.ExpeditionId=if d.Phase=='Flight' or d.Phase=='Capture' then v.ExpeditionId or 'fixture-nav' else nil;local state=Navigation.NavigationState(d,nil);if state then state.ExpeditionId=v.ExpeditionId;state.Now=time;state.OwnPlotId='Plot01';state.OwnerUserId=7 end;return state end,getFrameTemplate=function(id)if Config.Frames[id] then return fixtureModel(id)end end,getCreatureTemplate=function(id)if id=="PEBBLEFIN" then return fixtureModel(id)end end,getCreatureImage=function(id)imageReads[id]=(imageReads[id]or 0)+1;if (f.GalleryArt or f.Cargo) and Catalog.Species[id]then local mock=instance('ImageLabel');mock.Name=id;mock.Image='rbxassetid://123';mock:SetAttribute('TT_VerifiedCollectionPreview',true);return mock end end}})
 ui:start();ui:setSession('fixtureWorld');local vs=flightState(f.Phase);if f.Complete then vs.FrameId='KRAKEN-04';vs.Hull=Config.Frames[vs.FrameId].Hull;vs.HullMax=vs.Hull;vs.Shield=Config.Frames[vs.FrameId].Shield;vs.ShieldMax=vs.Shield end;if f.Recovery then vs.CrashRecoveryId='Escrow_fixture';vs.CrashRecoveryPending=true;vs.DockBusy=true;vs.CanBoard=false;vs.LastRecovery='Crash'end;assert(ui:applyVehicle(vs));local os=ownerState(f.Phase~="Docked",if f.Gallery or f.CleanHud then f else nil);if f.Cargo then local pp=Profile.New(7,500);pp.Generation=1;pp.PlotId='Plot01';assert(Rules.SecureSpecimen(pp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550,nil,vs.ExpeditionId));assert(Rules.SecureSpecimen(pp,'DARTFIN','Small','GUPPY-01',1,'Secure',551,nil,vs.ExpeditionId));assert(Rules.SecureSpecimen(pp,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',552,nil,vs.ExpeditionId));os=Rules.View(pp,1000);os.Generation=1;os.PlotId='Plot01' end;if f.Recovery then local pp=Profile.New(7,500);pp.Generation=1;pp.PlotId='Plot01';pp.Coins=153;local exp='fixtureWorld:7:2:trip:1';assert(Rules.SecureSpecimen(pp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550,nil,exp));assert(Rules.PrepareCrashCargo(pp,'Escrow_fixture',exp,551));os=Rules.View(pp,1000);os.Generation=1;os.PlotId='Plot01'end;assert(ui:applyProfile(os));if f.Phase=='Docked' then ui:setContext({NearHarbor=true,NearDock=true})end
 if f.Phase=='Flight' or f.Phase=='Capture' then assert(ui:applyCapture({SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase=if f.Phase=='Capture' then 'AIM' else 'IDLE',Target=if f.Phase=='Capture' then target else nil,SelectedTarget=target,CanEnter=true,Creatures={target},PodCount=if f.Cargo then os.PodCount else 0,PodCapacity=if f.Cargo then os.PodCapacity else 3,PodMassKg=if f.Cargo then os.PodMassKg else 0,PodMassCapacityKg=if f.Cargo then os.PodMassCapacityKg else 18,SonarReadyAt=990,CaptureEnabled=f.Phase=='Capture',WindowActive=f.Phase=='Capture',CaptureDeadline=1006,WindowDuration=8,Control={Slots={{Slot=1,ItemId=os.Gear.Loadouts['GUPPY-01'].Slot1,WeaponId='BubbleRepeater',Name='Bubble Repeater',Phase='Ready',ReadyAt=990},{Slot=2,ItemId=os.Gear.Loadouts['GUPPY-01'].Slot2,WeaponId='BubbleRepeater',Name='Bubble Repeater',Phase='Ready',ReadyAt=990}}}}))end
 if f.Plot then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true,Name='My aquarium'});ui:setContext({OwnPlot=true,NearRegister=true,NearBuild=true,NearForge=true,NearDock=true,NearTankId="TankStarterA"})end
 if f.Visit then ui:setViewedPlot(methods.PeerPublic())end
 if f.AquariumComplete and f.Phase=='Docked'then local p=Profile.New(7,500);p.Generation=1;p.PlotId='Plot01';p.Coins=2300;local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',520,nil,'fixtureWorld:7:2:trip:10');assert(ok);assert(Rules.Unload(p,521,'fixtureWorld:7:2:trip:10'));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},522));assert(Rules.ApplyOwner(p,'SkipTutorial',{},523));p.Revision=12;local v=Rules.View(p,1000);v.Generation=1;v.PlotId='Plot01';assert(ui:applyProfile(v));if f.Directory then f.OwnPublic=Rules.PublicPlotView(p,1000,1000);f.OwnPublic.PlotId='Plot01';f.OwnPublic.Generation=1;f.OwnPublic.Occupied=true end end
 if f.Directory then local list={methods.PeerPublic(),assert(f.OwnPublic)};for i=3,6 do list[#list+1]={PlotId='Plot0'..i,Generation=1,Revision=0,Occupied=false}end;assert(ui:applyPublicPlots(list))end
 local restoreTime;if f.JournalSurvey or f.JournalEvent then restoreTime=methods.SeedJournal(ui,vs,f.Panel)end
 if f.Panel=='Hangar' or f.Panel=='FrameEngineer' or f.Panel=='Utility' or f.Panel=='Gear' then local merchant=({Hangar='FrameDealer',FrameEngineer='FrameEngineer',Utility='UtilityDealer',Gear='GearDealer'})[f.Panel];ui:setContext({NearHarbor=true,NearMerchantId=merchant});talk(ui,merchant);if f.Frame then ui.Model.SelectedFrame=f.Frame;ui:refreshModal()end;if f.Tooltip then local body=ui.Wide or ui.Body;local info=body:FindFirstChild('AbilityInfo',true);assert(info,'actual tooltip affordance');info.Activated:Fire()end
 elseif f.Panel=='Build' or f.Panel=='Expansion' then ui:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'});talk(ui,'AquariumContractor');if f.Expansion then ui.ExpansionRoom=f.Expansion;ui:open('Expansion')end
 elseif f.Panel then assert(ui:open(f.Panel),'actual modal '..f.Panel)end
 if f.BuildTab or f.ManageTab then
  local id=f.BuildTab or f.ManageTab;local hit=assert(ui.Body:FindFirstChild('AquariumTab_'..id,true));assert(hit.Size.Y.Offset==44 and hit.Selectable);hit.Activated:Fire();assert((if f.BuildTab then ui.AquariumBuildTab else ui.AquariumManageTab)==id,'actual tab selection')
  if f.ChooseSocket then local hit=nil;for _,node in ipairs(ui.Body:GetDescendants())do if node.Name=='Action'and node.Selectable then local label=node:FindFirstChild('ButtonText');if label and label.Text=='CHOOSE SOCKET'then hit=node;break end end end;assert(hit,'actual decor socket action');hit.Activated:Fire();assert(ui.DecorSocket and Catalog.DecorationSockets[ui.DecorSocket],'actual socket selection')end
 end
 if f.JournalSurvey then assert(ui.Body:FindFirstChild('SaltwaterSurvey',true),'real canonical survey tile');local action=assert(ui.Body:FindFirstChild('SaltwaterSurvey',true)):FindFirstChild('SurveyAction');assert(action.Size.Y.Offset==44 and action.Selectable,'actual local Survey guide action')end
 if f.JournalEvent then assert(ui.Body:FindFirstChild('EventChart',true).Selectable,'active event opens actual chart');local clock=assert(ui.Body:FindFirstChild('LiveEventClock',true));local body=ui.Body;local before=clock.Text;time+=1.2;ui:_refreshJournalPanel();assert(ui.Body==body and clock.Text~=before,'actual live clock text changes without rebuilding body')end
 if f.Panel=='Hangar' then
  local frame=assert(ui.Wide or ui.Body);local vertical=ui.Wide~=nil;local landscape=ui.ModalLayout.CompactLandscape==true
  if f.Mode=='Touch' and f.Size[1]>f.Size[2] then assert(vertical and landscape and ui.ModalLayout.Preview and ui.ModalLayout.Detail,'actual phone landscape dealer has model/sidebar/details')end
  if f.Mode=='Touch' then assert(not frame:FindFirstChild('ZoomOut',true) and not frame:FindFirstChild('ZoomIn',true),'only mobile model zoom buttons removed')
  else assert(frame:FindFirstChild('ZoomOut',true) and frame:FindFirstChild('ZoomIn',true),'desktop zoom retained')end
  for _,d in ipairs({{'Overview','Sub'},{'Gear','Weapon1'},{'Modules','Supplies'},{'Ability','Ability'}})do
   local button=assert(frame:FindFirstChild(d[1]..'Tab',true));local icon=assert(button:FindFirstChild('Icon_'..d[2],true));local label=assert(button:FindFirstChild('ButtonText'))
   assert(icon.Size.X.Offset>= (if landscape then 26 elseif vertical then 44 else 36) and icon.Size.X.Offset==icon.Size.Y.Offset,'actual enlarged Garage '..d[1]..' icon')
   assert(icon.AnchorPoint==Vector2.new(.5,0) and icon.Position.X.Scale==.5 and icon.Position.X.Offset==0,'actual Garage icon centered')
   assert(icon.Position.Y.Offset+icon.Size.Y.Offset<=label.Position.Y.Offset and button.Size.Y.Offset>=44 and label.Font==Enum.Font.GothamBlack,'enlarged icon/label nonoverlap and bold accessible target')
   if vertical then assert(button.Position.Y.Offset+button.Size.Y.Offset<=ui.ModalLayout.Rail.H,'actual compact rail stays inside allocation')end
  end
  local stats=frame:FindFirstChild('InstrumentStats',true)
  if stats then for _,name in ipairs({'HULL','SHIELD','SPEED','DEPTH'})do
   local seal=assert(stats:FindFirstChild('StatSeal_'..name));local label=nil;for _,child in ipairs(stats:GetChildren())do if child:IsA('TextLabel') and child.Text==(if name=='HULL' then 'HEALTH' else name) then label=child;break end end
   assert(label and math.abs(seal.Position.Y.Offset+seal.Size.Y.Offset/2-label.Position.Y.Offset-label.Size.Y.Offset/2)<.001,'actual stat label aligned to icon center')
   local track=assert(stats:FindFirstChild('StatTrack_'..name));assert(track.Position.Y.Offset>=label.Position.Y.Offset+label.Size.Y.Offset,'thick stat bar below aligned label')
  end end
  local trait=frame:FindFirstChild('SignatureAbility',true)
  if trait then
   local ability=assert(trait:FindFirstChild('SignatureName'));local waters=assert(trait:FindFirstChild('WaterCertification'));local tool=Config.Frames[ui.Model.SelectedFrame].Tool
   assert(ability.Text:find(tool:gsub('(%l)(%u)','%1 %2'),1,true),'actual capture tool retained in signature, even narrow dealer')
   assert(ability.Position.Y.Offset+ability.Size.Y.Offset<=waters.Position.Y.Offset and waters.Position.Y.Offset+waters.Size.Y.Offset<trait.Size.Y.Offset,'signature ability and water certification fully allocated')
   local tip=trait:FindFirstChild('AbilityTooltip');if tip and tip.Visible then local effect=assert(tip:FindFirstChild('ActualAbilityEffect'));local timing=assert(tip:FindFirstChild('ActualAbilityTiming'));assert(effect.Position.Y.Offset+effect.Size.Y.Offset<=timing.Position.Y.Offset and timing.Position.Y.Offset+timing.Size.Y.Offset<tip.Size.Y.Offset,'actual effect and cooldown have separate full label heights')end
  end
  if landscape then
   local core=assert(frame:FindFirstChild('MobileCoreStats',true));assert(core:IsA('Frame') and not core:IsA('ScrollingFrame') and not frame:FindFirstChild('FrameDetails',true),'main phone dealer right fixed, never scrolls')
   local role=assert(core:FindFirstChild('FrameRole'));local state=assert(core:FindFirstChild('FrameOwnership'));assert(role.Text==Catalog.Frames[ui.Model.SelectedFrame].Role and role.TextSize>=13 and role.Position.Y.Offset+role.Size.Y.Offset<=state.Position.Y.Offset,'actual role and ownership visible')
   local spec=Config.Frames[ui.Model.SelectedFrame];local vp=assert(frame:FindFirstChild('FramePreview_'..ui.Model.SelectedFrame,true));assert(vp:GetAttribute('MobileFraming') and vp:FindFirstChildOfClass('Camera').FieldOfView==35,'actual mobile hero camera closer; desktop unchanged');local req=ui.Model.Private.FrameRequirements[ui.Model.SelectedFrame];local tune=req.Tuning or {};local values={HEALTH=spec.Hull+(tune.HullBonus or 0),SHIELD=spec.Shield+(tune.ShieldBonus or 0),SPEED=spec.ForwardSpeed,DEPTH=spec.Depth}
   for _,name in ipairs({'HEALTH','SHIELD','SPEED','DEPTH'})do local row=assert(core:FindFirstChild('MobileStat_'..name));local label=assert(row:FindFirstChild('StatLabel'));local val=assert(row:FindFirstChild('StatValue'));local bar=assert(row:FindFirstChild('StatTrack_'..name));assert(label.Text==name and val.Text==string.format('%g%s',values[name],if name=='DEPTH' then 'm' else '') and row.Position.Y.Offset+row.Size.Y.Offset<=core.Size.Y.Offset and label.TextSize>=10 and val.TextSize>=13 and bar.Size.Y.Offset>=7,'all actual mobile core stat labels, values and gauges visible')end
   local cargo=assert(core:FindFirstChild('MobileCapacity'));local ability=assert(core:FindFirstChild('MobileAbility'));local energy=assert(frame:FindFirstChild('MobileEnergyWater',true));assert(cargo.Text:find('pods',1,true) and cargo.Text:find('kg',1,true) and ability.Text:find(spec.Ability:gsub('(%l)(%u)','%1 %2'),1,true) and ability.Text:find(spec.Tool:gsub('(%l)(%u)','%1 %2'),1,true) and ability.Position.Y.Offset+ability.Size.Y.Offset<=core.Size.Y.Offset and energy.Text:find('Energy',1,true),'actual cargo, water, energy, ability and tool visible on main mobile')
   for water in pairs(Catalog.Frames[ui.Model.SelectedFrame].Waters)do assert(energy.Text:find(water,1,true),'actual water certification')end;assert(energy.Parent==frame and energy.Position.Y.Offset+energy.Size.Y.Offset<=ui.ModalLayout.Body.Y,'unobstructed actual mobile facts in header, not over model')
   local primary=assert(frame:FindFirstChild('MobileShowroomAction'));assert(primary.Size.Y.Offset==44 and primary.Position.Y.Offset+44<=ui.ModalLayout.Panel.H,'fixed 44px mobile action')
   if not ui.Model.Private.OwnedFrames[ui.Model.SelectedFrame] then
    local txt=assert(primary:FindFirstChild('ButtonText'));assert(txt.Text:find(Model.exactCoins(req.Price)..' Coins',1,true) and primary.Selectable,'price visible before explicit details');local coin=assert(primary:FindFirstChild('Icon_Coin'));assert(txt.Position.X.Offset-(coin.Position.X.Offset+coin.Size.X.Offset)==6 and math.abs(txt.Position.Y.Offset+txt.Size.Y.Offset/2-coin.Position.Y.Offset-coin.Size.Y.Offset/2)<=1 and math.abs((coin.Position.X.Offset+txt.Position.X.Offset+txt.Size.X.Offset)/2-primary.Size.X.Offset/2)<=2,'actual mobile price coin/text centered group')
    primary.Activated:Fire();assert(ui.ShowroomTab=='Requirements' and ui.Model.Panel=='Hangar','actual locked price opens only details, no purchase request');frame=assert(ui.Wide);assert(frame:FindFirstChild('FrameDetails') and not frame:FindFirstChild('MobileCoreStats'),'long prerequisite scroll isolated from main overview')
    if f.Frame=='TORTOISE-03' or f.Frame=='KRAKEN-04' then out[f.Name..'_requirements']={Size=f.Size,Tree=serialize(ui.Screen),Title='Actual unlock requirements'}end
   else
    local abilityTab=assert(frame:FindFirstChild('AbilityTab',true));abilityTab.Activated:Fire();local info=assert(ui.Wide:FindFirstChild('AbilityInfo',true));assert(info.Size.Y.Offset>=44,'mobile ability info actual touch target');info.Activated:Fire();local tip=assert(ui.Wide:FindFirstChild('AbilityTooltip',true));assert(tip.Visible and tip:FindFirstChild('ActualAbilityEffect') and tip:FindFirstChild('ActualAbilityTiming'),'actual mobile accessible effect and cooldown');ui.Wide:FindFirstChild('OverviewTab',true).Activated:Fire();frame=assert(ui.Wide)
   end
  end
  local price=frame:FindFirstChild('UnlockFrame',true)
  if price then local coin=assert(price:FindFirstChild('Icon_Coin',true));local cost=nil;for _,child in ipairs(price:GetChildren())do if child:IsA('TextLabel') and child.Text:find(' Coins',1,true)then cost=child;break end end
   assert(cost and math.abs(coin.Position.Y.Offset+coin.Size.Y.Offset/2-cost.Position.Y.Offset-cost.Size.Y.Offset/2)<=2 and cost.Position.X.Offset-(coin.Position.X.Offset+coin.Size.X.Offset)<=3,'actual price coin and bold value tightly aligned')
   local need=assert(price:FindFirstChild('UnlockRequirements'));local action=assert(price:FindFirstChild('Action'));local detail=price.Parent
   assert(need.TextWrapped and need.Position.Y.Offset+need.Size.Y.Offset<action.Position.Y.Offset and action.Size.Y.Offset>=44 and action.Position.Y.Offset+action.Size.Y.Offset<price.Size.Y.Offset,'all prerequisite text has its own room before the full touch CTA')
   if landscape and (f.Frame=='TORTOISE-03' or f.Frame=='KRAKEN-04') then
    assert(need.Text:find('Reef Wing',1,true) and need.Text:find('Event Required',1,true),'actual Tortoise late prerequisites preserved')
    if f.Frame=='KRAKEN-04' then
     assert(need.Text:find('Deep Grotto Survey',1,true) and need.Text:find('Rank II + Shield Capacitor',1,true) and need.Size.Y.Offset>=75,'actual Kraken all long requirements and extra lines')
     local mission=nil;for _,node in ipairs(frame:GetDescendants())do if node.Name=='NoteDetail' and node.Text:find('Deep Grotto Survey',1,true)then mission=node;break end end
     assert(mission and mission.Size.Y.Offset>=75 and mission.Position.Y.Offset+mission.Size.Y.Offset<mission.Parent.Size.Y.Offset,'full real Miremaw expedition prerequisites visible when scrolled')
    else assert(need.Size.Y.Offset>=60,'actual Tortoise third line not clipped')end
    assert(detail:IsA('ScrollingFrame') and detail.AutomaticCanvasSize==Enum.AutomaticSize.Y,'long detail can scroll to action without hiding lines')
   end
  end
  if landscape and ui.ShowroomTab=='Requirements' then ui.Wide:FindFirstChild('MobileShowroomAction').Activated:Fire();assert(ui.ShowroomTab=='Overview' and ui.Wide:FindFirstChild('MobileCoreStats'),'main overview restored explicitly')end
 elseif f.Panel=='Inventory' and f.Mode=='Keyboard' then
  local m=ui.ModalLayout;assert(m.Panel.W/m.Safe.W>=.30 and m.Panel.W/m.Safe.W<=.45 and m.Panel.H/m.Safe.H>=.30 and m.Panel.H/m.Safe.H<=.55,'actual compact centered desktop cargo')
  assert(ui.Body:IsA('ScrollingFrame')and ui.Body.AutomaticCanvasSize==Enum.AutomaticSize.Y and ui.Close.Object.Size.Y.Offset>=44 and ui.Body:FindFirstChild('CargoCounters',true),'real accessible scrolling cargo and counts');local cards=0;for _,node in ipairs(ui.Body:GetDescendants())do if node.Name=='CargoName'then cards+=1;assert(not node.Parent.Active and not node.Parent.Interactable,'cargo tile read-only native ancestor')elseif node:IsA('GuiButton')then error('cargo must not offer any mutation')end end;assert(cards==3,'three actual sealed specimen picture cards')
 elseif f.Panel=='Gear' then
  local frame=assert(ui.Wide or ui.Body);local budget=assert(frame:FindFirstChild('LoadoutEnergy',true));local slot1=assert(budget:FindFirstChild('EquippedSlot_1'));local slot2=assert(budget:FindFirstChild('EquippedSlot_2'));local label=assert(slot1:FindFirstChild('SlotDetails'))
  assert(label.Text:find('Bubble Repeater',1,true) and label.Text:find('2E',1,true) and slot1.Size.Y.Offset>=44 and slot1.Position.Y.Offset+slot1.Size.Y.Offset<slot2.Position.Y.Offset and slot1.Interactable==false and slot2.Interactable==false,'actual compact fixed gear name and energy in passive full-width rows')
  for _,o in ipairs(frame:GetDescendants())do if o:IsA('GuiButton')and type(o.Text)=='string'then assert(not o.Text:find('REPLACE SLOT',1,true)and not o.Text:find('REMOVE FROM SLOT',1,true)and not o.Text:find('EQUIP SLOT',1,true),'no swap/purchase gear affordance')end end
  assert(not frame:FindFirstChild('EnergyBudget',true)and not frame:FindFirstChild('Section_Research catalog',true),'no gear purchases or selectable slots')
 elseif f.Phase=='Capture' and not f.Panel then
  assert(not ui.Widgets.Objective.Visible and not ui.Widgets.Target.Visible and not ui.CaptureCountdown.Visible and not ui.CaptureTime.Object.Visible,'ordinary target identity and timer absent')
  assert(ui.Widgets.Primary.Visible and ui.Buttons.Primary.Object.Size.X.Offset>=44 and (not ui.Layout.VoyageHud or ui.Buttons.Primary.Text.Text=='GRAB'),'valid contextual capture action only')
  if f.Mode=='Touch' and ui.Layout.Pods.W<180 then
   assert(ui.PodText.Text=='0/3 · 0.0/18kg','compact cargo retains actual count and kg without clipping PODS word')
   local big=table.clone(ui.Model.Capture);big.ServerTime+=.01;big.PodCount=10;big.PodCapacity=10;big.PodMassKg=52.5;big.PodMassCapacityKg=52.5;ui.Settings.HudScale=1.15;assert(ui:applyCapture(big),'authoritative maximum compact cargo')
   assert(ui.PodText.Text=='10/10 · 52.5/52.5kg' and ui.PodText.TextSize>=9 and ui.PodText.TextSize<=18,'worst-case actual mass label fit with accessibility scale')
   local restored=table.clone(big);restored.ServerTime+=.01;restored.PodCount=0;restored.PodCapacity=3;restored.PodMassKg=0;restored.PodMassCapacityKg=18;ui.Settings.HudScale=1;assert(ui:applyCapture(restored),'restore ordinary source preview')
  end
 end
 if f.Name=='desktop_exploration' then
  local size=ui.Buttons.Weapon1.Object.Size;for _,id in ipairs({'Weapon1','Weapon2','Sonar','Secondary','Primary'})do local b=ui.Buttons[id];assert(b.Object.Visible and b.Object.Size==size and size.X.Offset==size.Y.Offset,'actual desktop equal square '..id)end
  assert(ui.Buttons.Weapon1.Object.Position.X.Offset+size.X.Offset+ui.Layout.DesktopGearRow.Gap==ui.Buttons.Weapon2.Object.Position.X.Offset,'two actual direct slot buttons adjacent')
  assert(ui.Buttons.Weapon1.Enabled and ui.Buttons.Weapon1.Text.Text=='BUBBLE' and ui.Buttons.Weapon2.Enabled and ui.Buttons.Weapon2.Text.Text=='BUBBLE' and ui.Widgets.Weapon2:GetAttribute('TT_SlotStatus')=='Ready' and not ui.Widgets.Attack.Visible,'both starter fixed slots, actual item labels, no duplicate generic attack')
  local defaults=Catalog.BindingDefaults;assert(ui.HudKeys.Weapon1.Visible and ui.HudKeys.Weapon1.Text==defaults.GadgetLeft and ui.HudKeys.Weapon2.Visible and ui.HudKeys.Weapon2.Text==defaults.GadgetRight and ui.HudKeys.Sonar.Text==defaults.Sonar and ui.HudKeys.Primary.Text==defaults.CaptureToggle,'actual bound J/K/R/Q labels')
  assert(ui.MapMiniView and ui.MapMiniView.Visible and ui.MiniKey.Visible and ui.MiniKey.Text==defaults.Map and not ui.Widgets.Map.Visible and not ui.Widgets.More.Visible and not ui.Widgets.Wallet.Visible,'automatic actual desktop mini, no map duplicate/menu dots/coins')
 elseif f.Name=='phone_exploration' or f.Name=='phone_640_exploration' or f.Name=='phone_720_exploration' then
  for _,id in ipairs({'Map','Journal','Index','Cargo','More','Wallet','FlightMenu','Attack'})do assert(not ui.Widgets[id].Visible,'mobile cleared clutter '..id)end
  assert(ui.Widgets.LeftStick.Visible and ui.Widgets.RightStick.Visible and ui.Widgets.Status.Position.X.Offset==ui.Layout.Safe.X+3 and ui.Widgets.Status.Position.Y.Offset==ui.Layout.Safe.Y+3 and ui.Layout.Pods.Y+ui.Layout.Pods.H<=ui.Layout.RollLeft.Y and ui.Layout.RollLeft.Y+ui.Layout.RollLeft.H<=ui.Layout.LeftStick.Y,'actual mobile survival safe-corner and spaced left movement/roll' )
  assert(ui.Buttons.Weapon1.Object.Size.X.Offset>=72 and ui.Buttons.Weapon2.Object.Size.X.Offset>=72 and ui.Widgets.Weapon1.Visible and ui.Widgets.Weapon2.Visible and ui.Buttons.Weapon2.Enabled and ui.Buttons.Primary.Object.Size.X.Offset>=56,'two actual fixed mobile slot hit targets and capture')
  assert(ui.MapMiniView.Object.Position.X.Offset+ui.MapMiniView.Object.Size.X.Offset==ui.Layout.Safe.X+ui.Layout.Safe.W-3 and ui.MapMiniView.Object.Position.Y.Offset==ui.Layout.Safe.Y+3 and ui.MapMiniView.Object.Interactable==true and ui.MapMiniView.Hit.Interactable==true,'actual circular map safe-corner and effective native ancestors')
  assert(ui.Widgets.RollLeft.Position.X.Offset==ui.Widgets.LeftStick.Position.X.Offset and ui.Widgets.RollRight.Position.X.Offset+ui.Widgets.RollRight.Size.X.Offset<ui.Widgets.Primary.Position.X.Offset and ui.Widgets.Rise.Position.Y.Offset+ui.Widgets.Rise.Size.Y.Offset<=ui.Widgets.RightStick.Position.Y.Offset,'actual movement/roll left and depth/look right; no rail')
  if ui.Layout.StyleB then assert(ui.Widgets.Weapon1.Position.Y.Offset+ui.Widgets.Weapon1.Size.Y.Offset+10<=ui.Widgets.Primary.Position.Y.Offset and ui.Widgets.Weapon2.Position.X.Offset-ui.Widgets.Weapon1.Position.X.Offset-ui.Widgets.Weapon1.Size.X.Offset>=10,'actual Style B separate thumb action rows')else assert(ui.Widgets.Weapon1.Position.X.Offset-ui.Widgets.Primary.Position.X.Offset-ui.Widgets.Primary.Size.X.Offset>=10 and ui.Widgets.Weapon2.Position.X.Offset-ui.Widgets.Weapon1.Position.X.Offset-ui.Widgets.Weapon1.Size.X.Offset>=10,'actual core actions visibly spaced and full targets')end
 end
 out[f.Name]={Size=f.Size,Tree=serialize(ui.Screen),GalleryImportPreview=f.GalleryArt==true or f.Cargo==true}
 if f.JournalSurvey then ui.Body:FindFirstChild('SaltwaterSurvey',true):FindFirstChild('SurveyAction').Activated:Fire();assert(ui.Model.Panel==nil,'actual survey route closes only on guide success')elseif f.JournalEvent then ui.Body:FindFirstChild('EventChart',true).Activated:Fire();assert(ui.Model.Panel=='Map','actual event chart route')end
 if f.Gallery then
  local activePictures,inspectCount,unknown,viewports=0,0,0,0
  for _,node in ipairs(ui.Body:GetDescendants())do
   if node.Name:match('^CollectionImage_')then activePictures+=1 elseif node.Name==(if f.Panel=='Index'then 'InspectDiscovery'else 'Details')then inspectCount+=1 elseif node.Name=='UnknownArtwork'then unknown+=1 end
   if node:IsA('ViewportFrame')then viewports+=1 end
  end
  local expected=if f.Panel=='Animals'then 12 elseif f.Complete then 7 else 4
  assert(inspectCount==expected and viewports==0,'real complete picture grid activation count; zero per-tile viewports')
  assert(activePictures==(if f.GalleryArt then expected else 0),'honest verified picture or native art-pending fallback')
  if f.Partial then assert(unknown==3 and not imageReads.MIREMAW and not imageReads.NEEDLEFIN and not imageReads.GLOWGILL,'unknown gallery slots never request species art')end
  if f.Complete then assert(unknown==0 and ui.Body:FindFirstChild('CollectionImage_MIREMAW',true),'actual banked Apex seventh picture')end
  if f.Mode=='Touch' and f.GalleryArt and not f.Partial then
   -- The actual scroller has a bounded layout-sized end offset. Serialize
   -- a second real source tree after scrolling, to show the lower cards.
   local n,content=0,12;for _,child in ipairs(ui.Body:GetChildren())do if child:IsA('GuiObject')then n+=1;content+=child.Size.Y.Offset end end
   ui.Body.CanvasPosition=Vector2.new(0,math.max(0,content+math.max(0,n-1)*8-ui.Body.Size.Y.Offset))
   out[f.Name..'_scrolled']={Size=f.Size,Tree=serialize(ui.Screen),GalleryImportPreview=true}
   ui.Body.CanvasPosition=Vector2.zero
  end
  if f.GalleryArt and not f.Partial then
   local tile=if f.Panel=='Index'then ui.Body:FindFirstChild('Discovery_PEBBLEFIN',true)else nil
   if not tile then local found=ui.Body:FindFirstChild('Details',true);tile=found and found.Parent end
   local hit=assert(tile and tile:FindFirstChild(if f.Panel=='Index'then 'InspectDiscovery'else 'Details'));hit.Activated:Fire()
   assert((if f.Panel=='Index'then ui.IndexSelectedSpecies=='PEBBLEFIN'else ui.Model.SelectedSpecimen~=nil),'actual whole-card tap advances exact detail')
   if f.Mode=='Touch'then out[f.Name..'_detail']={Size=f.Size,Tree=serialize(ui.Screen),GalleryImportPreview=true}end
   local back=assert(ui.Body:FindFirstChild(if f.Panel=='Index'then 'CloseDiscovery'else 'CloseSpecimen',true));back.Activated:Fire();assert((if f.Panel=='Index'then ui.IndexSelectedSpecies==nil else ui.Model.SelectedSpecimen==nil),'actual Back restores collection gallery')
  end
 end
 ui:destroy();if restoreTime then time=restoreTime end
end
if require('@lune/process').env.TT_STYLE_B_PREVIEW=='1' then
 local outdir=require('@lune/process').env.TT_UI_FIXTURE_DIR or '_tmp_ui_preview'
 if not fs.isDir(outdir)then fs.writeDir(outdir)end
 fs.writeFile(outdir..'/widget_fixture.json',serde.encode('json',out))
 print('Style B genuine selected Controller source views exported')
 return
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
local walkthrough={{'tutorial_01_board',1,'Keyboard','Docked',1366,768},{'tutorial_02_move',2,'Touch','Flight',844,390},{'tutorial_03_sonar',3,'Touch','Flight',844,390},{'tutorial_04_capture',4,'Gamepad','Flight',1280,720},{'tutorial_04_aim_touch',4,'Touch','Capture',844,390},{'tutorial_04_aim_keyboard',4,'Keyboard','Capture',1280,720},{'tutorial_04_aim_gamepad',4,'Gamepad','Capture',1280,720},{'tutorial_05_return',5,'Keyboard','Flight',1280,720},{'tutorial_06_exhibit',6,'Touch','Docked',844,390},{'tutorial_07_collect',7,'Gamepad','Docked',1280,720},{'tutorial_08_upgrade',8,'Keyboard','Docked',1366,768},{'tutorial_09_complete',9,'Keyboard','Docked',1280,720}}
for _,f in ipairs(walkthrough)do
 local name,stage,device,phase,w,h=table.unpack(f);fixtureSize=Vector2.new(w,h);world.CurrentCamera.ViewportSize=fixtureSize;mode=device;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad';local route=nil
 local ui=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,aimDelta=function()end,owner=function()end,openMerchant=function()return true end,visit=function()return true end,guideStation=function()return true end,guideTutorial=function(kind,id,position,label)route={Kind=kind,Id=id,Text=label};return true end,clearTutorialGuide=function()route=nil end,getCreatureTemplate=function(id)if id=='PEBBLEFIN' then return fixtureModel(id)end end,getFrameTemplate=function(id)if id=='GUPPY-01' then return fixtureModel(id)end end}})
 ui:setSession('fixtureWorld');ui:start();local state=flightState(phase);state.CanBoard=stage==1;ui:applyVehicle(state);local profile=tutorialProfile(stage);ui:applyProfile(profile)
 if phase=='Flight' then local chosen=stage==4;ui:applyCapture({SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase='IDLE',SelectedTarget=chosen and target or nil,CanEnter=chosen,Creatures={target},PodCount=stage==5 and 1 or 0,PodCapacity=3,SonarReadyAt=990})end
 if phase=='Capture' then
  local actualTarget=table.clone(target);actualTarget.Position=Vector3.new(0,-18,-24)
  local aim={SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase='AIM',SelectedTarget=actualTarget,Target=actualTarget,Creatures={actualTarget},CaptureEnabled=false,WindowActive=true,CaptureDeadline=time+5,PodCount=0,PodCapacity=3}
  assert(ui:applyCapture(aim),'actual first aim snapshot');assert(not ui.Widgets.Primary.Visible and not ui.Widgets.Target.Visible and not ui.CaptureCountdown.Visible and not ui.Widgets.Objective.Visible,'no ordinary prompt, target identity or deadline')
  if device=='Touch' then
   assert(ui.TutorialPointer.Visible and ui.TutorialOutlined==ui.Widgets.RightStick and ui.TutorialArrowText.Text=='LINE UP NET','one actual aim-stick guide')
   ui.Buttons.AimToggle.Object.Activated:Fire();assert(ui.TouchSteer and ui.TutorialOutlined==ui.Widgets.AimToggle,'guide switches from steer to aim toggle');ui.Buttons.AimToggle.Object.Activated:Fire();assert(not ui.TouchSteer and ui.TutorialOutlined==ui.Widgets.RightStick,'returns to actual aim stick')
  else assert(route and route.Kind=='Creature' and route.Id==actualTarget.Id and route.Text=='LINE UP NET' and not ui.TutorialPointer.Visible,'one actual current-target world cue')end
 end
 if stage==6 or stage==7 then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});ui:setContext({OwnPlot=true,NearTankId='TankStarterA',NearRegister=stage==7});if stage==6 then ui:open('Animals')end end
 if stage==8 then local dealer=if profile.Tutorial.Target=='OwnAquariumContractor' or profile.Tutorial.Target=='OwnBuildTerminal' then 'AquariumContractor' elseif profile.Tutorial.Target=='FrameEngineer' then 'FrameEngineer' else 'UtilityDealer';if dealer=='AquariumContractor' then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});ui:setContext({OwnPlot=true})end;ui:_render();out.tutorial_08_merchant_approach={Size={w,h},Tree=serialize(ui.Screen),WorldGuide=route,Stage=profile.Tutorial.Id,Title='Find your upgrade specialist'};ui:setContext({OwnPlot=dealer=='AquariumContractor',NearMerchantId=dealer});talk(ui,dealer)end
 out[name]={Size={w,h},Tree=serialize(ui.Screen),WorldGuide=route,Stage=profile.Tutorial.Id,Title=profile.Tutorial.Title};ui:destroy()
end
-- Behavior tests invoke the actual constructed production GUI callbacks and
-- injected protocol adapter (not a screenshot-only mock).
local routed={};local function log(kind,a,b)table.insert(routed,{Kind=kind,Action=a,Payload=b});return true end
local function last(kind,action)local a=routed[#routed];assert(a and a.Kind==kind and a.Action==action,'Unexpected routed action '..tostring(a and a.Action));return a.Payload end
local count=0;local function check(x,msg)count+=1;assert(x,msg)end
do
 local requests={};local function record(kind,id)table.insert(requests,{Kind=kind,Id=id});return true end
 local ui=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={
  invoke=function(a)return record('Vehicle',a)end,openMerchant=function(id)return record('Merchant',id)end,guideStation=function(kind,id)return record(kind,id)end,visit=function(id)return record('Visit',id)end,
  setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end}})
 ui:start();ui:setSession('fixtureWorld');assert(ui:applyProfile(tutorialProfile(1)))
 local v=flightState('Docked');v.CanBoard=false;v.BoardReason='NotAtBoardingPoint';assert(ui:applyVehicle(v))
 ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});ui:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'})
 check(ui.Model:tutorial().Id=='Board'and ui.Model:primary(time).MerchantId=='AquariumContractor','native reproduced BOARD objective with unrelated nearby contractor')
 ui.Buttons.Objective.Object.Activated:Fire();check(#requests==1 and requests[1].Kind=='Board'and ui.Model.Panel==nil,'BOARD objective routes actual board marker, never Build')
 ui.Buttons.Primary.Object.Activated:Fire();check(requests[#requests].Kind=='Merchant'and requests[#requests].Id=='AquariumContractor','separate actual Talk still opens exact contractor')
 ui.PendingMerchant=nil;ui.MerchantRequestedAt=nil
 v=table.clone(v);v.Revision+=1;v.BoardReason='EquippedVisualUnavailable';assert(ui:applyVehicle(v));local before=#requests;ui.Buttons.Objective.Object.Activated:Fire();check(#requests==before and ui.Model.Vehicle.BoardReason=='EquippedVisualUnavailable','fixed missing equipment remains loading, no impossible swap route; unrelated contractor remains usable')
 ui:setContext({NearHarbor=true,NearMerchantId='GearDealer'});ui.Buttons.Objective.Object.Activated:Fire();check(#requests==before and ui.PendingMerchant==nil,'no dead-end merchant guidance from unavailable board')
 ui.PendingMerchant=nil;ui.MerchantRequestedAt=nil;ui:setViewedPlot(nil);ui:setContext({NearHarbor=true,NearMerchantId='FrameDealer'})
 v=table.clone(v);v.Revision+=1;v.CanBoard=true;v.BoardReason=nil;assert(ui:applyVehicle(v));ui.Buttons.Objective.Object.Activated:Fire();check(requests[#requests].Kind=='Vehicle'and requests[#requests].Id=='Board','actual admitted board wins over unrelated merchant')
 ui:destroy()
end
local tested=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={invoke=function(a,b)return log('vehicle',a,b)end,setInputEnabled=function(value)log('input','Enabled',value)end,setHeldAxis=function(a,b)return log('axis',a,b)end,setContext=function(a)return log('context',a)end,capture=function(a,b)return log('capture',a,b)end,aimDelta=function()end,owner=function(cmd)return log('owner',cmd.Action,cmd)end,openMerchant=function(id)return log('merchant',id,{})end,visit=function(id)return log('route','Visit',id)end,guideStation=function(k,id)return log('route',k,id)end,requestPlots=function()end}})
tested:setSession('fixtureWorld');tested:start();local v=flightState('Docked');check(tested:applyVehicle(v),'vehicle admitted')
local initial=Profile.New(7,500);initial.Generation=1;initial.PlotId='Plot01';local a=Rules.View(initial,1000);a.Generation=1;a.PlotId='Plot01';check(tested:applyProfile(a),'initial owner')
tested.Buttons.Primary.Object.Activated:Fire();last('vehicle','Board');check(true,'actual Board button')
v=flightState('Flight');v.Revision=3;check(tested:applyVehicle(v),'flight state')
local snap={SessionId='fixtureWorld:2:fixtureSub',ServerTime=1001,Phase='IDLE',Creatures={target},SelectedTarget=target,CanEnter=true,PodCount=0,PodCapacity=3,SonarReadyAt=990}
check(tested:applyCapture(snap),'idle state');tested.Buttons.Primary.Object.Activated:Fire();check(last('capture','Enter').TargetId==target.Id,'selected target Enter exact')
do local both=table.clone(snap);both.Control={Slots={{Slot=1,ItemId='Gear_7_2',WeaponId='ArcLance',Phase='Ready',ReadyAt=990}}};check(tested:applyCapture(both) and tested.Widgets.Weapon1.Visible and tested.Buttons.Weapon1.Enabled and tested.Widgets.Weapon2.Visible and not tested.Buttons.Weapon2.Enabled and not tested.Widgets.Attack.Visible and tested.Widgets.Primary.Visible,'independent actual Attack+Capture eligible controls');local before=#routed;local finger={UserInputType=Enum.UserInputType.Touch};tested.Buttons.Primary.Object.InputBegan:Fire(finger);check(#routed==before,'Capture pointer cannot start Arc hold');supportInput.InputEnded:Fire(finger);tested.Buttons.Primary.Object.Activated:Fire();check(last('capture','Enter').TargetId==target.Id,'Capture pointer still exact Enter')end
v=flightState('Capture');v.Revision=4;tested:applyVehicle(v);local cap=table.clone(snap);cap.ServerTime=1002;cap.Phase='AIM';cap.Target=target;cap.CaptureEnabled=true;tested:applyCapture(cap);tested.Buttons.Primary.Object.Activated:Fire();check(next(last('capture','Grab'))==nil,'Grab has no forbidden TargetId')
check(tested.Widgets.Primary.Visible and (not tested.Layout.VoyageHud or tested.Buttons.Primary.Text.Text=='GRAB') and not tested.Widgets.Target.Visible and not tested.CaptureCountdown.Visible and not tested.Widgets.Objective.Visible,'accepted grab uses valid icon, no fish identity or visible countdown')
local expiredCap=table.clone(cap);expiredCap.ServerTime=1002.1;expiredCap.WindowActive=true;expiredCap.WindowDuration=6;expiredCap.CaptureDeadline=time-.01
tested:applyCapture(expiredCap);check(not tested.Widgets.Primary.Visible and not tested.CaptureCountdown.Visible,'actual timed window expiry hides touch affordance without visible timer')
local invalidCap=table.clone(cap);invalidCap.ServerTime=1002.2;invalidCap.CaptureEnabled=false;tested:applyCapture(invalidCap);check(not tested.Widgets.Primary.Visible,'invalid aim hides capture icon')
local missedCap=table.clone(cap);missedCap.ServerTime=1002.3;missedCap.Phase='MISSED';missedCap.Reason='MissedVolume';tested:applyCapture(missedCap);check(tested.Notice and tested.Notice.Title=='Try again','ordinary miss feedback')
local fledCap=table.clone(missedCap);fledCap.ServerTime=1002.4;fledCap.Reason='CaptureWindowExpired';time+=.2;tested:applyCapture(fledCap);check(tested.Notice.Title=='GOT AWAY' and not tested.Widgets.Primary.Visible,'actual same-phase expired deadline gives got-away once without timer')
local noticeAt=tested.Notice.At;time+=.1;tested:applyCapture(fledCap);check(tested.Notice.At==noticeAt,'duplicate expiry notice does not replay')
local hostile={Id='fishB',SpeciesId='BRISTLEBACK',CanCatchNow=false,Name='Bristleback',State='CRUISE',Guard=92,GuardMax=92,Stagger=0,StaggerThreshold=65,Rarity='Rare'}
v=flightState('Flight');v.Revision=5;tested:applyVehicle(v);snap=table.clone(snap);snap.ServerTime=1003;snap.SelectedTarget=hostile;snap.Creatures={hostile};snap.Control={Slots={{Slot=1,ItemId='Gear_7_1',WeaponId='BubbleRepeater',Phase='Ready',ReadyAt=990}}};tested:applyCapture(snap);tested.Buttons.Weapon1.Object.Activated:Fire();local sent=last('capture','Control');check(sent.TargetId==hostile.Id and sent.Intent=='Tap' and sent.Slot==1,'control Tap exact');do local base=#routed;check(not tested:gadgetIntent(2,true,'Key_K') and #routed==base,'empty explicit K cannot fall back to J');check(tested:gadgetIntent(1,true,'Key_J') and last('capture','Control').Slot==1 and last('capture','Control').Intent=='Tap','explicit J exact equipped Tap');base=#routed;check(not tested:gadgetIntent(1,false,'Key_J') and #routed==base,'Tap release is not a new attack')end
snap=table.clone(snap);snap.ServerTime=1004;snap.Control={Slots={{Slot=2,ItemId='Gear_7_2',WeaponId='ArcLance',Phase='Ready',ReadyAt=990}}};tested:applyCapture(snap);do local base2=#routed;check(not tested:gadgetIntent(1,true,'Key_J') and #routed==base2,'empty explicit J cannot fall back to K');check(tested:gadgetIntent(2,true,'Key_K') and last('capture','Control').Slot==2 and last('capture','Control').Intent=='Hold','explicit K pins exact Arc Hold');local heldN=#routed;check(tested:gadgetIntent(2,true,'Key_K') and #routed==heldN,'same direct key does not duplicate Arc');tested.Model.SelectedWeaponSlot=1;time+=.13;tested:_stepControl();check(last('capture','Control').Slot==2 and last('capture','Control').Intent=='Hold','Arc heartbeat stays pinned to explicit K, not selection');check(tested:gadgetIntent(2,false,'Key_K') and last('capture','Control').Slot==2 and last('capture','Control').Intent=='Release','exact K release remains pinned')end;check(tested:selectControlSlot(2),'real slot2');local pointer={UserInputType=Enum.UserInputType.Touch};tested.Buttons.Weapon2.Object.InputBegan:Fire(pointer);check(last('capture','Control').Intent=='Hold','Arc contact begins');time+=.2;tested:_stepControl();check(last('capture','Control').Intent=='Hold','held Arc refresh');supportInput.InputEnded:Fire(pointer);check(last('capture','Control').Intent=='Release','Arc release');local n=#routed;tested.Buttons.Weapon2.Object.Activated:Fire();check(#routed==n,'direct slot release not accidental second action');time+=.4
v=flightState('Capture');v.Revision=6;tested:applyVehicle(v);local boss={Id='boss',SpeciesId='MIREMAW',Name='Miremaw',Rarity='Apex',Guard=600,GuardMax=600,Stagger=0,StaggerThreshold=150}
local tether={SessionId='fixtureWorld:2:fixtureSub',ServerTime=1005,Phase='TETHER',Target=boss,Creatures={boss},Tether={Stage=1,Tension=.45,Progress=.34,State='SAFE'},PodCount=0,PodCapacity=3};tested:applyCapture(tether);tested.Buttons.Primary.Object.InputBegan:Fire(pointer);check(last('capture','Reel').Intent=='Pull','tether pull');supportInput.InputEnded:Fire(pointer);check(last('capture','Reel').Intent=='Steady','tether steady release');tested.Buttons.Secondary.Object.InputBegan:Fire(pointer);check(last('capture','Reel').Intent=='Ease','tether ease');tested:open('More');local found=false;for _,x in ipairs(routed)do if x.Kind=='capture' and x.Action=='Reel' and x.Payload.Intent=='Steady' then found=true end end;check(found,'modal neutral');tested:open(nil)
v=flightState('Docked');v.Revision=7;tested:applyVehicle(v);local own=ownerState(false);own.Coins=1000;tested:applyProfile(own);tested:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});tested:setContext({OwnPlot=true,NearBuild=true,NearRegister=true,NearTankId='TankStarterA',NearForge=true});local oldCount=#routed;check(not tested:owner('BuyTank',{TankId='TankStarterC'}) and #routed==oldCount,'direct Build station no purchase');tested:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'});talk(tested,'AquariumContractor',1)
do local before=#routed;local tab=assert(tested.Body:FindFirstChild('AquariumTab_Tanks',true));tab.Activated:Fire();check(tested.AquariumBuildTab=='Tanks'and #routed==before+0,'actual tank tab local only');local tank=assert(tested.Body:FindFirstChild('Tank Starter C',true));local action=assert(tank:FindFirstChild('Action'));check(action.Selectable and action.Size.Y.Offset>=44,'actual tank purchase requires accessible selection');action.Activated:Fire();check(tested.Model.Panel=='Expansion'and #routed==before,'tank selection does not spend before explicit confirm');local confirm=assert(tested.Body:FindFirstChild('Install tank',true)):FindFirstChild('Action');check(confirm.Selectable,'explicit tank confirmation');confirm.Activated:Fire()end;local cmd=last('owner','BuyTank');check(cmd.Payload.TankId=='TankStarterC','optional exact tank');check(tested.Model.Private.Aquarium.Tanks.TankStarterC==nil,'no optimistic tank');tested:applyOwnerReceipt({Ok=false,Reason='SavePending',Generation=1,Sequence=cmd.Sequence,RequestId=cmd.RequestId});time+=2;tested:retryOwner();check(last('owner','BuyTank').RequestId==cmd.RequestId,'same durable retry ID');tested:applyOwnerReceipt({Ok=false,Reason='InsufficientCoins',Generation=1,Sequence=cmd.Sequence,RequestId=cmd.RequestId});check(tested.Model.Pending==nil,'terminal reject clear')
do
 tested:setContext({OwnPlot=true});check(tested:open('Manage',true),'actual own aquarium management')
 local tab=assert(tested.Body:FindFirstChild('AquariumTab_Tanks',true));tab.Activated:Fire();check(tested.AquariumManageTab=='Tanks','actual Manage tank list')
 local tank=assert(tested.Body:FindFirstChild('Tank Starter A',true));local open=assert(tank:FindFirstChild('Action'));check(open.Selectable and open.Size.Y.Offset>=44,'actual view specimen control');open.Activated:Fire()
 check(tested.Model.Panel=='Animals'and tested.Model.SelectedSpecimen==own.Aquarium.Tanks.TankStarterA.SpecimenId,'selected exact own exhibited specimen')
 check(not tested:guideCollectionTank(nil)and not tested:guideCollectionTank('TankStarterB'),'invalid/unrelated tank does not guide')
 local guide=assert(tested.Body:FindFirstChild('GuideCompatibleTank',true),'actual contextual find tank');check(guide.Selectable and guide.Size.Y.Offset>=44,'actual find my tank accessible');local before=#routed;guide.Activated:Fire();local routes=0;for i=before+1,#routed do if routed[i].Kind=='route'then check(routed[i].Action=='Tank'and routed[i].Payload=='TankStarterA','exact compatible tank marker only');routes+=1 end end
 check(tested.Model.Panel==nil and routes==1,'actual approved tank marker closes panel')
end
tested:setViewedPlot({PlotId='Plot02',OwnerUserId=8,Generation=1,Occupied=true,Name='Guest',Coins=99999});tested:setContext({OwnPlot=false});n=#routed;tested:owner('Sell',{SpecimenId='unknown',Confirm=true});check(#routed==n,'visitor no owner mutation');check(tested.Model.ViewedPlot.Coins==nil,'no public Coins')
check(tested:changeSetting('CameraSensitivity',1.5),'actual sensitivity control');local prefCmd=last('owner','UpdatePreferences');check(prefCmd.Payload.Key=='CameraSensitivity' and prefCmd.Payload.Value==1.5,'exact preference payload');check(tested.Settings.Sensitivity==1.5 and tested.Model.Private.Preferences.CameraSensitivity~=1.5,'immediate preview no false durable state');tested:applyOwnerReceipt({Ok=false,Reason='SavePending',Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Settings.Sensitivity==1.5,'pending preference preview retained');tested:applyOwnerReceipt({Ok=false,Reason='InvalidPreference',Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Settings.Sensitivity==tested.Model.Private.Preferences.CameraSensitivity,'rejected preview restored')
check(tested:changeSetting('AimAssist',false),'actual capture guidance setting');prefCmd=last('owner','UpdatePreferences');check(player:GetAttribute('TT_SubAimAssist')==false,'canonical local guidance attribute');local pref=Profile.New(7,500);assert(Rules.ApplyOwner(pref,'UpdatePreferences',{Key='AimAssist',Value=false},1000));local confirmed=Rules.View(pref,1000);confirmed.PlotId='Plot01';confirmed.Generation=1;tested:applyOwnerReceipt({Ok=true,State=confirmed,Result={Key='AimAssist',Value=false},Generation=1,Sequence=prefCmd.Sequence,RequestId=prefCmd.RequestId});check(tested.Model.Private.Preferences.AimAssist==false,'actual preference durable confirmation')
tested:owner('ClaimDailyReward',{DayKey=own.DailyRewards.DayKey,TrackIndex=own.DailyRewards.NextIndex});cmd=last('owner','ClaimDailyReward');check(cmd.Payload.DayKey==own.DailyRewards.DayKey,'global private reward exact')
-- Crash screen: authoritative zero HP suppresses all input and controls.
local crashState=flightState('Crash');crashState.Revision=8;check(tested:applyVehicle(crashState),'server crash snapshot');check(tested.CrashLayer.Visible and not tested.Root.Visible,'only crash caption visible');check(not tested:open('More') and not tested:primaryAction(),'crash blocks menus/primary');check(not tested:applyCapture(snap),'late capture rejected');check(last('input','Enabled')==false,'actual control disabled')
v=flightState('Docked');v.Revision=9;v.LastRecovery='Crash';v.CrashSequence=1;tested:applyVehicle(v);check(not tested.CrashLayer.Visible and tested.Root.Visible,'actual dock restored');check(last('input','Enabled')==true,'actual controls restored')
tested:setViewedPlot(nil);tested:setContext({NearHarbor=true});check(not tested:open('Hangar'),'no direct docked garage');tested:setContext({NearHarbor=true,NearMerchantId='FrameDealer'});check(not tested:open('Hangar'),'near alone does not open garage');talk(tested,'FrameDealer',2);local arrow=tested.Wide and tested.Wide:FindFirstChild('NextFrame',true) or tested.Body and tested.Body:FindFirstChild('NextFrame',true);check(arrow~=nil,'real carousel next button');local selected=tested.Model.SelectedFrame;arrow.Activated:Fire();check(tested.Model.SelectedFrame~=selected,'actual carousel page switches');local content=tested.Wide or tested.Body;check(not content:FindFirstChild('EnergyBudget',true) and not content:FindFirstChild('LevelProgress',true),'frame dealer no gear or engineer actions')
local priceCard=content:FindFirstChild('UnlockFrame',true);local actualPrice=false
for _,node in ipairs(priceCard and priceCard:GetDescendants()or {})do if node:IsA('TextLabel') and node.Text==Model.exactCoins(Catalog.Frames[tested.Model.SelectedFrame].Price)..' Coins' then actualPrice=true end end
check(actualPrice and priceCard:FindFirstChild('Icon_Coin',true)~=nil,'locked actual frame has explicit bold authoritative price and coin')
check(tested.Close.Icon.ZIndex>tested.ModalHeader.ZIndex and tested.Close.Icon.AnchorPoint==Vector2.new(.5,.5) and tested.Close.Icon.Position.X.Scale==.5 and tested.Close.Icon.Position.Y.Scale==.5,'close pictogram centered above visible header')
for _,key in ipairs({'PreviousFrame','NextFrame'})do local b=content:FindFirstChild(key,true);local chevron=b:FindFirstChild('CenteredChevron');check(chevron and chevron.Position.X.Scale==.5 and chevron.Position.Y.Scale==.5 and chevron.AnchorPoint==Vector2.new(.5,.5) and b.Size.X.Offset>=44,'actual carousel chevrons centered in accessible target')end
local previous=content:FindFirstChild('PreviousFrame',true);previous.Activated:Fire();check(tested.Model.SelectedFrame==selected,'actual previous arrow restores owned model');content=tested.Wide or tested.Body
-- The tooltip is a local readable catalog detail, not an equip/purchase
-- or use-ability command. Hover, focus, tap and explicit dismiss all work.
local abilityCard=content:FindFirstChild('SignatureAbility',true);local info=abilityCard:FindFirstChild('AbilityInfo',true);local tip=abilityCard:FindFirstChild('AbilityTooltip',true)
check(info and tip and not tip.Visible and info.Size.X.Offset>=44 and info.Size.Y.Offset>=44,'ability info default hidden, tap target actual')
local actionCount=#routed;tested.Input='Keyboard';abilityCard.MouseEnter:Fire();local effect=tip:FindFirstChild('ActualAbilityEffect');local timing=tip:FindFirstChild('ActualAbilityTiming')
check(tip.Visible and effect.Text:find('Steadier') and timing.Text:find('3s active') and timing.Text:find('25s cooldown') and #routed==actionCount,'actual hover renders source-confirmed ability effect and timing only')
abilityCard.MouseLeave:Fire();check(not tip.Visible,'ability hover exit hides')
info.SelectionGained:Fire();check(tip.Visible,'keyboard/gamepad focus shows actual tooltip')
supportInput.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape,UserInputType=Enum.UserInputType.Keyboard},false);check(not tip.Visible and tested.Model.Panel=='Hangar','Escape dismisses tooltip without leaving actual showroom')
tested.Input='Touch';info.Activated:Fire();check(tip.Visible and #routed==actionCount,'actual tap pins read-only info');info.Activated:Fire();check(not tip.Visible,'repeat touch tap dismisses info');tested.Input='Keyboard'
local gearTab=content:FindFirstChild('GearTab',true);check(gearTab and gearTab.Selectable,'actual showroom category tab reachable');gearTab.Activated:Fire();content=tested.Wide or tested.Body
check(tested.ShowroomTab=='Gear' and tested.Model.Panel=='Hangar' and content:FindFirstChild('LoadoutEnergy',true) and not content:FindFirstChild('EnergyBudget',true),'dealer tab views actual equipped gear read-only')
check(not tested.Model:canOwnerAction('EquipWeapon',{}) and not tested.Model:canOwnerAction('BuyModule',{}),'showroom tabs cannot bypass specialist lease')
local moduleTab=content:FindFirstChild('ModulesTab',true);moduleTab.Activated:Fire();check(tested.ShowroomTab=='Modules' and tested.Model.Panel=='Hangar','module inspection stays same dealer')
content=tested.Wide or tested.Body;content:FindFirstChild('AbilityTab',true).Activated:Fire();content=tested.Wide or tested.Body;check(content:FindFirstChild('ActualSignatureAbility',true)~=nil,'actual selected signature ability card')
content:FindFirstChild('OverviewTab',true).Activated:Fire();check(tested.ShowroomTab=='Overview','overview returns to actual stat and purchase controls')
check(not tested:open('Utility'),'cross category modal denied');tested:setContext({NearHarbor=true});check(tested.Model.Panel==nil and not tested.ModalLayer.Visible,'walking away closes actual garage')
tested:setContext({NearHarbor=true,NearMerchantId='UtilityDealer'});talk(tested,'UtilityDealer',3);check(tested.Model:canOwnerAction('BuyModule',{}) and not tested.Model:canOwnerAction('BuyWeapon',{}),'only module category mutation');tested:applyMerchantState({WorldSessionId='fixtureWorld',OwnerUserId=7,Generation=1,PlotId='Plot01',Revision=4,Accepted=false,Reason='LeaseExpired'});check(tested.Model.Panel==nil and not tested.Model:canOwnerAction('BuyModule',{}),'lease revoke closes actual module panel');check(not tested:applyMerchantState(merchantState('UtilityDealer',3)),'old duplicate merchant cannot reopen');tested:open(nil)
v=flightState('Flight');v.Revision=10;tested:applyVehicle(v);tested.Buttons.Cargo.Object.Activated:Fire();check(tested.Model.Panel=='Inventory','actual CARGO button opens sealed inventory');check(not tested.Model:canOwnerAction('Sell',{}),'inventory read-only mid-dive');tested:open(nil)
-- Canonical cargo escrow fixture, matching actual current carrier.
local recovery=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={invoke=function(a,b)return log('vehicle',a,b)end,setInputEnabled=function(value)log('input','Enabled',value)end,setContext=function(a)return log('context',a)end,owner=function(d)return log('owner',d.Action,d)end,requestPlots=function()return log('read','RefreshRecovery',true)end}})
recovery:setSession('fixtureWorld');recovery:start();local rp=Profile.New(7,500);rp.Coins=153;local exp='fixtureWorld:7:2:trip:1';check(Rules.SecureSpecimen(rp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550,nil,exp),'actual recovery fish');check(Rules.PrepareCrashCargo(rp,'Escrow_widget',exp,551),'actual durable escrow');local rs=Rules.View(rp,1000);rs.Generation=1;rs.PlotId='Plot01';local rv=flightState('Docked');rv.DockBusy=true;rv.CrashRecoveryId='Escrow_widget';rv.CrashRecoveryPending=true;rv.LastRecovery='Crash';recovery:applyVehicle(rv);recovery:applyProfile(rs)
check(recovery.RecoveryPanel.Visible and recovery.RecoverButton.Enabled and recovery.LeaveButton.Enabled,'two actual explicit choices')
check(string.find(recovery.RecoverButton.Text.Text,'16 COINS')~=nil,'actual authoritative fee')
recovery.RecoverButton.Object.Activated:Fire();local recoverReq=last('owner','ResolveCrash');check(recoverReq.Payload.EscrowId=='Escrow_widget' and recoverReq.Payload.Choice=='Recover','exact explicit recover button')
check(recovery.Model.Private.Coins==153,'no optimistic debit')
recovery:applyOwnerReceipt({Ok=false,Reason='RateLimited',RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence})
check(recovery.Model.Pending==recoverReq and recovery.RecoveryRetry.Object.Visible and recovery.RecoveryRefresh.Object.Visible and not recovery.RecoverButton.Object.Visible and recovery.Model.Private.Coins==153,'rate-limit reply never destroys an ambiguous immutable paid choice')
time+=2;recovery:_render();recovery.RecoveryRetry.Object.Activated:Fire();check(last('owner','ResolveCrash')==recoverReq,'same exact payment retry after transport rate-limit')
recovery:applyOwnerReceipt({Ok=false,Reason='SavePending',RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence})
local success,result=Rules.ResolveCrash(rp,'Escrow_widget','Recover',1001);check(success and result.Count==1 and result.CoinsSpent==16,'actual recovery confirmed')
local updated=Rules.View(rp,1002);updated.Generation=1;updated.PlotId='Plot01';recovery:applyProfile(updated)
check(recovery.Model.Private.CrashRecovery==nil and recovery.Model.Pending==recoverReq,'checkpoint can arrive before exact paid receipt')
rv=flightState('Docked');rv.Revision=3;recovery:applyVehicle(rv)
check(recovery.Model:mode()=='Recovery' and recovery.RecoveryPanel.Visible and recovery.Model.Pending==recoverReq,'cleared carrier gate plus lost decision ack retains exact recovery controls')
recovery:applyOwnerReceipt({Ok=false,Reason='RateLimited',RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence})
check(recovery.RecoveryPanel.Visible and recovery.RecoveryRetry.Object.Visible and recovery.RecoveryRefresh.Object.Visible,'checkpoint plus rate-limit cannot strand the Recovery panel')
time+=2;recovery:_render();recovery.RecoveryRefresh.Object.Activated:Fire();check(last('read','RefreshRecovery')==true,'status refresh actual existing read action')
local mismatched=table.clone(result);mismatched.EscrowId='another-escrow'
check(not recovery:applyOwnerReceipt({Ok=true,RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence,Result=mismatched,State=updated})and recovery.Model.Pending==recoverReq,'mismatched receipt cannot retire paid decision')
time+=2;recovery:_render();recovery.RecoveryRetry.Object.Activated:Fire();check(last('owner','ResolveCrash')==recoverReq,'immutable request retried after checkpoint')
recovery:applyOwnerReceipt({Ok=true,RequestId=recoverReq.RequestId,Sequence=recoverReq.Sequence,Result=result,State=updated});check(recovery.Model.Private.Coins==137 and not recovery.RecoveryPanel.Visible and recovery.Model.Pending==nil,'confirmed exact debit and already-cleared carrier opens the dock')
rv=flightState('Docked');rv.Revision=3;recovery:applyVehicle(rv);check(not recovery.RecoveryPanel.Visible and recovery.Root.Visible,'recovery cleared after real vehicle release');recovery:destroy()
-- Real committed and never-committed merchant receipts lost before crash.
-- Drive the production GUI against actual AquariumService/ProfileStore and
-- MerchantAccessService, not invented successful receipt data. New spend
-- stays merchant-gated; only the immutable previously requested cmd replays.
local FixtureStore=require('../../src/aquarium/ProfileStore');local FixtureService=require('../../src/aquarium/AquariumService');local FixtureMerchant=require('../../src/aquarium/MerchantAccessService');local FixtureCatalog=require('../../src/aquarium/MerchantCatalog')
for _,committed in ipairs({true,false})do
 mode=if committed then 'Gamepad' else 'Touch';supportInput.TouchEnabled=not committed;supportInput.KeyboardEnabled=false;supportInput.GamepadEnabled=committed;local serverNow=1700300000;local serial=0;local db={Data={}}
 function db:GetAsync(key)return Profile.Copy(self.Data[key])end
 function db:UpdateAsync(key,fn)local next=fn(Profile.Copy(self.Data[key]));if next then self.Data[key]=Profile.Copy(next);return Profile.Copy(next)end end
 local store=FixtureStore.new({Backend=db,StoreName=FixtureStore.StoreName,Clock=function()return serverNow end,Token=function()serial+=1;return 'merchant-retry-'..serial end,JobId='fixture-merchant-retry',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local leases=FixtureMerchant.new({Now=function()return serverNow end,Duration=90});local docked=true;local near=nil;local crashProof=false
 local function ctx(ad)return {OwnerUserId=7,PlotId=ad.PlotId,Generation=ad.Generation,Living=true,Docked=docked,NearMerchantId=near,OwnPlot=false}end
 local service=FixtureService.new({Store=store,Clock=function()return serverNow end,AuthorizeOwner=function(uid,action,payload,ad)local required=FixtureCatalog.RequiredMerchant(action);if required then return leases:Authorize(uid,ad.Generation,action,ctx(ad))end;return docked end,IsDocked=function()return docked end,CanCapture=function()return not docked end,VerifyCrash=function()return crashProof end})
 local admitted,ad=service:Admit(7);check(admitted and ad.PlotId=='Plot01' and ad.Generation==1,'actual merchant-retry owner admission')
 -- Earn the upgrade funds through real durable capture/unload/sale, not test coins.
 for j=1,4 do
  if service:GetOwnerState(7).Coins>=Catalog.Utility.DriveFin.GradePrices[1] then break end
  docked=false;local caught,fish=service:SecureSpecimen(7,ad.Generation,'merchant-seed-'..j,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect');check(caught,'actual earnings fish');docked=true;check(service:Unload(7,ad.Generation,'merchant-unload-'..j),'actual earnings unload')
  local seed=service:GetOwnerState(7);local sale=service:ApplyOwner(7,{Generation=ad.Generation,Sequence=seed.NextSequence,RequestId='merchant-sale-'..j,Action='Sell',Payload={SpecimenId=fish.SpecimenId,Confirm=true}});check(sale.Ok,'actual earnings sale')
 end
 local before=service:GetOwnerState(7);local cost=Catalog.Utility.DriveFin.GradePrices[1];check(before.Coins>=cost,'actual earned module funds');local sent={}
 local delayed=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,owner=function(cmd)table.insert(sent,cmd)end,openMerchant=function(id)return id=='UtilityDealer'end}})
 delayed:setSession('fixtureWorld');delayed:start();delayed:applyVehicle(flightState('Docked'));delayed:applyProfile(before);near='UtilityDealer';delayed:setContext({NearHarbor=true,NearMerchantId=near});check(delayed:requestMerchant(near),'explicit module dealer talk');check(leases:Open(7,ad.Generation,near,ctx(ad)),'actual accepted server merchant lease');local m=leases:Snapshot(7,ad.Generation,ctx(ad));m.WorldSessionId='fixtureWorld';m.OwnerUserId=7;m.Accepted=true;check(delayed:applyMerchantState(m) and delayed.Model.Panel=='Utility','accepted module panel')
 check(delayed:owner('BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'}),'actual merchant mutation request');local original=sent[#sent];check(original.Sequence==before.NextSequence and delayed.Model.Pending==original,'immutable pending original')
 if committed then local ack=service:ApplyOwner(7,original);check(ack.Ok and ack.Result.CoinsSpent==cost and service:GetOwnerState(7).Coins==before.Coins-cost,'actual durable purchase committed; ack dropped')end
 delayed:applyOwnerReceipt({Ok=false,Reason='SavePending',Generation=ad.Generation,Sequence=original.Sequence,RequestId=original.RequestId});check(delayed.Model.Pending==original,'unconfirmed pending retained')
 near=nil;delayed:setContext({NearHarbor=true});check(delayed.Model.Panel==nil and not delayed.Model:canOwnerAction('BuyModule',{}),'leaving merchant closes and denies fresh mutation');time+=2;local n=#sent;delayed:retryOwner();check(#sent==n+1 and sent[#sent]==original,'outside dealer still exact original retry')
 local outside=service:ApplyOwner(7,sent[#sent]);check(if committed then outside.Ok and outside.Replayed==true else not outside.Ok and outside.Reason=='OwnerInteractionRequired','server exact retry outside reveals committed receipt or no-spend rejection');check(service:GetOwnerState(7).Coins==before.Coins-(if committed then cost else 0),'outside retry never duplicates purchase')
 -- Drop this second acknowledgement too, then actual current-trip escrow.
 docked=false;local v=flightState('Flight');v.Revision=3;delayed:applyVehicle(v);local trip='fixtureWorld:7:2:trip:9';local caught=service:SecureSpecimen(7,ad.Generation,'merchant-crash-fish','PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',nil,trip);check(caught,'actual current trip fish');v=flightState('Crash');v.Revision=4;delayed:applyVehicle(v);check(delayed.Model.Pending==original,'crash retains unknown receipt');crashProof=true;check(service:PrepareCrashCargo(7,ad.Generation,'merchant-crash-escrow',trip),'actual crash escrow');docked=true
 v=flightState('Docked');v.Revision=5;v.DockBusy=true;v.CrashRecoveryPending=true;v.CrashRecoveryId='merchant-crash-escrow';v.LastRecovery='Crash';delayed:applyVehicle(v);local escrow=service:GetOwnerState(7);delayed:applyProfile(escrow);check(delayed.RecoveryRetry.Object.Visible and not delayed.LeaveButton.Object.Visible and delayed.Model.Pending==original,'pending receipt recovery surfaces explicit retry')
 time+=2;delayed:_render();check(delayed.RecoveryRetry.Enabled,'retry enabled after cooldown');if committed then check(gui.SelectedObject==delayed.RecoveryRetry.Object,'gamepad recovery focuses legal retry')end;n=#sent;delayed.RecoveryRetry.Object.Activated:Fire();check(#sent==n+1 and sent[#sent]==original,'actual recovery retry button sends same request identity')
 local settled=service:ApplyOwner(7,sent[#sent]);check(if committed then settled.Ok and settled.Replayed==true else not settled.Ok and settled.Reason=='CrashRecoveryRequired','server committed receipt or explicit crash rejection');check(service:GetOwnerState(7).Coins==escrow.Coins,'no duplicate spend or uncommitted hidden spend');check(delayed:applyOwnerReceipt(settled) and delayed.Model.Pending==nil,'actual replay/terminal rejection clears pending');check(delayed.RecoverButton.Object.Visible and delayed.LeaveButton.Object.Visible and delayed.LeaveButton.Enabled,'actual crash decision no longer deadlocks');n=#sent;check(not delayed:owner('BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'}) and #sent==n,'fresh unauthorized merchant request still blocked')
 local choice=if committed then 'Recover' else 'Leave';local control=if committed then delayed.RecoverButton else delayed.LeaveButton;control.Object.Activated:Fire();if choice=='Leave'then check(#sent==n and delayed.LeaveConfirmation and delayed.RecoverButton.Text.Text=='GO BACK','first irreversible leave is only an inline confirmation');delayed.RecoverButton.Object.Activated:Fire();check(#sent==n and not delayed.LeaveConfirmation,'back does not send cargo loss');control.Object.Activated:Fire();time+=.4;delayed:_render();control.Object.Activated:Fire()end;local request=sent[#sent];check(request.Action=='ResolveCrash' and request.RequestId~=original.RequestId and request.Sequence==escrow.NextSequence and request.Payload.Choice==choice,'new explicit exact recovery decision');local resolution=service:ApplyOwner(7,request);check(resolution.Ok and resolution.Result.Choice==choice and resolution.Result.CoinsSpent==(if committed then escrow.CrashRecovery.Cost else 0),'actual chosen crash transaction committed');check(delayed:applyOwnerReceipt(resolution) and delayed.Model.Pending==nil and service:GetOwnerState(7).CrashRecovery==nil,'actual escrow settled without merchant deadlock');check(service:GetOwnerState(7).Coins==escrow.Coins-resolution.Result.CoinsSpent,'exact final balance');delayed:destroy()
end
-- Touch reach is real reticle depth only in AIM, and switches back to
-- movement while STEER is selected. Focus release invalidates held reach.
mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;supportInput.GamepadEnabled=false
local axes,aims={},{};local tr=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,setHeldAxis=function(a,v,src)table.insert(axes,{Axis=a,Value=v,Source=src})end,aimDelta=function(x,y,z)table.insert(aims,z)end,capture=function()end}})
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
local function countSpecimenRows(body)local n=0;for _,d in ipairs(body:GetDescendants())do if d.Name=='Details' and d:IsA('GuiButton') and d.Parent.Name:match('^Specimen_') then n+=1 end end;return n end
for _,device in ipairs({'Keyboard','Touch','Gamepad'})do
 mode=device;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad';fixtureSize=if device=='Touch' then Vector2.new(390,844)else Vector2.new(1366,768);world.CurrentCamera.ViewportSize=fixtureSize
 local pager=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,getCreatureTemplate=function(id)return fixtureModel(id)end,owner=function(cmd)return log('owner',cmd.Action,cmd)end}})
 pager:setSession('fixtureWorld');pager:start();pager:applyVehicle(flightState('Docked'));pager:applyProfile(bigState);pager:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});pager:setContext({OwnPlot=true,NearHarbor=true});pager:open('Animals')
 check(countSpecimenRows(pager.Body)==12 and countViews(pager.Body)==0 and pager.AnimalPage==1,'native bounded preview page '..device)
 local nextPage=pager.Body:FindFirstChild('NextPage',true);check(nextPage and nextPage.Selectable,'next page accessible '..device);nextPage.Activated:Fire();check(pager.AnimalPage==2 and countSpecimenRows(pager.Body)==12 and countViews(pager.Body)==0,'actual next page bounded '..device)
 if device=='Gamepad' then
  local details={};for _,d in ipairs(pager.Body:GetDescendants())do if d.Name=='Details' and d:IsA('GuiButton') then table.insert(details,d)end end
  check(#details==12,'repeated semantic control names actual');local original=details[2];local itemName=original.Parent.Name;gui.SelectedObject=original;pager:refreshModal()
  check(gui.SelectedObject and gui.SelectedObject.Name=='Details' and gui.SelectedObject.Parent.Name==itemName,'same exact record/action ancestry restored')
  pager.AnimalFilter='Pod';pager.Model.SelectedSpecimen=nil;pager.AnimalPage=1;pager:refreshModal();check(gui.SelectedObject==pager.Close.Object,'missing exact focused record falls back safe Close')
  pager.AnimalFilter='All';pager:refreshModal()
 end
 local prev=pager.Body:FindFirstChild('PreviousPage',true);if pager.AnimalPage>1 then prev.Activated:Fire();check(pager.AnimalPage==1 and countSpecimenRows(pager.Body)==12 and countViews(pager.Body)==0,'actual previous page bounded '..device)end
 pager.AnimalPage=84;pager.Model.SelectedSpecimen=nil;pager:refreshModal();check(countSpecimenRows(pager.Body)==4 and countViews(pager.Body)==0,'last real page accessible '..device);check(not pager.Body:FindFirstChild('NextPage',true).Selectable,'last page disabled '..device);pager:destroy()
end
-- Real UI audio callback wiring. The local UI may only emit explicit
-- panel/select cues; durable success/error/capture remains WorldAudio.
mode='Keyboard';supportInput.TouchEnabled=false;supportInput.KeyboardEnabled=true;supportInput.GamepadEnabled=false
local cues,requests,merchantRequests={},{},{}
local soundUI=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,uiCue=function(key,gain)table.insert(cues,{Key=key,Gain=gain});return true end,owner=function(d)table.insert(requests,d)end,openMerchant=function(id)table.insert(merchantRequests,id);return true end,requestPlots=function()end,getFrameTemplate=function(id)return fixtureModel(id)end}})
soundUI:setSession('fixtureWorld');soundUI:start();soundUI:applyVehicle(flightState('Docked'));soundUI:applyProfile(ownerState(false));soundUI:setContext({NearHarbor=true})
check(#cues==0,'no UI audio during boot/snapshot/context')
soundUI.Buttons.More.Object.Activated:Fire();check(#cues==1 and cues[1].Key=='UI.PanelOpen' and cues[1].Gain<1,'explicit More open once')
soundUI:refreshModal();soundUI:_render();soundUI:open('More',true);check(#cues==1,'rebuild/unchanged open never sounds')
check(not soundUI.Body:FindFirstChild('Hangar',true),'More has no direct Garage shortcut');local merchantsButton=soundUI.Body:FindFirstChild('Merchants',true);merchantsButton.Activated:Fire();check(#cues==2 and cues[2].Key=='UI.PanelOpen' and soundUI.Model.Panel=='Merchants','explicit read-only merchant directory navigation')
soundUI.Close.Object.Activated:Fire();check(#cues==3 and cues[3].Key=='UI.PanelClose','explicit directory close');soundUI:setContext({NearHarbor=true,NearMerchantId='FrameDealer'});check(not soundUI:open('Hangar',true),'near without server lease denied');soundUI.Buttons.Primary.Object.Activated:Fire();check(#merchantRequests==1 and merchantRequests[1]=='FrameDealer' and #cues==3 and soundUI.Model.Panel==nil,'actual talk request no speculative panel cue')
check(soundUI:applyMerchantState(merchantState('FrameDealer',1)) and soundUI.Model.Panel=='Hangar' and #cues==4 and cues[4].Key=='UI.PanelOpen','real server accepted salesman opens showroom once')
local container=soundUI.Wide or soundUI.Body;local nextFrame=container:FindFirstChild('NextFrame',true);nextFrame.Activated:Fire();check(#cues==5 and cues[5].Key=='UI.Select','actual frame selection click once');soundUI:refreshModal();check(#cues==5,'Garage rebuild no cue')
soundUI.Close.Object.Activated:Fire();check(#cues==6 and cues[6].Key=='UI.PanelClose','explicit close once');soundUI:open('Quests');check(#cues==6,'automatic/programmatic opening silent')
local weekly=soundUI.Body:FindFirstChild('Weekly',true);weekly.Activated:Fire();check(#cues==7 and cues[7].Key=='UI.Select','actual changed quest tab sound');soundUI.Body:FindFirstChild('Weekly',true).Activated:Fire();check(#cues==7,'unchanged tab silent')
local d=soundUI.Model.Private.DailyRewards;soundUI:owner('ClaimDailyReward',{DayKey=d.DayKey,TrackIndex=d.NextIndex});check(#requests==1 and #cues==7,'no local confirm on owner request');local req=requests[1];soundUI:applyOwnerReceipt({Ok=false,Reason='RateLimited',RequestId=req.RequestId,Sequence=req.Sequence});check(#cues==7,'terminal owner error stays central')
check(not soundUI:uiCue('UI.Confirm') and #cues==7,'UI cannot synthesize confirmed receipt sound');soundUI:setSession('differentWorld');check(#cues==7,'automatic session close silent')
soundUI:destroy()
-- Accepted reward presentation: use actual durable rules result, not a fake
-- animation-only sample. The GUI's one notice/wallet lane stays in place.
mode='Keyboard';supportInput.TouchEnabled=false;supportInput.KeyboardEnabled=true;supportInput.GamepadEnabled=false;fixtureSize=Vector2.new(1366,768);world.CurrentCamera.ViewportSize=fixtureSize
local rewardRequests={};local rewardUI=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,owner=function(d)table.insert(rewardRequests,d)end,capture=function()end}})
rewardUI:setSession('fixtureWorld');rewardUI:start();rewardUI:applyVehicle(flightState('Docked'))
local banked=Profile.New(7,500);banked.Generation=1;banked.PlotId='Plot01';banked.Preferences.ReducedMotion=true
local ok,fish=Rules.SecureSpecimen(banked,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',525);check(ok,'real specimen secured');check(Rules.Unload(banked,530),'real specimen unloaded');check(Rules.ApplyOwner(banked,'Exhibit',{SpecimenId=fish.SpecimenId,TankId='TankStarterA'},535),'actual exhibit')
local before=Rules.View(banked,1500);before.Generation=1;before.PlotId='Plot01';rewardUI:applyProfile(before);rewardUI:setViewedPlot({PlotId='Plot01',Generation=1,OwnerUserId=7,Occupied=true});rewardUI:setContext({OwnPlot=true,NearRegister=true})
check(rewardUI:owner('CollectIncome',{}),'actual collect command');check(rewardUI.WalletReward==nil and rewardUI.Notice==nil,'pending request no reward visual')
local receipt=rewardRequests[1];local yes,r=Rules.ApplyOwner(banked,'CollectIncome',{},1500);check(yes and r.CoinsAwarded>0,'actual positive treasury receipt');local after=Rules.View(banked,1500);after.Generation=1;after.PlotId='Plot01'
check(rewardUI:applyOwnerReceipt({Ok=true,RequestId=receipt.RequestId,Sequence=receipt.Sequence,Generation=1,Result=r,State=after}),'real ack accepted');check(rewardUI.Notice.Icon=='Coin' and rewardUI.WalletReward.Amount==r.CoinsAwarded,'semantic coin feedback exact earned amount');check(rewardUI.NoticeSeal.Object.Visible and rewardUI.WalletRate.Text=='+'..Model.coins(r.CoinsAwarded),'wallet award uses existing line');check(rewardUI.WalletMotion==nil,'reduced motion disables interpolation');check(not rewardUI:applyOwnerReceipt({Ok=true,RequestId=receipt.RequestId,Sequence=receipt.Sequence,Generation=1,Result=r,State=after}),'duplicate accepted receipt ignored');out.reward_coin_confirmed={Size={1366,768},Tree=serialize(rewardUI.Screen)}
time+=2;rewardUI:_visualStep();check(rewardUI.WalletReward==nil and rewardUI.WalletRate.Text~='+'..Model.coins(r.CoinsAwarded),'award expires restores income line');time+=3;rewardUI:_render();check(not rewardUI.NoticeSeal.Object.Visible,'expired reward seal hidden')
local vs=flightState('Flight');vs.Revision=3;rewardUI:applyVehicle(vs);vs=table.clone(vs);vs.Revision=4;vs.Shield=20;rewardUI:applyVehicle(vs);check(rewardUI.DamageKind=='Shield' and rewardUI.HullLabel.Text=='Health','shield-only hit never falsely labels hull damage');rewardUI:_visualStep();check(rewardUI.ShieldRim.Color==localRequire('OverhaulUITheme').Colors.Cyan,'shield active rim')
vs=table.clone(vs);vs.Revision=5;vs.Hull=20;rewardUI:applyVehicle(vs);rewardUI:_visualStep();check(rewardUI.HullLabel.Text=='Health' and rewardUI.HullNumber.TextColor3==localRequire('OverhaulUITheme').Colors.Coral and rewardUI.DamageKind=='Hull','low hull clear textual danger');check(rewardUI.HullRim.Color==localRequire('OverhaulUITheme').Colors.Coral,'hull warning red actual');out.reward_hull_damage={Size={1366,768},Tree=serialize(rewardUI.Screen)}
time+=2;rewardUI:_visualStep();check(rewardUI.DamageKind==nil,'bounded damage effect resets')
-- New discovery from actual SecureSpecimen receipt, existing capture protocol.
rewardUI:setViewedPlot(nil);local discoveryProfile=Profile.New(7,500);local got,record=Rules.SecureSpecimen(discoveryProfile,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',550);check(got and record.FirstDiscovery,'actual discovery result');record.ReceiptId='actual_fixture_discovery';record.Outcome='Secured';record.SizeClass='Standard'
vs=table.clone(vs);vs.Revision=6;vs.Phase='Capture';vs.Hull=92;rewardUI:applyVehicle(vs);local resultSnap={SessionId='fixtureWorld:2:fixtureSub',ServerTime=time,Phase='RESULT',Result=record,PodCount=1,PodCapacity=3,Creatures={}}
check(rewardUI:applyCapture(resultSnap),'actual result accepted');check(rewardUI.Notice.Icon=='Rare' and rewardUI.Notice.Major and rewardUI.Notice.Title=='NEW SPECIES SECURED!','first discovery semantic seal and text');local stamp=rewardUI.Notice.At;resultSnap=table.clone(resultSnap);resultSnap.ServerTime=time+.1;rewardUI:applyCapture(resultSnap);check(rewardUI.Notice.At==stamp,'duplicate capture cannot replay reveal');out.reward_new_species={Size={1366,768},Tree=serialize(rewardUI.Screen)}
rewardUI:destroy()
-- Actual SubmarineSessionService sends this UI every authoritative accepted
-- hit, including the crash transition and shield-only damage. Nothing below
-- calls the presentation effect directly to fake a gameplay hit.
local serviceModules={}
local function requireService(path)
 local name=path:gsub('^%./','');if serviceModules[name] then return serviceModules[name]end
 local chunk=assert(loadstring(fs.readFile('src/submarine/'..name..'.luau'),name))
 setfenv(chunk,setmetatable({Vector3=Vector3,CFrame=CFrame,Vector2=Vector2,Enum=Enum,require=requireService},{__index=getfenv()}))
 local value=chunk();serviceModules[name]=value;return value
end
local Service=requireService('SubmarineSessionService')
time=1800000000;fixtureSize=Vector2.new(1366,768);world.CurrentCamera.ViewportSize=fixtureSize
local impactUI=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={},Actions={setInputEnabled=function()end,setContext=function()end,capture=function()end}})
player:SetAttribute('TT_ReducedMotion',false);player:SetAttribute('TT_SubReducedShake',false)
impactUI:setSession('impact-fixture');impactUI:start()
local seen={};local service=Service.new({
 Now=function()return time end,WorldSessionId='impact-fixture',DockPose=function()return CFrame.new(0,-25,0)end,
 RegionAt=function()return{Id='StormglassBasin',WaterType='Freshwater'}end,FilterMotion=function(_,_,_,x)return x end,
 CreateVehicle=function(_,_,pose)return{Root={Pose=pose}}end,MoveVehicle=function(h,p)h.Root.Pose=p;return true end,
 DestroyVehicle=function()end,CurrentAdmission=function()return true end,CanBoard=function()return true end,
 OnBoard=function()return true end,OnExit=function()return true end,OwnsFrame=function()return true end,
 PublishState=function(uid,v)local accepted=impactUI:applyVehicle(v);table.insert(seen,{Accepted=accepted,State=v})end
})
local function advance(dt)time+=dt;impactUI:_visualStep()end
local function beginHit(amount,reason)
 local v=service:GetState(7);local n=#seen
 check(service:ApplyDamage(7,v.Generation,amount,reason or 'Creature:Dash'),'actual service hit accepted')
 check(#seen==n+1 and seen[#seen].Accepted and impactUI.Model.Vehicle.Revision==seen[#seen].State.Revision,'actual service callback delivered accepted hit')
 return service:GetState(7)
end
local function previewImpact(name)
 out[name]={Size={fixtureSize.X,fixtureSize.Y},Tree=serialize(impactUI.Screen),ImpactTree=serialize(impactUI.ImpactScreen)}
end
check(service:Admit(7,{PlotId='Plot01',Generation=1},'GUPPY-01'),'actual impact fixture admission')
local dock=service:GetState(7);check(#seen==1 and seen[1].Accepted and not impactUI.ImpactScreen.Enabled,'docked baseline no hit')
check(service:HandleAction(7,{Generation=dock.Generation,RequestId=1,Action='Board'}),'actual board')
local flight=service:GetState(7);check(flight.Phase=='Flight' and flight.ExpeditionId~=nil and not impactUI.ImpactScreen.Enabled,'board baseline no cue')
check(impactUI.ImpactScreen.DisplayOrder<impactUI.Screen.DisplayOrder and #impactUI.ImpactEdges==4,'one edge-only layer behind HUD')
for _,edge in ipairs(impactUI.ImpactEdges)do local g=edge:FindFirstChildOfClass('UIGradient');check(edge.Active==false and edge.Selectable==false and edge.Interactable==false and edge.BackgroundTransparency==1 and g.Transparency.Keypoints[1].Value==0 and g.Transparency.Keypoints[3].Value==1,'noninteractive gradient dies away toward center')end
previewImpact('impact_normal')
local v=beginHit(math.min(10,flight.Shield*.4))
check(v.Hull==flight.Hull and v.Shield<flight.Shield and impactUI.Impact.Kind=='Shield','actual shield absorbs hit, cyan not red')
check(math.abs(impactUI.Hull.Fill.Size.X.Scale-v.Hull/v.HullMax)<1e-6 and math.abs(impactUI.Shield.Fill.Size.X.Scale-v.Shield/v.ShieldMax)<1e-6,'thick layered health/shield fill exact actual ratios');check(impactUI.Widgets.Status.BackgroundTransparency==1 and impactUI.Widgets.Pods.BackgroundTransparency==1 and not impactUI.Widgets.Status:FindFirstChildOfClass('UIStroke') and impactUI.Hull.Rim and impactUI.Shield.Rim,'transparent instrument group with separate real track outlines')
advance(.065);local cyan=impactUI.ImpactEdges[1].BackgroundColor3;local level=1-impactUI.ImpactEdges[1].BackgroundTransparency
check(cyan.B>cyan.R and level>.08 and level<.18,'cyan limited peak opacity');previewImpact('impact_shield')
local stamp=impactUI.Impact.At
check(impactUI:applyVehicle(v) and impactUI.Impact.At==stamp,'same revision retransmission cannot replay flash')
check(not impactUI:applyVehicle(flight) and impactUI.Impact.At==stamp,'stale snapshot cannot replay flash')
local n=#seen;check(not service:ApplyDamage(7,v.Generation,0,'Creature:Miss') and #seen==n and impactUI.Impact.At==stamp,'miss/no damage no cue')
advance(.13);local previousLevel=1-impactUI.ImpactEdges[1].BackgroundTransparency
v=beginHit(v.Shield+12,'Creature:Sweep')
check(impactUI.Impact.Kind=='Hull' and v.Hull<flight.Hull and v.Shield==0 and math.abs(1-impactUI.ImpactEdges[1].BackgroundTransparency-previousLevel)<.00001,'actual hull loss renews fade continuously')
advance(.065);local red=impactUI.ImpactEdges[1].BackgroundColor3
check(red.R>red.B and red.R>red.G and 1-impactUI.ImpactEdges[1].BackgroundTransparency>.14,'actual hull impact red')
check(math.abs(impactUI.Hull.Fill.Size.X.Scale-v.Hull/v.HullMax)<1e-6 and impactUI.Shield.Fill.Size.X.Scale==0,'actual hull damage fill and shield zero')
previewImpact('impact_hull')
advance(.13);previousLevel=1-impactUI.ImpactEdges[1].BackgroundTransparency;stamp=impactUI.Impact.At
v=beginHit(8,'Creature:Dash');check(impactUI.Impact.At>stamp and math.abs(1-impactUI.ImpactEdges[1].BackgroundTransparency-previousLevel)<.00001,'repeated actual hits refresh without dark-red flicker')
advance(.35);check(impactUI.ImpactScreen.Enabled and 1-impactUI.ImpactEdges[1].BackgroundTransparency>0,'latest hit not cut short by older fade')
advance(.28);check(not impactUI.ImpactScreen.Enabled and impactUI.Impact==nil,'bounded effect fully clears')
-- Real capture context also shows damage, including the reduced-flash setting.
check(service:SetCaptureMode(7,v.Generation,true),'actual capture phase')
check(not impactUI.ImpactScreen.Enabled,'capture epoch change alone no hit')
fixtureSize=Vector2.new(844,390);world.CurrentCamera.ViewportSize=fixtureSize;mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;impactUI.Input='Touch';impactUI:_layout();impactUI:_render()
player:SetAttribute('TT_SubReducedShake',true);v=beginHit(5,'Creature:Dash');advance(.065)
check(impactUI.Impact.Kind=='Hull' and 1-impactUI.ImpactEdges[1].BackgroundTransparency<=.050001,'reduced shake caps screen-edge opacity');previewImpact('impact_reduced')
player:SetAttribute('TT_SubReducedShake',false);advance(.7)
impactUI.Settings.ReducedMotion=true;v=beginHit(5,'Creature:Dash');advance(.065);check(1-impactUI.ImpactEdges[1].BackgroundTransparency<=.050001,'reduced motion also caps impact')
impactUI.Settings.ReducedMotion=false;advance(.7)
fixtureSize=Vector2.new(844,390);world.CurrentCamera.ViewportSize=fixtureSize;impactUI:_layout();impactUI:_render()
-- Same exact expedition, genuinely fatal applied damage, new Crash epoch.
local prior=v;v=beginHit(math.min(100,v.Hull),'Creature:Sweep');if v.Hull>0 then v=beginHit(math.min(100,v.Hull),'Creature:Sweep')end
check(v.Hull==0 and v.Phase=='Crash' and v.InputEpoch~=prior.InputEpoch and v.CrashSequence>prior.CrashSequence and impactUI.Impact.Kind=='Hull','actual zero hull gives one red impact across crash epoch')
advance(.065);previewImpact('impact_fatal')
stamp=impactUI.Impact.At;check(impactUI:applyVehicle(v) and impactUI.Impact.At==stamp,'repeat Crash state does not restart effect')
check(service:EmergencyRecall(7,v.Generation,'FixtureReturn') and not impactUI.ImpactScreen.Enabled,'actual return/repair clears impact')
local repaired=service:GetState(7);check(repaired.Phase=='Docked' and repaired.Hull==repaired.HullMax,'actual safe dock state')
check(service:HandleAction(7,{Generation=repaired.Generation,RequestId=2,Action='Board'}),'actual next expedition')
local nextTrip=service:GetState(7);check(nextTrip.ExpeditionId~=v.ExpeditionId and not impactUI.ImpactScreen.Enabled,'new voyage no baseline hit')
-- A replaced first baseline, stat maximum change, or old generation with a
-- lower health number is not injury. These are policy boundary snapshots,
-- not fabricated gameplay-hit animations or claims about the service.
local replacement=table.clone(nextTrip);replacement.Revision+=1;replacement.Generation+=1;replacement.VehicleId='new-hull';replacement.Hull=20
check(impactUI:applyVehicle(replacement) and not impactUI.ImpactScreen.Enabled,'new vehicle low baseline no false flash')
local changed=table.clone(replacement);changed.Revision+=1;changed.Hull=10;changed.HullMax=replacement.HullMax+1
check(impactUI:applyVehicle(changed) and not impactUI.ImpactScreen.Enabled,'changed maximum no false hit')
check(not impactUI:applyVehicle(nextTrip) and not impactUI.ImpactScreen.Enabled,'old generation cannot flash')
local epoch=table.clone(changed);epoch.Revision+=1;epoch.InputEpoch+=1;epoch.Hull=8
check(impactUI:applyVehicle(epoch) and not impactUI.ImpactScreen.Enabled,'new ordinary input epoch no false hit')
impactUI:setSession('other-impact-world');check(not impactUI.ImpactScreen.Enabled,'session change clears edge only')
local destroyed=impactUI.ImpactScreen;impactUI:destroy();service:Destroy();check(destroyed.Parent==nil and not page:FindFirstChild('TempestTideV12Impact'),'impact layer actually destroyed')
-- Real native-shaped UI map/joystick adapter. Exact accepted state and
-- actual local route contract, no unvalidated DTO or simulated remote grant.
time=1800000200;mode='Keyboard';supportInput.TouchEnabled=false;supportInput.KeyboardEnabled=true;supportInput.GamepadEnabled=false;fixtureSize=Vector2.new(1366,768);world.CurrentCamera.ViewportSize=fixtureSize
local mapUI;local route=nil;local mapEvents={};local navAvailable=true;local axisEvents={}
mapUI=Controller.new({Player=player,World=world,WorldConfig=WorldConfig,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={
 setInputEnabled=function(enabled)table.insert(mapEvents,{InputEnabled=enabled})end,setContext=function(ctx)table.insert(mapEvents,{Context=ctx})end,
 setHeldAxis=function(axis,value,source)table.insert(axisEvents,{Axis=axis,Value=value,Source=source})end,
 getNavigationState=function()
  if not navAvailable then return nil end
  local v=mapUI.Model.Vehicle;local m=Navigation.NavigationState(v,route and Navigation.Resolve(route,v)or nil)
  if m then m.Now=time;m.OwnPlotId='Plot01';m.OwnerUserId=7 end;return m
 end,
 setWaypoint=function(p,n)local v=mapUI.Model.Vehicle;local r,why=Navigation.New(v,p,n);if not r then return false,why end;local actual,reason=Navigation.Resolve(r,v);if not actual then return false,reason end;route=r;table.insert(mapEvents,{Waypoint=p});return true end,
 clearWaypoint=function()route=nil;table.insert(mapEvents,{Clear=true});return true end
}})
mapUI:setSession('fixtureWorld');mapUI:start();local mv=flightState('Flight');mv.ExpeditionId='actual-map-trip';mv.Position=Vector3.new(270,-18,80);mv.DockPosition=Vector3.new(185,-10,-48);mv.Pose=CFrame.lookAt(mv.Position,mv.Position+Vector3.new(1,0,0))
mapUI:applyVehicle(mv);mapUI:applyProfile(ownerState(false))
check(not mapUI.Buttons.Map.Object.Visible and mapUI:isMapOpen() and mapUI.MapMiniView and mapUI.MapMiniView.Visible and mapUI.Model.Panel==nil,'actual desktop automatically shows local mini without duplicate map control');check(not mapUI.Widgets.More.Visible and not mapUI.Widgets.Wallet.Visible and mapUI.MiniKey.Visible,'desktop HUD no persistent More or money, actual map binding chip')
out.map_mini={Size={1366,768},Tree=serialize(mapUI.Screen)}
local mini=mapUI.MapMiniView;mini.Hit.Activated:Fire();check(mapUI.Model.Panel=='Map' and mapUI.MapChart and not mini.Visible,'actual minimap click opens one full chart')
local chart=mapUI.MapChart;local rulesMap=localRequire('OverhaulUIMapRules');local u,v=rulesMap.Project(chart.Bounds,Vector3.new(350,-15,140))
-- Real View cursor/selection callback uses canonical world transform and
-- validates open water; native pointer location path covered by module tests.
check(chart:SelectUV(u,v) and route~=nil and mapEvents[#mapEvents].Waypoint~=nil,'valid chart selection routes exact local waypoint')
mapUI:_render();mapUI:refreshModal();check(mapUI.MapChart==chart,'position/profile redraw preserves actual map instance and cursor')
out.map_full={Size={1366,768},Tree=serialize(mapUI.Screen)}
check(not chart:SelectUV(0,0) and route~=nil,'invalid unmapped position does not clear existing waypoint')
supportInput.InputBegan:Fire({KeyCode=Enum.KeyCode.Delete,UserInputType=Enum.UserInputType.Keyboard},false);check(route==nil,'actual keyboard Delete clears selected local waypoint')
check(chart:SelectUV(u,v) and route~=nil,'actual waypoint explicitly reselected after keyboard clear')
mapUI:toggleMap();check(mapUI.Model.Panel==nil and mapUI:isMapOpen() and mapUI.MapMiniView.Visible and route~=nil,'M closes chart and restores automatic mini, local waypoint retained')
-- Reopen chart then revoke actual central navigation state. Stale model
-- snapshot cannot retain blank map or control-masked modal.
mapUI:open('Map',true);check(mapUI.MapChart~=nil,'direct chart through explicit menu')
navAvailable=false;mapUI:_render();check(not mapUI:isMapOpen() and mapUI.MapChart==nil and not mapUI.ModalLayer.Visible,'lost accepted navigation closes old chart')
check(not mapUI:toggleMap(),'no stale local map open');navAvailable=true;mapUI:_render();check(mapUI.MapMiniView.Visible,'accepted navigation restores automatic mini');check(mapUI:toggleMap() and mapUI.Model.Panel=='Map','M opens full chart directly');mapUI:toggleMap()
-- No miniature space on a compact landscape; accessible More chart route
-- remains real, not clipped or blocked/smuggled via purchase.
mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;fixtureSize=Vector2.new(640,360);world.CurrentCamera.ViewportSize=fixtureSize;mapUI.Input='Touch';mapUI:_layout();mapUI:_render()
check(mapUI.Layout.MapMini and mapUI.MapMiniView and mapUI.MapMiniView.Visible and mapUI.Model.Panel==nil,'actual short mobile automatically shows local minimap');for _,id in ipairs({'Map','Journal','Index','Cargo'})do check(not mapUI.Widgets[id].Visible,'no mobile shortcut '..id)end
check(not mapUI.Widgets.More.Visible and not mapUI.Widgets.FlightMenu.Visible,'no persistent mobile menu dots or fallback beside valid mini');mapUI.MapMiniView.Hit.Activated:Fire();check(mapUI.Model.Panel=='Map'and mapUI.ChartMenu.Object.Visible and mapUI.ChartMenu.Object.Size.X.Offset>=44,'touch mini full chart carries actual header MENU');mapUI.ChartMenu.Object.Activated:Fire();check(mapUI.Model.Panel=='More'and mapUI.MapChart==nil,'chart header opens exact More and releases chart');for _,tab in ipairs({'Index','Quests','Inventory'})do local row=mapUI.Body:FindFirstChild(tab,true);check(row and row.Selectable,'removed shortcut still in More '..tab)end;do local cargo=mapUI.Body:FindFirstChild('Inventory',true);cargo.Activated:Fire();check(mapUI.Model.Panel=='Inventory' and not mapUI.Model:canOwnerAction('Sell',{}),'actual More cargo route read-only')end;mapUI:open(nil,true);navAvailable=false;mapUI:_render();check(mapUI.Widgets.FlightMenu.Visible and not mapUI.Widgets.More.Visible and not mapUI.MapMiniView.Visible,'only genuinely unavailable map shows named touch Menu fallback');mapUI.Buttons.FlightMenu.Object.Activated:Fire();check(mapUI.Model.Panel=='More'and mapUI.Body:FindFirstChild('Inventory',true)and not mapUI.Body:FindFirstChild('Map',true),'fallback preserves menus without fake chart');mapUI:open(nil,true);navAvailable=true;mapUI:_render();check(mapUI.MapMiniView.Visible and not mapUI.Widgets.FlightMenu.Visible,'actual accepted map restores mini removes fallback');mapUI.MapMiniView.Hit.Activated:Fire();mapUI.ChartMenu.Object.Activated:Fire();local menuMap=mapUI.Body:FindFirstChild('Map',true);check(menuMap and menuMap.Selectable,'actual chart menu has chart route')
menuMap.Activated:Fire();check(mapUI.Model.Panel=='Map' and mapUI.MapChart~=nil,'actual compact More chart opens');mapUI.MapChart:ClearWaypoint();check(route==nil,'local clear removes waypoint');out.map_landscape={Size={640,360},Tree=serialize(mapUI.Screen)}
mapUI:open(nil,true);check(mapUI.MapMiniView.Visible and mapUI:isMapOpen(),'closing mobile chart restores eligible mini')
-- Native InputObject Position equals GuiObject.AbsolutePosition coordinate
-- space; a nonzero CoreGui inset must not bias centered thumb input.
local joystick=mapUI.Joysticks.LeftStick;local center=joystick.Object.AbsolutePosition+joystick.Object.AbsoluteSize*.5
local touch={UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(center.X,center.Y,0)}
joystick.Object.InputBegan:Fire(touch)
check(#axisEvents>=2 and axisEvents[#axisEvents-1].Value==0 and axisEvents[#axisEvents].Value==0,'touch exactly centered remains neutral with nonzero native inset')
touch.Position=touch.Position+Vector3.new(joystick.Object.AbsoluteSize.X*.38,joystick.Object.AbsoluteSize.X*.38,0);supportInput.InputChanged:Fire(touch)
check(math.abs(joystick.X^2+joystick.Y^2-1)<.00001 and joystick.X>0 and joystick.Y<0,'diagonal joystick normalized exactly')
supportInput.InputEnded:Fire(touch);check(axisEvents[#axisEvents-1].Value==0 and axisEvents[#axisEvents].Value==0,'actual joystick release neutral')
mode='Gamepad';supportInput.TouchEnabled=false;supportInput.GamepadEnabled=true;fixtureSize=Vector2.new(1280,720);world.CurrentCamera.ViewportSize=fixtureSize;mapUI.Input='Gamepad';mapUI:_layout();mapUI:_render();check(mapUI:open('Map',true) and gui.SelectedObject==mapUI.MapChart.Hit,'actual gamepad chart canvas focused')
chart=mapUI.MapChart;chart:MoveCursor(0,0);local startU=chart.Cursor.U
supportInput.InputBegan:Fire({KeyCode=Enum.KeyCode.DPadRight,UserInputType=Enum.UserInputType.Gamepad1},true);check(chart.Cursor.U>startU,'map gamepad D-pad moves actual cursor')
supportInput.InputBegan:Fire({KeyCode=Enum.KeyCode.ButtonB,UserInputType=Enum.UserInputType.Gamepad1},false);check(mapUI.Model.Panel==nil and mapUI.MapChart==nil and mapUI.MapMiniView.Visible and mapUI:isMapOpen(),'gamepad B closes full chart and restores automatic minimap')
mapUI:destroy();check(not page:FindFirstChild('TempestTideV12UI'),'map/joystick lifecycle teardown')
-- Actual retention GUI callbacks against real durable economy and an isolated
-- platform quote adapter. Mock offer IDs/prices below are TEST ONLY, not live.
;(function()
 mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;supportInput.GamepadEnabled=false;fixtureSize=Vector2.new(844,390);world.CurrentCamera.ViewportSize=fixtureSize
 local serverNow=1735772400;local serial=0;local db={Data={}};local docked=true;local moneyStatus='Unavailable'
 function db:GetAsync(key)return Profile.Copy(self.Data[key])end
 function db:UpdateAsync(key,fn)local next=fn(Profile.Copy(self.Data[key]));if next then self.Data[key]=Profile.Copy(next);return Profile.Copy(next)end end
 local store=FixtureStore.new({Backend=db,StoreName=FixtureStore.StoreName,Clock=function()return serverNow end,Token=function()serial+=1;return 'retention-fixture-'..serial end,JobId='fixture-retention',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local service=FixtureService.new({Store=store,Clock=function()return serverNow end,AuthorizeOwner=function()return docked end,IsDocked=function()return docked end,CanCapture=function()return not docked end,GetMoneyEntitlement=function()return moneyStatus end,GetMoneyStatus=function()return {Status=moneyStatus,CheckedAt=serverNow}end})
 local ok,ad=service:Admit(7);check(ok,'retention actual initial admission')
 local function state()return service:GetOwnerState(7)end
 local function act(a,payload)serial+=1;return service:ApplyOwner(7,{Generation=ad.Generation,Sequence=state().NextSequence,RequestId='retention-owner-'..serial,Action=a,Payload=payload or {}})end
 local ids={};docked=false;for i,sp in ipairs({'PEBBLEFIN','DARTFIN','PEBBLEFIN'})do local caught,r=service:SecureSpecimen(7,ad.Generation,'retention-caught-'..i,sp,'Small','GUPPY-01',1,'Perfect');check(caught,'actual three ordinary fish secured');ids[i]=r.SpecimenId end;docked=true;check(service:Unload(7,ad.Generation,'retention-banked'),'actual dock unload proofs')
 check(act('Exhibit',{SpecimenId=ids[1],TankId='TankStarterA'}).Ok,'actual first exhibit');check(act('Exhibit',{SpecimenId=ids[2],TankId='TankStarterB'}).Ok,'actual second exhibit');check(act('SkipTutorial').Ok,'actual earned skip after capture');local beforeReturn=state();check(service:Release(7,ad.Generation),'real release before offline accrual');serverNow+=7*3600;ok,ad=service:Admit(7);check(ok,'real return after seven hours');local returned=state();local away=returned.OfflineReturn;check(away.PlotId==ad.PlotId and away.Generation==ad.Generation and away.BaseCoinsEarned>0 and away.BaseCoinsEarned<=beforeReturn.Aquarium.CoinsPerMin*360 and returned.Coins==beforeReturn.Coins,'actual capped base return no wallet grant')
 local sent,routes,quotes,buy={},{},{},{};local shared={setInputEnabled=function()end,setContext=function()end,owner=function(req)table.insert(sent,req)end,guideStation=function(k)table.insert(routes,k);return true end,refreshPassQuote=function(key)table.insert(quotes,key);return true end,requestPass=function(key)table.insert(buy,key);return true end}
 local c=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions=shared});c:setSession('fixtureWorld');c:start();c:applyVehicle(flightState('Docked'));c:setContext({NearHarbor=true});c:applyProfile(returned)
 check(c.Notice and c.Notice.Offline and c.OfflineRegister.Object.Visible and string.find(c.Notice.Body,Model.exactCoins(away.BaseCoinsEarned),1,true),'actual offline welcome visible once: '..tostring(c.Notice and c.Notice.Body)..'/'..tostring(c.OfflineRegister.Object.Visible)..'/'..tostring(away.BaseCoinsEarned));out.retention_offline_return={Size={844,390},Tree=serialize(c.Screen)}
 c.OfflineRegister.Object.Activated:Fire();check(#routes==1 and routes[1]=='Register' and #sent==0 and c.Notice==nil,'register action is route only');c:applyProfile(state());check(c.Notice==nil and c.OfflinePending==nil,'duplicate actual owner snapshot no second offline welcome')
 c:setViewedPlot({PlotId=ad.PlotId,Generation=ad.Generation,OwnerUserId=7,Occupied=true});c:setContext({NearHarbor=true,OwnPlot=true,NearRegister=true});check(c:open('Quests',true),'actual optional quest panel')
 for _,kind in ipairs({'Daily','Weekly','Monthly','Archived'})do local tab=c.Body:FindFirstChild(kind,true);check(tab and tab.Selectable,'actual explicit tab '..kind);tab.Activated:Fire();check(c.QuestKind==kind or kind=='Daily','actual chosen tab '..kind);out['retention_'..string.lower(kind)]={Size={844,390},Tree=serialize(c.Screen)} end
 local function claim(kind,id)
  c.Body:FindFirstChild(kind,true).Activated:Fire();local tile=c.Body:FindFirstChild(id,true);local b=tile and tile:FindFirstChild('Claim');check(b and b.Selectable and b.Size.Y.Offset>=44,'actual ready claim target '..id);local n=#sent;b.Activated:Fire();local cmd=sent[#sent];check(#sent==n+1 and cmd.Action=='ClaimQuest' and cmd.Payload.Kind==kind and cmd.Payload.QuestId==id and cmd.Payload.PeriodKey~=nil,'actual exact claim callback '..id);local before=state().Aquarium.XP;local receipt=service:ApplyOwner(7,cmd);check(receipt.Ok and c:applyOwnerReceipt(receipt) and state().Aquarium.XP==before+receipt.Result.XPAwarded,'actual durable quest receipt '..id);check(not c:applyOwnerReceipt(receipt),'duplicate receipt cannot repeat feedback');return receipt.Result
 end
 check(claim('Monthly','MonthlyPortfolio2').XPAwarded==50,'actual monthly XP shown');local archived=claim('Archived','Daily:Banked3');check(archived.ClaimCount==1 and archived.XPAwarded==45,'actual archived task retained and claimed')
 c:open(nil,true);local pre=state();check(c:owner('CollectIncome',{}),'actual collection request');local request=sent[#sent];local failure=service:ApplyOwner(7,request);check(not failure.Ok and failure.Reason=='MoneyBenefitUnavailable' and state().Aquarium.UnclaimedCoins==pre.Aquarium.UnclaimedCoins,'unverified money outcome consumes nothing');check(c:applyOwnerReceipt(failure) and c.Model.Panel=='MoneyChoice','terminal unavailable shows explicit base/retry choice');out.retention_money_choice={Size={844,390},Tree=serialize(c.Screen)}
 local retry=c.Body:FindFirstChild('RetryBonus',true);local base=c.Body:FindFirstChild('BaseIfUnavailable',true);check(retry and retry.Selectable and base and base.Selectable and base.Size.Y.Offset>=44,'two explicit accessible choices');retry.Activated:Fire();local r2=sent[#sent];check(r2.Sequence==request.Sequence and r2.RequestId~=request.RequestId and r2.Payload.BaseOnly==nil,'retry rechecks without auto downgrade');failure=service:ApplyOwner(7,r2);check(c:applyOwnerReceipt(failure) and c.Model.Panel=='MoneyChoice','actual second unverified failure offers choice');c.Body:FindFirstChild('BaseIfUnavailable',true).Activated:Fire();local r3=sent[#sent];check(r3.Sequence==request.Sequence and r3.RequestId~=r2.RequestId and r3.Payload.BaseOnly==true,'explicit base-only exact request');local receipt=service:ApplyOwner(7,r3);check(receipt.Ok and receipt.Result.MoneyMultiplier==1 and receipt.Result.BaseOnlyConfirmed and receipt.Result.CoinsAwarded==pre.Aquarium.UnclaimedCoins and c:applyOwnerReceipt(receipt),'actual base-only receipt and no repeated collection')
 -- If verification recovers, explicit fallback still awards the actual benefit.
 check(c:owner('Sell',{SpecimenId=ids[3]}),'actual stored sale starts');failure=service:ApplyOwner(7,sent[#sent]);check(c:applyOwnerReceipt(failure) and c.Model.Panel=='MoneyChoice','sale failure also explicit');moneyStatus='Owned';c.Body:FindFirstChild('BaseIfUnavailable',true).Activated:Fire();receipt=service:ApplyOwner(7,sent[#sent]);check(receipt.Ok and receipt.Result.MoneyMultiplier==2 and receipt.Result.CoinsAwarded==receipt.Result.BaseCoinsAwarded*2 and c:applyOwnerReceipt(receipt),'actual restored entitlement never silently loses 2x')
 -- Platform-shaped isolated mock: no MarketplaceService, no real quote or ID.
 local function pass(rev,status,id,can,mult)return {SchemaVersion=1,WorldSessionId='fixtureWorld',OwnerUserId=7,PlotId=ad.PlotId,Generation=ad.Generation,Revision=rev,Offers={DoubleMoney={Key='DoubleMoney',Status=status,PassId=id,CanPrompt=can,Multiplier=mult}}}end
 c:open('More',true);check(c:applyPassState(pass(1,'Disabled',nil,false,1)) and not c.Body:FindFirstChild('Passes',true) and #buy==0 and #quotes==0,'default commerce has no entry or prompt')
 check(c:applyPassState(pass(2,'NotOwned',123456,true,1)),'isolated configured mock state');local passTab=c.Body:FindFirstChild('Passes',true);check(passTab and passTab.Selectable,'actual voluntary Passes tile');passTab.Activated:Fire();check(c.Model.Panel=='Passes' and #quotes==1 and quotes[1]=='DoubleMoney' and #buy==0,'opening reads quote only')
 local q={Key='DoubleMoney',WorldSessionId='fixtureWorld',OwnerUserId=7,PlotId=ad.PlotId,Generation=ad.Generation,PassId=123456,PriceInRobux=125,IsForSale=true,CheckedAt=serverNow};local bad=table.clone(q);bad.PlotId='Plot99';check(not c:applyPassQuote(bad) and not c.Body:FindFirstChild('BuyPass',true),'wrong-plot price ignored');check(c:applyPassQuote(q),'same scoped mock regional quote accepted');local b=c.Body:FindFirstChild('BuyPass',true);check(b and b.Selectable and b.Size.Y.Offset>=44 and c.Body:FindFirstChild('PassPrice',true).Text=='125 Robux','actual quote explicitly separate Robux');out.retention_pass_mock={Size={844,390},Tree=serialize(c.Screen)};b.Activated:Fire();check(#buy==1 and buy[1]=='DoubleMoney' and not c.Body:FindFirstChild('BuyPass',true).Selectable,'explicit purchase activation only once while pending');check(not c:requestPass('DoubleMoney') and #buy==1,'pending cannot double-prompt');c:setPassPending('DoubleMoney',false);check(c:applyPassState(pass(3,'Owned',123456,false,2)) and not c.Body:FindFirstChild('BuyPass',true).Selectable,'owned pass no prompt');out.retention_pass_owned_mock={Size={844,390},Tree=serialize(c.Screen)}
 c:setContext({OwnPlot=true,NearHarbor=false,NearRegister=true});check(c.Model.Panel==nil and not c.Model:hasPasses(),'away from actual harbor closes paid UI');c:destroy()
end)()
-- Actual native widgets drive the same deterministic server Skill state,
-- never a fabricated completion percentage. Server durable capture receipt
-- integration is separately exercised by test_v12_capture_challenge_durable.
;(function()
 local Skill=require('../../src/subcapture/CaptureSkillRules')
 local function closeEnough(a,b)return math.abs(a-b)<.00001 end
 for i,deviceCase in ipairs({{'Keyboard',1366,768},{'Touch',844,390},{'Touch',720,320},{'Touch',640,360},{'Gamepad',1280,720},{'Touch',390,844}})do
  local device,w,h=table.unpack(deviceCase);mode=device;supportInput.TouchEnabled=device=='Touch';supportInput.KeyboardEnabled=device=='Keyboard';supportInput.GamepadEnabled=device=='Gamepad';fixtureSize=Vector2.new(w,h);world.CurrentCamera.ViewportSize=fixtureSize;time=1800000000+i*100
  local vehicle=flightState('Capture');vehicle.ExpeditionId='skill-trip-'..i;vehicle.Revision=10;local id='attempt-'..i;local server=Skill.Begin('PEBBLEFIN',id,i*731,time);local sent,axis={},{}
  local function current(phase,reason)
   local p=table.clone(cap);p.SessionId=vehicle.ExpeditionId;p.ExpeditionId=vehicle.ExpeditionId;p.ServerTime=time;p.Phase=phase or 'CHALLENGE';p.Reason=reason;p.Challenge=if p.Phase=='CHALLENGE' then Skill.Snapshot(server,time) else nil;p.PodCount=0;p.PodCapacity=3;p.PodMassKg=0;p.PodMassCapacityKg=18;p.Result=nil;p.Saving=false;return p
  end
  local c=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true,HudScale=1.15},Actions={setInputEnabled=function()end,setContext=function()end,setHeldAxis=function(a,v,source)table.insert(axis,{Axis=a,V=v,Source=source})end,capture=function(action,payload)table.insert(sent,{Action=action,Payload=table.clone(payload)});if action=='ChallengeHold' then return payload.ChallengeId==server.Id and Skill.SetHeld(server,payload.Held,time)end;return true end}})
  c:setSession('fixtureWorld');c:start();c:applyVehicle(vehicle);local prof=ownerState(true);prof.Preferences.HudScale=1.15;prof.Preferences.ReducedMotion=true;c:applyProfile(prof)
  check(c:applyCapture(current('AIM')) and not c.Widgets.Challenge.Visible,'ordinary AIM no skill widget');check(c:applyCapture(current()) and c.Widgets.Challenge.Visible,'actual accepted skill widget '..device..w);check(c.Widgets.Status.Visible and c.Widgets.Pods.Visible and not c.Widgets.Region.Visible and not c.Widgets.Target.Visible and not c.CaptureCountdown.Visible and not c.Widgets.AimToggle.Visible and not c.Widgets.Weapon1.Visible and not c.Widgets.Ability.Visible and not c.Widgets.Reticle.Visible,'skill preserves survival and hides conflicting controls');check(c.ChallengeHint==nil and c.ChallengeTime==nil and c.ChallengeTimeLabel==nil and c.ChallengeProgressLabel.Text==tostring(math.min(99,math.floor(c.Model.Capture.Challenge.Progress01*100)))..'%' and not c.Widgets.More.Visible and not c.Widgets.FlightMenu.Visible and not c.Widgets.Wallet.Visible,'single accepted completion percent; no old heading/time bars/coins/menu during skill');check(c.Buttons.Primary.Object.Size.Y.Offset>=44 and c.Buttons.Secondary.Object.Size.Y.Offset>=44 and c.Buttons.Secondary.Text.Text=='CANCEL','actual 44px hold/cancel');if device=='Touch' and c.Layout.VoyageHud then check(c.Buttons.Primary.Object.Position.Y.Offset==c.Buttons.Secondary.Object.Position.Y.Offset and c.Buttons.Primary.Object.Size.Y.Offset==c.Buttons.Secondary.Object.Size.Y.Offset,'actual mobile skill actions exactly aligned');check(c.Layout.Challenge.H<=62 and c.ChallengeProgressLabel.TextSize>=14 and c.ChallengeProgressLabel.TextStrokeTransparency>=.15 and c.ChallengeProgressLabel.TextStrokeTransparency<=.35,'slim skill track and one readable gently contoured percentage')end;check(not c.Model:mapAvailable(),'no map challenge conflict')
  local n=#sent;c.Buttons.Primary.Object.Activated:Fire();check(#sent==n,'Activated alone is not a physical hold')
  local pointer={UserInputType=Enum.UserInputType.Touch};local other={UserInputType=Enum.UserInputType.Touch}
  local source=if device=='Gamepad' then 'PadR2' else 'Mouse1'
  if device=='Touch' then
   c.Buttons.Primary.Object.InputBegan:Fire(pointer);check(#sent==n+1 and sent[#sent].Payload.Held==true,'actual touch first hold');c.Buttons.Primary.Object.InputBegan:Fire(other);check(#sent==n+1,'second touch cannot repeat hold');supportInput.InputEnded:Fire(other);check(#sent==n+1 and c.ChallengeHold~=nil,'second touch cannot release first')
  else check(c:challengeIntent(true,source) and #sent==n+1,'actual physical input first hold');check(c:challengeIntent(true,source) and #sent==n+1,'repeat physical begin deduped')end
  check(sent[#sent].Payload.ChallengeId==id and sent[#sent].Action=='ChallengeHold' and c.Buttons.Primary.Text.Text=='RELEASE','exact token and hold presentation')
  local priorProgress=c.ChallengeProgress.Ratio;time+=.10;services.RunService.RenderStepped:Fire(.10);check(#sent==n+1 and closeEnough(c.ChallengeProgress.Ratio,priorProgress),'rate limit and no locally invented progress')
  time+=.04;services.RunService.RenderStepped:Fire(.04);check(#sent==n+2 and sent[#sent].Payload.Held==true,'bounded real hold refresh');check(closeEnough(c.ChallengeProgress.Ratio,priorProgress),'heartbeat itself cannot grant progress')
  Skill.Advance(server,time);local accepted=current();check(c:applyCapture(accepted) and closeEnough(c.ChallengeProgress.Ratio,accepted.Challenge.Progress01) and closeEnough(c.ChallengeMarker.Position.X.Scale,accepted.Challenge.Target01),'actual accepted server sample paints exact position/progress')
  if device=='Touch' then supportInput.InputEnded:Fire(pointer);check(#sent==n+3 and sent[#sent].Payload.Held==false and not c.ChallengeHold,'exact touch release');c.Buttons.Primary.Object.Activated:Fire();check(#sent==n+3,'release Activated cannot fire grab')
  else check(c:challengeIntent(false,source) and #sent==n+3 and sent[#sent].Payload.Held==false,'exact physical release')end
  -- Real accepted snapshots over two seconds give the offline preview
  -- actual moving marker/band and nonzero progress, rather than a staged
  -- filled bar. The same adapter sends the player's explicit hold intent.
  local practice='FixturePractice';for frame=1,20 do
   local sample=Skill.Snapshot(server,time);local want=sample.Target01>sample.BandCenter01+.035
   if want and not c.ChallengeHold then c:challengeIntent(true,practice)elseif not want and c.ChallengeHold then c:challengeIntent(false,practice)end
   time+=.10;services.RunService.RenderStepped:Fire(.10);Skill.Advance(server,time);check(c:applyCapture(current()),'actual feedback sample')
   if i==2 and frame%2==0 then out[string.format('skill_motion_%02d',frame/2)]={Size={w,h},Tree=serialize(c.Screen)}end
  end
  check(server.Progress>0 and closeEnough(c.ChallengeProgress.Ratio,server.Progress),'actual nonzero progress from trusted simulation')
  out['skill_challenge_'..device:lower()..'_'..w]={Size={w,h},Tree=serialize(c.Screen)}
  c:challengeIntent(false,practice)
  if device=='Touch' then local stick=c.Joysticks.RightStick.Object;local center=stick.AbsolutePosition+stick.AbsoluteSize*.5;local finger={UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(center.X+stick.AbsoluteSize.X*.25,center.Y,0)};stick.InputBegan:Fire(finger);check(axis[#axis-1] and axis[#axis-1].Axis=='Yaw' and axis[#axis-1].V>0,'challenge right stick actual steering, not aim');supportInput.InputEnded:Fire(finger)end
  check(c:challengeIntent(true,'FocusTest'),'fresh hold for release');local before=#sent;supportInput.WindowFocusReleased:Fire();check(#sent==before+1 and sent[#sent].Payload.Held==false and not c.ChallengeHold,'focus loss releases exact attempt once');time+=.2;services.RunService.RenderStepped:Fire(.2);check(#sent==before+1,'no heartbeat after focus loss')
  check(c:challengeIntent(true,'ModalTest'),'fresh hold after focus reacquire');before=#sent;c:open('More',true);check(not c.ChallengeHold and #sent==before+1 and sent[#sent].Payload.Held==false and not c.Widgets.Challenge.Visible,'modal releases and masks skill');c:open(nil,true);check(c.Widgets.Challenge.Visible and not c.ChallengeHold,'closing menu does not resume held')
  before=#sent;c.Buttons.Secondary.Object.Activated:Fire();check(#sent==before+1 and sent[#sent].Action=='Cancel' and next(sent[#sent].Payload)==nil,'actual deliberate cancel exact request')
  -- Timeout from actual trusted skill clock. Old sample cannot resurrect.
  local late=time+server.Profile.Duration+1;time=late;check(Skill.Advance(server,time)=='SkillFailed','unplayed actual skill deadline fails');local expired=current('MISSED','SkillFailed');check(c:applyCapture(expired) and c.Notice.Title=='GOT AWAY' and not c.Widgets.Challenge.Visible and not c.ChallengeHold,'terminal server miss clears and reports');local stale=current();stale.ServerTime+=.1;stale.Challenge.ServerTime=stale.ServerTime;check(not c:applyCapture(stale),'retired challenge cannot reopen')
  if i==1 then
   -- Actual Skill success is only stabilization, never a reward. Trusted
   -- test feedback alternates hold based on actual marker and band.
   time+=.2;server=Skill.Begin('PEBBLEFIN','next-attempt',19,time);vehicle.Revision+=1;c:applyVehicle(vehicle);check(c:applyCapture(current()),'new distinct attempt');local outcome=nil
   while not outcome and time<server.EndsAt do local q=Skill.Snapshot(server,time);local wanted=q.Target01>q.BandCenter01;Skill.SetHeld(server,wanted,time);time+=.05;outcome=Skill.Advance(server,time)end
   check(outcome=='Complete','actual server skill can stabilize');check(c:applyCapture(current('RETRIEVING')) and c.Notice.Title=='STABILIZED' and c.Notice.Kind=='info' and c.Notice.Icon==nil and next(c.SeenResults)==nil and not c.Widgets.Challenge.Visible,'accepted winning skill only retract cue, no durable result');out.skill_stabilized={Size={w,h},Tree=serialize(c.Screen)}
  end
  c:destroy()
 end
end)()
-- Actual earned bait proof + production Capture/Encounter deployment, not
-- invented client unlocks, coordinates, cost, cooldown or success receipts.
;(function()
 local Encounter=require('../../src/subcapture/CreatureEncounterService');local CaptureService=require('../../src/subcapture/SubCaptureService')
 local function setup(seedAll)
  local db={Data={},Writes=0};local serial=0
  function db:GetAsync(key)return Profile.Copy(self.Data[key])end
  function db:UpdateAsync(key,fn)local next=fn(Profile.Copy(self.Data[key]));if next then self.Data[key]=Profile.Copy(next);self.Writes+=1;return Profile.Copy(next)end end
  if seedAll then
   -- Explicit fixture pre-owned frames; every specimen still passes the
   -- real capture/unload rules to earn recipe proof, no forged unlock booleans.
   local p=Profile.New(7,math.floor(time)-60,{Version=1,Status='Complete'});p.Tier=3;p.ResearchStars=18
   p.OwnedFrames['MANTA-02']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../../src/aquarium/GearCatalog').GrantFrame(p,'MANTA-02'))
   p.OwnedFrames['TORTOISE-03']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../../src/aquarium/GearCatalog').GrantFrame(p,'TORTOISE-03'))
   for i,id in ipairs(CreatureCatalog.Order)do local f=if Catalog.Species[id].Water=='Saltwater' then 'MANTA-02' else 'TORTOISE-03';check(Rules.ApplyOwner(p,'SelectFrame',{FrameId=f},math.floor(time)-55+i*2),'fixture owned compatible frame');local trip='bait-seed:7:2:trip:'..i;check(Rules.SecureSpecimen(p,id,'Small',f,1,'Secure',math.floor(time)-54+i*2,nil,trip),'actual seed capture');check(Rules.Unload(p,math.floor(time)-53+i*2,trip),'actual seed banked species')end
   check(Rules.ApplyOwner(p,'SelectFrame',{FrameId='GUPPY-01'},math.floor(time)-20) and Profile.Validate(p,7),'valid all-earned seed profile');db.Data['User_7']={Data=p}
  end
  local store=FixtureStore.new({Backend=db,StoreName=FixtureStore.StoreName,Clock=function()return math.floor(time)end,Token=function()serial+=1;return 'bait-ui-fixture-'..serial end,JobId='fixture-bait',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
  local actor=flightState('Docked');actor.VehicleId='fixtureWorld:7:2';actor.ExpeditionId='fixtureWorld:7:2:trip:1';actor.Revision=10;local zone=WorldConfig.Zones[1];local z=zone.ReferencePosition;actor.Pose=CFrame.new(Vector3.new(z.X,z.Y,z.Z));actor.Position=actor.Pose.Position;actor.RegionId=assert(WorldConfig.RegionAt(actor.Position)).Id;actor.WaterType=zone.WaterType;actor.Velocity=Vector3.zero;actor.SearchLightBright=false
  local aquarium=FixtureService.new({Store=store,Clock=function()return math.floor(time)end,AuthorizeOwner=function()return actor.Phase=='Docked'end,IsDocked=function()return actor.Phase=='Docked'end,CanCapture=function()return actor.Phase=='Capture'end,VerifyExpedition=function(_,_,exp)return exp==actor.ExpeditionId end})
  local ok,ad=aquarium:Admit(7);check(ok,'actual accepted owner for bait');local enc=Encounter.new({Now=function()return time end,WorldId='fixtureWorld',ClearPath=function()return true end})
  enc:ConfigureWorld(WorldConfig)
  local server=CaptureService.new({Now=function()return time end,Vehicle={GetState=function(_,uid)return uid==7 and actor or nil end,GetPlotGeneration=function()return ad.Generation end},Aquarium=aquarium,Encounter=enc,ClearPath=function()return true end});local commands={};local seq=0
  local function accepted()enc:SetActors({actor});return server:Snapshot(7)end
  local function phase(next,trip)
   actor=table.clone(actor);actor.Phase=next;actor.Revision+=1;if trip then actor.ExpeditionId='fixtureWorld:7:2:trip:'..trip end;enc:SetActors({actor});return actor
  end
  local function location(p)actor=table.clone(actor);actor.Pose=CFrame.new(p);actor.Position=p;local r=assert(WorldConfig.RegionAt(p));actor.RegionId=r.Id;actor.WaterType=r.WaterType;actor.Revision+=1;enc:SetActors({actor});return actor end
  local reducer=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={setInputEnabled=function()end,setContext=function()end,capture=function(action,extra)seq+=1;local req={Action=action,SessionId=actor.ExpeditionId,Sequence=seq};for k,val in pairs(extra)do req[k]=val end;local granted,why=server:Handle(7,req);table.insert(commands,{Request=req,Ok=granted,Reason=why});return true,seq end}})
  reducer:setSession('fixtureWorld');reducer:start();reducer:applyVehicle(phase('Flight'));reducer:applyProfile(aquarium:GetOwnerState(7));reducer:applyCapture(accepted())
  return reducer,aquarium,ad,commands,accepted,phase,location,db,zone,enc
 end
 local function openBait(c)c:open('More',true);local tile=c.Body:FindFirstChild('Bait',true);check(tile and tile.Selectable,'actual optional More bait tile');tile.Activated:Fire();check(c.Model.Panel=='Bait','explicit opens exact chooser')end
 mode='Touch';supportInput.TouchEnabled=true;supportInput.KeyboardEnabled=false;supportInput.GamepadEnabled=false;fixtureSize=Vector2.new(844,390);world.CurrentCamera.ViewportSize=fixtureSize;time=1800002000
 local c,a,ad,cmds,snap,phase,loc,db,zone=setup(false);local before=a:GetOwnerState(7);local writes=db.Writes;openBait(c);check(c.Body:FindFirstChild('BaitRecipe_PEBBLEFIN',true) and not c.Body:FindFirstChild('BaitRecipe_DARTFIN',true)and not c.Body:FindFirstChild('BaitRecipe_MIREMAW',true),'actual new owner only unlocked starter recipe')
 local deploy=c.Body:FindFirstChild('DeployLure',true);check(deploy.Selectable and deploy.Size.Y.Offset>=44,'safe actual deploy action');out.bait_starter_phone={Size={844,390},Tree=serialize(c.Screen)};local center=Vector3.new(zone.ReferencePosition.X,zone.ReferencePosition.Y,zone.ReferencePosition.Z)
 -- Actual wrong-habitat server rejection from a current carrier beyond the zone.
 local wrong=Vector3.new(235,-12,-60);check(WorldConfig.RegionAt(wrong)~=nil and WorldConfig.ZoneAt(wrong)==nil,'actual navigable apron outside matching habitat');c:applyVehicle(loc(wrong));c:applyCapture(snap());deploy=c.Body:FindFirstChild('DeployLure',true);deploy.Activated:Fire();check(#cmds==1 and cmds[1].Request.Action=='DeployLure' and cmds[1].Request.SpeciesId=='PEBBLEFIN' and cmds[1].Reason=='LureHabitat' and c.LurePending,'actual wrong habitat request, no local success');check(not c.Body:FindFirstChild('DeployLure',true).Selectable and not c:deployLure('PEBBLEFIN'),'one outstanding request only')
 local err=snap();err.LastRequestError=cmds[1].Reason;err.LastRequestErrorSequence=cmds[1].Request.Sequence+1;check(c:applyCapture(err) and c.LurePending~=nil,'unrelated rejected sequence cannot clear pending');err.LastRequestErrorSequence=cmds[1].Request.Sequence;check(c:applyCapture(err) and not c.LurePending and c.Model.Panel=='Bait' and c.Body:FindFirstChild('BaitEffect',true).Text=='Move to the matching fish habitat.','actual correlated denial and truthful retry text');check(db.Writes==writes,'rejection no persistence')
 c:applyVehicle(loc(center));c:applyCapture(snap());c.Body:FindFirstChild('DeployLure',true).Activated:Fire();check(#cmds==2 and cmds[2].Ok and c.LurePending and c.Model.Panel=='Bait' and not c.Model:lureState(time).Active,'dispatch not active before accepted state');local actual=snap();check(actual.Lure and actual.Lure.SpeciesId=='PEBBLEFIN' and actual.LureReadyAt>actual.Lure.EndsAt,'actual server active descriptor and cooldown');check(c:applyCapture(actual) and c.Model.Panel==nil and not c.LurePending and c.Notice.Title=='BAIT DEPLOYED' and c.Notice.Kind=='info','only accepted deployment yields ordinary cue');check(a:GetOwnerState(7).Coins==before.Coins and a:GetOwnerState(7).PodCount==before.PodCount and db.Writes==writes,'no spend/reward/pod mutation');out.bait_deployed_phone={Size={844,390},Tree=serialize(c.Screen)}
 -- Reopen shows actual active/cooling states, no repeat purchase/refill.
 time+=1;openBait(c);check(c.Body:FindFirstChild('BaitStatus',true).Text:find('ACTIVE') and not c.Body:FindFirstChild('DeployLure',true).Selectable,'active display only accepted');out.bait_active_phone={Size={844,390},Tree=serialize(c.Screen)};time=actual.Lure.EndsAt+.05;c:applyCapture(snap());check(c.Body:FindFirstChild('BaitStatus',true).Text:find('READY IN') and not c.Body:FindFirstChild('DeployLure',true).Selectable,'actual expiry not ready until full cooldown');out.bait_cooling_phone={Size={844,390},Tree=serialize(c.Screen)}
 time=actual.LureReadyAt+.05;c:applyCapture(snap());check(c.Body:FindFirstChild('DeployLure',true).Selectable,'actual cooldown complete');c:open(nil);c:applyVehicle(phase('Capture'));check(not c:open('Bait') and not c.Model:lureState(time),'actual capture phase no bait')
 local caught,fish=a:SecureSpecimen(7,ad.Generation,'ui-bait-captured','DARTFIN','Small','GUPPY-01',1,'Secure',nil,'fixtureWorld:7:2:trip:1');check(caught and not a:GetBaitUnlocks(7,ad.Generation).Recipes.DARTFIN,'actual sealed pod cannot unlock recipe');c:applyVehicle(phase('Docked'));check(a:Unload(7,ad.Generation,'ui-bait-banked','fixtureWorld:7:2:trip:1'),'actual normal return banked fish');c:applyVehicle(phase('Flight',2));c:applyProfile(a:GetOwnerState(7));c:applyCapture(snap());openBait(c);check(c.Body:FindFirstChild('BaitRecipe_DARTFIN',true) and a:GetBaitUnlocks(7,ad.Generation).Recipes.DARTFIN,'actual banked proof unlock adds real recipe');c.Body:FindFirstChild('BaitRecipe_DARTFIN',true).Activated:Fire();check(c.LureSelected=='DARTFIN' and #cmds==2,'selection alone no deploy');out.bait_two_recipes_phone={Size={844,390},Tree=serialize(c.Screen)}
 c:applyVehicle(phase('Capture'));check(c.Model.Panel==nil and not c:deployLure('DARTFIN'),'capture closes current chooser');c:destroy()
 -- All six genuinely banked via rules, three actual landscape/UI input sizes.
 for i,d in ipairs({{'Touch',720,320},{'Touch',640,360},{'Gamepad',1280,720},{'Keyboard',1366,768}})do
  mode=d[1];supportInput.TouchEnabled=mode=='Touch';supportInput.GamepadEnabled=mode=='Gamepad';supportInput.KeyboardEnabled=mode=='Keyboard';fixtureSize=Vector2.new(d[2],d[3]);world.CurrentCamera.ViewportSize=fixtureSize;time+=100
  local cc,aa,admission,requests=setup(true);openBait(cc);for _,speciesId in ipairs(CreatureCatalog.Order)do local b=cc.Body:FindFirstChild('BaitRecipe_'..speciesId,true);check(b and b.Selectable and b.Size.Y.Offset>=44,'all real earned recipe touch target '..speciesId)end
  check(cc.Body:FindFirstChild('BaitUnlockCount',true).Text:find('6/6')and not cc.Body:FindFirstChild('BaitRecipe_MIREMAW',true),'only six ordinary recipes');cc.Body:FindFirstChild('BaitRecipe_GLOWGILL',true).Activated:Fire();check(not cc.Body:FindFirstChild('DeployLure',true).Selectable and cc.Body:FindFirstChild('BaitStatus',true).Text=='WRONG WATER' and #requests==0,'actual water mismatch disabled, no rejected mutation needed');cc.Body:FindFirstChild('BaitRecipe_DARTFIN',true).Activated:Fire();check(cc.Body:FindFirstChild('DeployLure',true).Selectable and #requests==0,'actual compatible selected recipe');out['bait_all_'..mode:lower()..'_'..d[2]]={Size={d[2],d[3]},Tree=serialize(cc.Screen)};cc:destroy()
 end
end)()
print('Actual GUI callback protocol checks: '..count);tested:destroy()
-- Performance acceptance on genuine maximum-capacity banked profiles, not a
-- synthetic 1000-row view grant. Run the actual production controller and
-- 60Hz RenderStepped with accepted 10Hz vehicle/capture snapshots for 5s.
-- Counts are engine-shaped Luau operation proxies, not native Roblox FPS.
;(function()
 local base=1800000000;local p=Profile.New(7,base);p.Generation=1;p.PlotId='Plot01'
 for i=1,1000 do
  local trip='renderBudget:7:2:trip:'..i
  local ok=Rules.SecureSpecimen(p,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',base+i*2,nil,trip)
  assert(ok and Rules.Unload(p,base+i*2+1,trip),'actual capture and bank '..i)
 end
 assert(Rules.ApplyOwner(p,'SkipTutorial',{},base+2002));assert(Profile.Validate(p,7))
 local full=Rules.View(p,base+2005);full.PlotId='Plot01';full.Generation=1
 local n=0;for _,row in pairs(full.Specimens)do assert(row.Location=='Stored');n+=1 end;check(n==1000 and full.PodCount==0,'actual full banked profile')
 local originalRender=Controller._render;local originalSpecimens=Model.specimens
 Controller._render=function(self,...)if methods.PerfMeter then methods.PerfMeter.Renders+=1 end;return originalRender(self,...)end
 Model.specimens=function(...)local rows=originalSpecimens(...);if methods.PerfMeter then methods.PerfMeter.SortedRows+=#rows end;return rows end
 local function meter()return {VisibilityChanges=0,HudVisits=0,SortedRows=0,Navigation=0,Renders=0}end
 local function visibleTree(o)
  if o.Visible==false or o.Enabled==false then return nil end
  local t={};for k,v in pairs(o)do if k~='Children'then t[k]=v end end;t.Children={}
  for _,c in ipairs(o.Children or {})do local q=visibleTree(c);if q then table.insert(t.Children,q)end end;return t
 end
 local function same(a,b)
  if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end
  for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
 end
 for _,cc in ipairs({{'desktop Flight','Keyboard',1366,768,'Flight'},{'mobile Flight','Touch',844,390,'Flight'},{'mobile AIM','Touch',844,390,'Capture'},{'mobile Garage','Touch',844,390,'Docked','Hangar'},{'desktop active chart','Keyboard',1366,768,'Flight','Map'}})do
  local name,phase,panel=cc[1],cc[5],cc[6];mode=cc[2];supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=false;fixtureSize=Vector2.new(cc[3],cc[4]);world.CurrentCamera.ViewportSize=fixtureSize;time=1800005000
  local ui;local v=flightState(phase);v.VehicleId='fixtureWorld:7:2';v.ExpeditionId=if phase=='Docked'then nil else v.VehicleId..':trip:1';v.Revision=20;v.InputEpoch=1;v.Position=Vector3.new(270,-18,80);v.DockPosition=Vector3.new(185,-10,-48);v.Pose=CFrame.lookAt(v.Position,v.Position+Vector3.new(1,0,0));v.CanBoard=phase=='Docked'
  local targeted={Id='budgetFish',CanCatchNow=true,SpeciesId='PEBBLEFIN',Name='Pebblefin',Rarity='Common',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1}
  local cap={ActionScope={OwnerUserId=v.OwnerUserId,WorldSessionId=v.WorldSessionId,VehicleId=v.VehicleId,Generation=v.Generation,ExpeditionId=v.ExpeditionId,FrameId=v.FrameId},SensorAvailable=phase=='Flight',ManualTargetVisible=false,SessionId=v.ExpeditionId,ExpeditionId=v.ExpeditionId,ServerTime=time,Phase=if phase=='Capture'then 'AIM'else 'IDLE',Target=if phase=='Capture'then targeted else nil,CanEnter=false,Creatures=if phase=='Capture'then {targeted}else {},PodCount=0,PodCapacity=3,PodMassKg=0,PodMassCapacityKg=18,SonarReadyAt=time-1,CaptureEnabled=phase=='Capture',WindowActive=false}
  local route=if panel=='Map'then assert(Navigation.New(v,Vector3.new(350,-15,140),'Budget waypoint'))else nil
  local active=panel=='Map';local eventAt=time
  ui=Controller.new({Player=player,World=world,WorldConfig=WorldConfig,Catalog=Catalog,Frames=Config.Frames,Abilities=Config.Abilities,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,openMerchant=function()return true end,owner=function()end,visit=function()end,requestPlots=function()end,getNavigationState=function()
   if methods.PerfMeter then methods.PerfMeter.Navigation+=1 end;local s=ui and ui.Model.Vehicle;if not s then return nil end;local data=Navigation.NavigationState(s,route and Navigation.Resolve(route,s)or nil)
   if data then data.Now=time;data.OwnPlotId='Plot01';data.OwnerUserId=7;if active then data.SurveySites={{Id='SaltwaterSurvey',Position=WorldConfig.SaltSurveyPoint,Available=true},{Id='DeepGrottoSurvey',Position=WorldConfig.DeepSurveyPoint,Completed=true}};local region=assert(WorldConfig.RegionAt(v.Position));data.WorldEvent={WorldSessionId='fixtureWorld',EventId='budget-event',RegionId=region.Id,Kind='Stormfront',Phase='Active',Center=v.Position,Radius=45,WarningAt=eventAt-5,StartsAt=eventAt-2,EndsAt=eventAt+12}end end;return data
  end}})
  ui:start();ui:setSession('fixtureWorld');assert(ui:applyVehicle(v) and ui:applyProfile(full));if phase~='Docked'then assert(ui:applyCapture(cap))else ui:setContext({NearHarbor=true,NearDock=true})end
  if panel=='Hangar'then ui:setContext({NearHarbor=true,NearMerchantId='FrameDealer'});assert(ui:requestMerchant('FrameDealer'));assert(ui:applyMerchantState({WorldSessionId='fixtureWorld',OwnerUserId=7,Generation=1,PlotId='Plot01',Revision=1,Accepted=true,ActiveMerchantId='FrameDealer',NearMerchantId='FrameDealer',MerchantExpiresAt=time+90}));assert(ui.Model.Panel=='Hangar')elseif panel=='Map'then assert(ui:open('Map',true))end
  ui:_render();local before=visibleTree(serialize(ui.Screen));methods.PerfMeter=meter()
  for i=1,300 do time+=1/60;if i%6==0 then v=table.clone(v);v.Revision+=1;assert(ui:applyVehicle(v));if phase~='Docked'then cap=table.clone(cap);cap.ServerTime=time;assert(ui:applyCapture(cap))end end;services.RunService.RenderStepped:Fire(1/60)end
  local m=methods.PerfMeter;methods.PerfMeter=nil
  check(m.VisibilityChanges==0,name..' no redundant visibility transitions: '..m.VisibilityChanges);check(m.HudVisits==0,name..' no full HUD walk');check(m.SortedRows==0,name..' no full collection sort');check(m.Navigation<=m.Renders and (panel~='Hangar'or m.Navigation==0),name..' at most one nav lookup; hidden Garage none');check(same(before,visibleTree(serialize(ui.Screen))),name..' exact steady visible tree')
  print('UI render budget: '..name..' renders='..m.Renders..' visibility='..m.VisibilityChanges..' HUD walks='..m.HudVisits..' sorted rows='..m.SortedRows..' nav='..m.Navigation)
  if panel=='Map'then
   local chart=ui.MapChart;check(chart.SurveyGui.SaltwaterSurvey.Object.Visible and chart.SurveyGui.DeepGrottoSurvey.Object.Visible and chart.EventBadge.Visible and chart.Paths[1].Visible,'active accepted survey, event, route still shown')
   active=false;route=nil;ui:_render();check(not chart.SurveyGui.SaltwaterSurvey.Object.Visible and not chart.SurveyGui.DeepGrottoSurvey.Object.Visible and not chart.EventBadge.Visible and not chart.Paths[1].Visible,'revoked survey, event, route clear immediately')
  elseif name=='desktop Flight'then
   check(ui.MapMiniView~=nil and ui.MapMiniView.Visible,'actual automatic desktop minimap allocated once');ui:_render();ui.Settings.HighContrast=true;ui.Settings.HudScale=1.15;ui:_applyComfort();check(ui.MapMiniView.Object.BackgroundTransparency==0 and ui.HullNumber.TextSize>=12,'comfort updates new map and readable text immediately');ui.Settings.HighContrast=false;ui.Settings.HudScale=1;ui:_applyComfort();check(math.abs(ui.MapMiniView.Object.BackgroundTransparency-.03)<1e-6 and ui.HullNumber.TextSize>=12,'comfort reverts actual map and type');check(ui:toggleMap() and ui.Model.Panel=='Map','M opens full chart');check(ui:toggleMap() and ui.MapMiniView.Visible,'M closes chart restores automatic minimap')
  end
  ui:destroy()
 end
 Controller._render=originalRender;Model.specimens=originalSpecimens
end)()

-- The source-only candidate never generates preview media under assets/.
-- Run from the repository root; optional directory is explicit caller scratch.
local process=require('@lune/process')
local outputDir=process.env.TT_UI_FIXTURE_DIR
if type(outputDir)~='string'or outputDir==''then outputDir='_tmp_ui_preview'end
if not fs.isDir(outputDir)then fs.writeDir(outputDir)end
fs.writeFile(outputDir..'/widget_fixture.json',serde.encode('json',out))
print('Production GUI modules instantiated and serialized: '..tostring((function()local n=0;for _ in pairs(out)do n+=1 end;return n end)())..' headless view fixtures')
