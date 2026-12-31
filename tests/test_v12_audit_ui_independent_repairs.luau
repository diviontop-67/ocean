-- Exact independent view/source regressions. Headless GUI doubles only;
-- no shared inactive controls, real transport, native release or account state.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local rb=require('@lune/roblox')
local native={Vector2=rb.Vector2,Vector3=rb.Vector3,UDim=rb.UDim,UDim2=rb.UDim2,Enum=rb.Enum,Color3=rb.Color3,ColorSequence=rb.ColorSequence,Instance=rb.Instance}
local checks=0
local function ck(ok,msg)checks+=1;assert(ok,msg or tostring(checks))end
local function module(name,deps,extra)
 local script={Parent={}};for key in pairs(deps or {})do script.Parent[key]=key end
 local env=table.clone(native);env.task={delay=function(seconds,callback)assert(seconds==12 and type(callback)=="function")end};env.script=script;env.require=function(key)return assert(deps[key],key)end
 for k,v in pairs(extra or {})do env[k]=v end
 local raw=fs.readFile('src/overhaul_ui/'..name..'.luau');ck(luau.compile(raw)~=nil)
 return luau.load(raw,{environment=env})()
end
local function gui(class,parent,name)
 local o=rb.Instance.new(class);o.Name=name or class;o.Parent=parent;return o
end
local Theme={Colors=setmetatable({},{__index=function()return rb.Color3.new(.8,.9,1)end})}
function Theme.panel(p,n)return gui('Frame',p,n)end
function Theme.icon(p,n)return gui('Frame',p,n)end
function Theme.label(p,t,sz,o)local x=gui('TextLabel',p,o.Name);x.Text=t;x.TextSize=sz;return x end
function Theme.button(p,n,text,kind,arg,fn)local o=gui('TextButton',p,n);local l=gui('TextLabel',o,'Text');l.Text=text;return {Object=o,Text=l,set=function()end,Callback=fn}end
function Theme.place(o,r)o.Position=rb.UDim2.fromOffset(r.X,r.Y);o.Size=rb.UDim2.fromOffset(r.W,r.H)end
function Theme.make(class,p,props)local o=gui(class,p,props.Name);for k,v in pairs(props)do o[k]=v end;return o end
function Theme.round()end;function Theme.edge()end;function Theme.textExtra()return 0 end
local pops=0;function Theme.pop()pops+=1 end
local UI={exactCoins=tostring,exactNumber=tostring}
local rules=module('OverhaulDockReceiptRules',{OverhaulUIModel=UI})
local dock=module('OverhaulDockReceiptView',{OverhaulDockReceiptRules=rules,OverhaulUITheme=Theme},{game={GetService=function(_,name)assert(name=='GuiService');return {}end}})
local parent=gui('Frame',nil,'Proof');local view=dock.new(parent,{GoAquarium=function()end,Dismiss=function()end})
local layout={Safe={X=0,Y=0,W=900,H=660}}
local row={ReceiptId='safe-receipt',PlotId='Plot02',Title='NEW DISCOVERY',CountText='1 fish  ·  1 entry',MassText='2 kg  ·  Stored safely',BossReward=false}
ck(view:apply(row,layout,{},{}),'first discovery real receipt view must not hide')
ck(view.Object.Visible and view.Title.Text:gsub('%s',' ')=='NEW DISCOVERY'and view.Count.Text==row.CountText and view.Mass.Text==row.MassText)
ck(pops==1,'first valid receipt animated once')
ck(view:apply(row,layout,{},{})and pops==1,'same receipt not reanimated')
for i,title in ipairs({'CATCH DELIVERED','CARGO RECOVERED'})do row.Title=title;row.ReceiptId='receipt-'..i;ck(view:apply(row,layout,{},{}) and view.Object.Visible)end
row.Title='FAKE TITLE';ck(not view:apply(row,layout,{},{})and not view.Object.Visible);view:Destroy()

local Map=module('OverhaulUIMapRules')
local pts:{any}={};for i=1,16 do pts[i]=rb.Vector3.new(math.cos(i*math.pi/8)*10,0,math.sin(i*math.pi/8)*10)end
local config={ShorePolygon=function()return pts end,Island={Center=rb.Vector3.zero}}
ck(#Map.Shore(config,8,.94)==8 and #Map.Shore(config,'8')==8)
local badVertices:{any}={false,{}, {X=0/0,Y=0,Z=2},{X=1,Y=0,Z=math.huge}}
for _,bad in ipairs(badVertices)do
 local old=pts[2];pts[2]=bad
 ck(#Map.Shore(config,8,.94)==0 and #Map.Shore(config,8)==0,'damaged polygon rejected even if vertex is not sampled')
 pts[2]=old
end
ck(#Map.Shore(config,0/0)==16 and #Map.Shore(config,math.huge)==16)

local Bridge=module('OwnerLiftClientPresentationBridge')
local function opts(factory)
 return {Policy={NativeReleaseAllowed=false,newClient=factory},Runtime={NativeReleaseAllowed=false,NewClientIO=function()return {}end},
  View={SetLiftLoadingVisible=function()end,RetireLiftLoading=function()end},
  Engine={Schedule=function()end,ContentProvider={},AssetFetchSuccess=true,LeaseMatches=function()return true end,ObserveCriticalMarker=function()end,SendReadiness=function()end}}
end
for _,factory in ipairs({function()end,function()return false end,function()return {}end,function()return {StartWarm=function()end,ShowLoading=function()end,Tick=function()end}end,function()return setmetatable({},{__index=function()error('bad seam')end})end})do
 local opened,reason=Bridge.new(opts(factory));ck(opened==nil and reason=='streaming-client-unavailable','malformed policy client must fail before Step')
end
local ticks,call=0,0;local methods={}
function methods:Tick()ticks+=1 end;function methods:StartWarm()call+=1;return true end;function methods:ShowLoading()call+=1;return true end;function methods:Cancel()call+=1;return true end
local bridge=assert(Bridge.new(opts(function()return setmetatable({},{__index=methods})end)))
bridge:Step(1);ck(ticks==1 and bridge:HandleTrustedMessage('Warm',1,2,3,4)and call==1);bridge:Destroy();bridge:Step(2);ck(ticks==1 and not bridge:HandleTrustedMessage('Warm',1,2,3,4));ck(Bridge.NativeActivationAllowed==false and Bridge.BindNative()==nil)

local creatures={Order={'PEBBLEFIN'},Species={PEBBLEFIN={}}}
local V=module('OverhaulUICollectionViews',{OverhaulUITheme=Theme,OverhaulUIModel=UI,OverhaulUICollectionViewRules={},CreatureCatalog=creatures},{
 game={GetService=function()return {WaitForChild=function(_,name)return if name=='SubcaptureShared'then {WaitForChild=function(_,key)return key end}else name end}end}
})
local calls=0
local cat={Species={PEBBLEFIN={Name='Pebblefin',Rarity='Common',Water='Freshwater'}},SizeOrder={Standard=2},SchoolBestSize=function(s)return s end,SchoolHistogram=function()return {Standard=1}end,Occupancy={CanAccept=function()calls+=1;return true end}}
local p={Generation=1,PlotId='Plot02',Specimens={spec={Location='Stored',SpeciesId='PEBBLEFIN',Count=1,SizeClass='Standard'}}}
local s={Model={Private=p,SessionId='proof'},Catalog=cat,TripFilter={spec=true}}
local function tripNote()
 local body=gui('Frame',nil,'TripBody');V.inventory(s,body)
 local text=body:FindFirstChild('Trip_spec'):FindFirstChild('Body').Text
 body:Destroy();return text
end
ck(tripNote():find('tank information unavailable',1,true)~=nil and calls==0,'partial private DTO cannot crash or invent compatibility')
p.Aquarium={};ck(tripNote():find('tank information unavailable',1,true)~=nil and calls==0)
p.Aquarium={Tanks={}};ck(tripNote():find('no matching space',1,true)~=nil and calls==0)
p.Aquarium.Tanks={TankStarterA={}};ck(tripNote():find('Fits Tank Starter A',1,true)~=nil and calls==1)

local DR=module('OverhaulAquariumDesignRules')
local Controller=module('OverhaulAquariumDesignController',{OverhaulAquariumDesignRules=DR})
ck(DR.NativeActivationAllowed==false and Controller.new({NativeCommitEnabled=true}):commit()==false,'actual source admission never enables native commit')
-- Exercise the future callback seam only in a local isolated mock authority.
-- The real, frozen Rules module and actual source admission remain FALSE.
local future=table.clone(DR);future.NativeActivationAllowed=true
local C=module('OverhaulAquariumDesignController',{OverhaulAquariumDesignRules=future})
local object='TankStarterA';local asset='Fixture:TankStarterA'
local snapshot={FloorId='F01',LayoutRevision=0,ProfileRevision=3,GridStepUnits=4,UnitsPerStud=2,CoordinateLimitUnits=200,SourceOnly=false,NativeActivationAllowed=true,Options={{ObjectId=object,AssetId=asset,Name='Starter Tank',Kind='Tank',FootprintHalfX=14,FootprintHalfZ=12}},Positions={{ObjectId=object,AssetId=asset,X=-44,Z=-48,Yaw=0}}}
local timer,reply,refresh,responses
local controller
controller=C.new({NativeCommitEnabled=true,
 RequestPreview=function(q,done)done({Ok=true,FloorId='F01',PriorLayoutRevision=q.ExpectedLayoutRevision,ExpectedProfileRevision=q.ExpectedProfileRevision,Moves=q.Moves,SourceOnly=false,NativeActivationAllowed=true})end,
 RequestCommit=function(q,done)reply=done;responses=q;return true end,
 ScheduleCommitTimeout=function(seconds,cb)ck(seconds==12);timer=cb end,
 RequestRefresh=function(done)refresh=done;return true end})
ck(controller:open(snapshot,1)and controller:select(object,asset)and controller:point(-48,-48)and controller:canCommit())
ck(controller:commit()and controller.CommitPending and timer and reply,'lost future response enters bounded pending')
timer();ck(not controller.CommitPending and controller.NeedsRefresh and not controller:canEdit()and not controller:canCommit())
reply({Receipt={Ok=true},Snapshot=snapshot});ck(controller.NeedsRefresh and controller.Status=='PreviewUnavailable','late callback after uncertainty cannot authorize')
ck(controller:refresh()and refresh and controller.RefreshPending)
ck(controller:open(snapshot,1)and controller:canEdit()and not controller.NeedsRefresh and not controller.CommitPending and not controller:canCommit(),'same fresh authoritative revision resolves uncertainty without resend')
refresh();ck(controller:canEdit()and responses.ExpectedLayoutRevision==0)
print('Independent actual-source UI audit regressions',checks,'checks; native Studio and future commit still uncommissioned')
