-- Executable headless UI fixture: runs the production screen controller, theme,
-- reducer and view modules against a small Roblox GUI/service double. Exports
-- actual instantiated widget tree/styles. Not a Roblox Studio renderer.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local NativeRequire=require
local Layout=require('../../src/overhaul_ui/OverhaulUILayout');local Model=require('../../src/overhaul_ui/OverhaulUIModel')
local Catalog=require('../../src/aquarium/AquariumCatalog');local Profile=require('../../src/aquarium/AquariumProfile');local Rules=require('../../src/aquarium/AquariumRules')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local cf=assert(loadstring(fs.readFile("src/submarine/SubmarineConfig.luau")));setfenv(cf,setmetatable({Vector3=Vector3},{__index=getfenv()}));local Config=cf()
local function signal()local s={Functions={}};function s:Connect(fn)table.insert(self.Functions,fn);return {Disconnect=function()end}end;return s end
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
 if key=='AbsoluteSize' then return fixtureSize end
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
local mode='Keyboard';function supportInput:GetLastInputType()return if mode=='Touch' then Enum.UserInputType.Touch elseif mode=='Gamepad' then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard end
local gui={SelectedObject=nil};function gui:GetGuiInset()return Vector2.new(4,36),Vector2.new(4,12)end
local world={CurrentCamera={ViewportSize=fixtureSize}};function world:GetServerTimeNow()return 1000 end
local services={Players={LocalPlayer=player},UserInputService=supportInput,RunService={RenderStepped=signal()},GuiService=gui,HttpService={GenerateGUID=function()random+=1;return 'fixture-'..random end},TweenService={Create=function()return {Play=function()end}end}}
local game={};function game:GetService(k)return assert(services[k],k)end
local mods={OverhaulUILayout=Layout,OverhaulUIModel=Model}
local parent={};for _,key in ipairs({'OverhaulUILayout','OverhaulUIModel','OverhaulUITheme','OverhaulUIViews','OverhaulUIController'})do parent[key]=key end
local function localRequire(key)
 if mods[key] then return mods[key]end
 local code=fs.readFile('src/overhaul_ui/'..key..'.luau');local chunk=assert(loadstring(code,key));local env={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,CFrame=CFrame,TweenInfo=rb.TweenInfo}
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
 local p=Profile.New(7,500);p.Generation=1;p.PlotId='Plot01';if not fresh then p.Coins=475;local ok,r=Rules.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',545);assert(ok);assert(Rules.Unload(p,546));assert(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},547))end;local out=Rules.View(p,1000);out.Generation=1;out.PlotId='Plot01';return out
end
local function flightState(phase)
 return {OwnerUserId=7,WorldSessionId='fixtureWorld',Generation=2,VehicleId='fixtureSub',Revision=2,Phase=phase,FrameId='GUPPY-01',RegionId='Sunlit Shelf',WaterType='Freshwater',DepthMeters=18,Hull=92,HullMax=100,Shield=34,ShieldMax=50,CanBoard=phase=='Docked',CanDock=false,AutoStabilise=false}
end
local target={Id='fishA',SpeciesId='PEBBLEFIN',Name='Pebblefin',Rarity='Common',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1}
local specs={{Name='desktop_exploration',Size={1366,768},Mode='Keyboard',Phase='Flight'}, {Name='phone_capture',Size={390,844},Mode='Touch',Phase='Capture'}, {Name='landscape_capture',Size={844,390},Mode='Touch',Phase='Capture'}, {Name='aquarium_register',Size={1280,720},Mode='Keyboard',Phase='Docked',Plot=true},{Name='phone_aquarium',Size={390,844},Mode='Touch',Phase='Docked',Plot=true},{Name='hangar_desktop',Size={1366,768},Mode='Keyboard',Phase='Docked',Panel='Hangar'},{Name='aquarium_build_phone',Size={390,844},Mode='Touch',Phase='Docked',Plot=true,Panel='Build'},{Name='neighbor_visit',Size={1280,720},Mode='Keyboard',Phase='Docked',Visit=true,Panel='Visit'}}
local out={}
for _,f in ipairs(specs)do
 fixtureSize=Vector2.new(f.Size[1],f.Size[2]);world.CurrentCamera.ViewportSize=fixtureSize;mode=f.Mode;supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad'
 local ui=Controller.new({Player=player,World=world,Catalog=Catalog,Frames=Config.Frames,Settings={ReducedMotion=true},Actions={invoke=function()end,setInputEnabled=function()end,setHeldAxis=function()end,setContext=function()end,capture=function()end,aimDelta=function()end,owner=function()end,visit=function()end,requestPlots=function()end}})
 ui:start();ui:setSession('fixtureWorld');assert(ui:applyVehicle(flightState(f.Phase)));assert(ui:applyProfile(ownerState(f.Phase~="Docked")))
 if f.Phase=='Flight' or f.Phase=='Capture' then assert(ui:applyCapture({SessionId='fixtureWorld:2:fixtureSub',ServerTime=1000,Phase=if f.Phase=='Capture' then 'AIM' else 'IDLE',Target=if f.Phase=='Capture' then target else nil,SelectedTarget=target,CanEnter=true,Creatures={target},PodCount=0,PodCapacity=3,SonarReadyAt=990,CaptureEnabled=f.Phase=='Capture'}))end
 if f.Plot then ui:setViewedPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true,Name='My aquarium'});ui:setContext({NearRegister=true,NearBuild=true,NearForge=true,NearDock=true})end
 if f.Visit then ui:setViewedPlot({PlotId='Plot02',OwnerUserId=8,Generation=3,Occupied=true,Name='Coral Garden',Tanks={TankStarterA={RoomId='StarterHall',WaterType='Freshwater',SizeClass='Small',Specimen={SpeciesId='PEBBLEFIN',SizeClass='Standard',Featured=true,Count=1}}}})end
 if f.Panel then ui:open(f.Panel)end
 out[f.Name]={Size=f.Size,Tree=serialize(ui.Screen)};ui:destroy()
end
fs.writeFile('assets/previews/overhaul_ui/widget_fixture.json',serde.encode('json',out))
print('Production GUI modules instantiated and serialized: '..tostring(#specs)..' headless view fixtures')
