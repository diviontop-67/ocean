--!nonstrict
-- Actual granular contractor build view and original Theme/Art. Explicit
-- native-shaped GUI signals for sources, not a Studio runtime claim.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local NumberSequence,NumberSequenceKeypoint=rb.NumberSequence,rb.NumberSequenceKeypoint
local Profile=require('../src/aquarium/AquariumProfile');local Domain=require('../src/aquarium/AquariumConstructionDomain');local Rules=require('../src/aquarium/AquariumRules');local Native=require('../src/aquarium/AquariumConstructionNativeRuntime')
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
local function serviceNode(name)local a={};function a:WaitForChild(k)if k=='CreatureCatalog'or k=='MerchantCatalog' then return k end;return serviceNode(k)end;return a end
local services={ReplicatedStorage=serviceNode('ReplicatedStorage'),Players={LocalPlayer=player},UserInputService=supportInput,RunService={RenderStepped=signal()},GuiService=gui,HttpService={GenerateGUID=function()random+=1;return 'fixture-'..random end},TweenService={Create=function()return {Play=function()end}end}}
local game={};function game:GetService(k)return assert(services[k],k)end
local mods={};local parent=setmetatable({}, {__index=function(_,key)return key end})
local function localRequire(key)
 if key=='MerchantCatalog'then return require('../src/aquarium/MerchantCatalog')end
 if key=='CreatureCatalog'then return require('../src/subcapture/CreatureCatalog')end
 if key=='OverhaulUIModel'then return require('../src/overhaul_ui/OverhaulUIModel')end
 if mods[key]then return mods[key]end
 local chunk=assert(loadstring(fs.readFile('src/overhaul_ui/'..key..'.luau'),key))
 local env:any={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,NumberSequence=NumberSequence,NumberSequenceKeypoint=NumberSequenceKeypoint,CFrame=CFrame,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end}}
 setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local mod=chunk();mods[key]=mod;return mod
end

local T=localRequire('OverhaulUITheme');local V=localRequire('OverhaulUIViews');local U=localRequire('OverhaulUIModel')
local n=0;local function check(v,msg)n+=1;assert(v,msg or 'check '..n)end
local function eq(a,b,msg)check(a==b,(msg or '')..' got '..tostring(a)..' expected '..tostring(b))end
local d=Domain.new({PricingApprovalSHA256=Domain.SourceSHA256})
local profile=Profile.New(7,time,nil,d)
local owner=Rules.View(profile,time,d);owner.Generation=1;owner.PlotId='Plot01';owner.Aquarium.ConstructionView.NativeReady=true
local row=owner.Aquarium.ConstructionView.Next[1];check(#owner.Aquarium.ConstructionView.Next>1)
local other=owner.Aquarium.ConstructionView.Next[2]
local model=U.new(7);check(model:setSession('session'));check(model:profile(owner));check(model:vehicle({OwnerUserId=7,WorldSessionId='session',Generation=1,Revision=1,Phase='Docked'}))
check(model:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Revision=0,Occupied=true}))
model:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'})
check(model:merchantState({OwnerUserId=7,WorldSessionId='session',Generation=1,PlotId='Plot01',Revision=1,ActiveMerchantId='AquariumContractor',NearMerchantId='AquariumContractor',MerchantExpiresAt=time+10},time))
check(model:canOwnerAction('BuyConstructionPiece',{PieceId=row.PieceId}));check(not model:canOwnerAction('BuyConstructionPiece',{PieceId=row.PieceId,Cost=1}));check(not model:canOwnerAction('BuyConstructionPiece',{PieceId='unknown'}))
check(not model:canOwnerAction('BuyConstructionPiece',{PieceId=row.PieceId,WaterType='Saltwater'}));check(not model:canOwnerAction('BuyRoom',{RoomId='ReefWing'}));check(not model:canOwnerAction('BuyTank',{TankId='TankStarterC'}))
local calls={};local redraws=0;local fakePreview=instance('Model');instance('Part').Parent=fakePreview
-- Only this UI fixture uses a simple detached primitive in place of an
-- imported piece. Never enters the real server/native receipt boundary.
local previewAvailable=false
local s={Model=model,Catalog=require('../src/aquarium/AquariumCatalog'),Actions={owner=function()end,getConstructionPieceTemplate=function(k,edition)eq(edition,Domain.CatalogVersion);if previewAvailable and (k==row.PieceId or k==other.PieceId)then return fakePreview end end}}
function s:owner(a,v)calls[#calls+1]={Action=a,Payload=v};return true end
function s:refreshModal()redraws+=1 end
local function buttonByText(body,text)
 for _,o in ipairs(body:GetDescendants())do if o.ClassName=='TextButton'then local l=o:FindFirstChild('ButtonText');if l and l.Text==text then return o end end end
 return nil
end
for _,size in ipairs({{1366,768,620,508},{844,390,340,280},{640,360,240,254},{390,844,198,560}})do
 fixtureSize=Vector2.new(size[1],size[2]);local body=instance('ScrollingFrame');body.Size=UDim2.fromOffset(size[3]+2,size[4]);body:SetAttribute('ContentWidth',size[3])
 owner.Aquarium.ConstructionView.NativeReady=false;s.ConstructionPieceId=nil
 V.render(s,body,'Build');check(body:GetAttribute('GranularConstruction'));check(not buttonByText(body,'BUY ONE PIECE'));check(not buttonByText(body,'PREVIEW'));body:ClearAllChildren()
 owner.Aquarium.ConstructionView.NativeReady=true;previewAvailable=false;V.render(s,body,'Build')
 local blocked=buttonByText(body,'PREVIEW PENDING');check(blocked and blocked.Active==false);blocked.Activated:Fire();eq(#calls,0);check(not body:FindFirstChild('ActualConstructionPiecePreview',true))
 local pick=buttonByText(body,'PREVIEW');check(pick and pick.Active==true);pick.Activated:Fire();eq(s.ConstructionPieceId,other.PieceId);check(redraws>0)
 body:ClearAllChildren();previewAvailable=true;V.render(s,body,'Build');local actual=body:FindFirstChild('ActualConstructionPiecePreview',true);check(actual and actual:IsA('ViewportFrame'))
 local buy=buttonByText(body,'BUY ONE PIECE');check(buy and buy.Active==true and buy.Size.Y.Offset>=44);buy.Activated:Fire();eq(#calls,1);eq(calls[1].Action,'BuyConstructionPiece');eq(calls[1].Payload.PieceId,other.PieceId);eq(calls[1].Payload.Cost,nil);table.clear(calls)
 model:setMerchantClock(time+11);buy.Activated:Fire();eq(#calls,0);model:setMerchantClock(time)
 body:Destroy()
end
local empty=d:EmptyBits();local delta=Native.PlanPaid(d,empty,nil);eq(#delta,0);check(Native.PlanPaid(d,empty,'invalid')==nil)
local owned={};for i,k in ipairs(d.CoreOrder)do owned[k]=true;local bits=d:Encode(owned);local new,all=Native.PlanPaid(d,bits,empty);eq(#new,i);check(all[k]);local same=Native.PlanPaid(d,bits,bits);eq(#same,0)end
check(Native.PlanPaid(d,empty,d:Encode(owned))==nil)
local holder=rb.Instance.new('Folder')
local native,why=Native.new({Domain=d,NativeTemplates=holder});eq(native,nil);eq(why,'NativeReceiptRequired')
native,why=Native.new({Domain=d,NativeTemplates=holder,Receipt={NativeVerified=true,CatalogVersion=Domain.CatalogVersion,EditionSHA256=Domain.SourceSHA256,LayoutSHA256='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879',SourceManifestSHA256=string.rep('a',64),Rows={}}});eq(native,nil);eq(why,'NativePlacementAndRouteAdapterRequired')
-- Actual native-shaped ServerStorage/ReplicatedStorage Instances. Inject
-- only the service locator; no receipt IDs or verified models are invented.
local ss=rb.Instance.new('ServerStorage');local rs=rb.Instance.new('ReplicatedStorage')
local nativeSource=assert(loadstring(fs.readFile('src/aquarium/AquariumConstructionNativeRuntime.luau'),'actual-native-runtime'))
local runtimeEnv:any={game={GetService=function(_,name)eq(name,'ServerStorage');return ss end}};setmetatable(runtimeEnv,{__index=getfenv()});setfenv(nativeSource,runtimeEnv)
local N=nativeSource()
local receipt={NativeVerified=true,CatalogVersion=Domain.CatalogVersion,EditionSHA256=Domain.SourceSHA256,LayoutSHA256='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879',SourceManifestSHA256=string.rep('a',64),Rows={}}
local options={Domain=d,NativeTemplates=holder,Receipt=receipt,VerifyPlacementReceipt=function()error('must not check empty receipt')end,ApplyVerifiedPlotPresentation=function()return false end,ReadInstalledNativeReadiness=function()return nil end,ClearVerifiedPlotPresentation=function()return false end}
holder.Parent=rs;native,why=N.new(options);eq(native,nil);eq(why,'ServerStorageRequired')
holder.Parent=ss;native,why=N.new(options);eq(native,nil);eq(why,'IncompleteNativeReceipts')
-- Exercise actual purchase boundary after the independent verifier yields.
-- This explicit test-only runtime record does not claim native verification;
-- all real receipt constructors above reject. No fabricated MeshId is used.
local wp=rb.Instance.new('Folder');local plot=rb.Instance.new('Model');plot.Parent=wp
local installed=rb.Instance.new('Folder');installed.Parent=plot
local earlier=rb.Instance.new('Model');earlier.Parent=installed
local existing=d.CoreOrder[1];local target=d.CoreOrder[2];local binding={}
local testRuntime:any=setmetatable({Ready=true,Registry=holder,ServerStorage=ss,Rows={[target]=binding},Records={},Busy={}},N)
local ad={PlotId='Plot01',Generation=1}
local rec={OwnerUserId=7,Generation=1,Revision=9,Folder=installed,Plot=plot,Installed=true,Owned={[existing]=true},Models={[existing]=earlier}}
testRuntime.Records.Plot01=rec
testRuntime._verified=function(self,id)eq(id,target);coroutine.yield('checking');return binding end
local function runRace(change,accept)
 local co=coroutine.create(function()return testRuntime:CanPurchase(7,ad,target,9)end)
 local ok,why=coroutine.resume(co);check(ok);eq(why,'checking')
 change();local resumed,value=coroutine.resume(co);check(resumed);eq(value,accept)
end
runRace(function()end,true)
runRace(function()rec.Installed=false end,false);rec.Installed=true
runRace(function()testRuntime.Busy.Plot01=true end,false);testRuntime.Busy.Plot01=nil
runRace(function()earlier.Parent=nil end,false);earlier.Parent=installed
runRace(function()testRuntime.Records.Plot01=table.clone(rec)end,false);testRuntime.Records.Plot01=rec
runRace(function()rec.Owned[target]=true end,false);rec.Owned[target]=nil
runRace(function()holder.Parent=rs end,false);holder.Parent=ss
check(testRuntime:IsPlotReady(7,ad,9));check(not testRuntime:IsPlotReady(8,ad,9));check(not testRuntime:IsPlotReady(7,{PlotId='Plot01',Generation=2},9));check(not testRuntime:IsPlotReady(7,ad,10))
-- Real client cosmetic route helper consuming actual Lune native markers.
-- A valid-looking early adapter route must not attract visitors to a private
-- tank; confirmed public data alone stamps the server visibility flag.
local visitorLoad=assert(loadstring(fs.readFile('src/overhaul_world/VisitorPresentation.luau'),'actual-visitor-route'))
local visitorEnv:any={script={Parent={VisitorRouteRules='route',WorldConfig='config',VisualFrustum='frustum'}},require=function(name)if name=='route'then return require('../src/overhaul_world/VisitorRouteRules')elseif name=='config'then return {}else return {}end end}
setmetatable(visitorEnv,{__index=getfenv()});setfenv(visitorLoad,visitorEnv);local Visitor=visitorLoad()
local rooms=rb.Instance.new('Folder');rooms.Name='Rooms';rooms.Parent=plot
local room=rb.Instance.new('Model');room.Name='StarterHall';room.Parent=rooms;room:SetAttribute('Unlocked',true)
local tank=rb.Instance.new('Model');tank.Name='TankStarterA';tank.Parent=room;tank:SetAttribute('TankId','TankStarterA')
local path=rb.Instance.new('Folder');path.Name='VerifiedVisitorRoute';path.Parent=tank
path:SetAttribute('TT_ConstructionRouteVerified',true);path:SetAttribute('Generation',1);path:SetAttribute('Revision',9)
local marks=rb.Instance.new('Folder');marks.Name='Markers';marks.Parent=plot
local function mark(parent,name,x)local p=rb.Instance.new('Part');p.Name=name;p.Anchored=true;p.CanCollide=false;p.CFrame=CFrame.new(x,.16,0);p.Parent=parent;return p end
mark(marks,'Entrance',0);mark(path,'Point01',0);mark(path,'Point02',6)
plot:SetAttribute('TT_ConstructionInstalled',true);plot:SetAttribute('PlotGeneration',1);plot:SetAttribute('PlotRevision',9)
local t={Room=room,TankId='TankStarterA',Position=Vector3.new(6,.16,0),LookAt=Vector3.new(6,1,4),Species='PEBBLEFIN'}
local state={Generation=1,Revision=9,Tanks={TankStarterA={RoomId='StarterHall'}},PrivateTanks={TankStarterA=true},PublicTanks={},PublicRooms={StarterHall=true}}
tank:SetAttribute('TT_ConstructionPublicTank',true) -- stale proposed adapter marker
check(N.StampPublicTanks(plot,state));eq(tank:GetAttribute('TT_ConstructionPublicTank'),false);eq(Visitor.ConstructionRoute(plot,t),nil)
state.PublicTanks.TankStarterA=true;check(N.StampPublicTanks(plot,state));eq(tank:GetAttribute('TT_ConstructionPublicTank'),true)
local actualRoute=Visitor.ConstructionRoute(plot,t);check(actualRoute and #actualRoute==3 and actualRoute[2].Inspect==true)
plot:SetAttribute('PlotRevision',10);eq(Visitor.ConstructionRoute(plot,t),nil);plot:SetAttribute('PlotRevision',9)
plot:SetAttribute('PlotGeneration',2);eq(Visitor.ConstructionRoute(plot,t),nil);plot:SetAttribute('PlotGeneration',1)
state.PrivateTanks.TankStarterA=nil;eq(N.StampPublicTanks(plot,state),false);eq(Visitor.ConstructionRoute(plot,t),nil)
wp:Destroy();rs:Destroy();ss:Destroy()
holder:Destroy()
print('V12 actual granular contractor UI and native fail-closed plan: '..n..' checks')
