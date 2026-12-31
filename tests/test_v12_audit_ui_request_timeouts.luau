-- Actual independent preview/refresh lifecycle; source-only placement gate
-- remains disabled. No native/real owner state or control activation.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local Rules=require('../src/overhaul_ui/OverhaulAquariumDesignRules')
local C=luau.load(fs.readFile('src/overhaul_ui/OverhaulAquariumDesignController.luau'),{environment={
 script={Parent={OverhaulAquariumDesignRules='Rules'}},require=function(key)assert(key=='Rules');return Rules end
}})()
local n=0;local function ck(v,m)n+=1;assert(v,m or tostring(n))end
local obj='TankStarterA';local asset='Fixture:TankStarterA'
local function snapshot(rev)
 return {FloorId='F01',LayoutRevision=rev or 0,ProfileRevision=3,GridStepUnits=4,UnitsPerStud=2,CoordinateLimitUnits=200,SourceOnly=true,NativeActivationAllowed=false,
  Options={{ObjectId=obj,AssetId=asset,Name='Starter Tank',Kind='Tank',FootprintHalfX=14,FootprintHalfZ=12}},
  Positions={{ObjectId=obj,AssetId=asset,X=-44,Z=-48,Yaw=0}}}
end
local timers,requests,refreshes={},{},{}
local function controller()
 table.clear(timers);table.clear(requests);table.clear(refreshes)
 return C.new({ScheduleRequestTimeout=function(seconds,done)ck(seconds==12);table.insert(timers,done)end,
 RequestPreview=function(q,done)table.insert(requests,{Q=q,Done=done});return true end,
 RequestRefresh=function(done)table.insert(refreshes,done);return true end,
 NativeCommitEnabled=true,RequestCommit=function()error('Native write path must remain disabled')end})
end
local function reply(r,ok,why)
 return r.Done({Ok=ok,Reason=why,FloorId='F01',PriorLayoutRevision=r.Q.ExpectedLayoutRevision,ExpectedProfileRevision=r.Q.ExpectedProfileRevision,Moves=r.Q.Moves,SourceOnly=true,NativeActivationAllowed=false})
end
local function begin(a)
 ck(a:open(snapshot(),1)and a:select(obj,asset)and a:point(-48,-48),'actual source preview request starts')
end
local a=controller();begin(a);ck(#requests==1 and #timers==1 and a.Status=='PlacementPending' and a.InFlight~=nil,'bounded first preview')
ck(a:point(-52,-48)and #requests==1,'coalesce during in-flight preview')
timers[1]();ck(a.Status=='PreviewUnavailable'and a.InFlight==nil and a.Accepted==nil and not a:canCommit()and #requests==1,'lost preview callback times out without resending')
ck(a:retry()and #requests==2 and #timers==2 and requests[2].Q.Moves[1].X==-52,'explicit retry targets latest local draft')
ck(not reply(requests[1],true)and a.InFlight~=nil and a.Status=='PlacementPending','late first response cannot supersede retry')
ck(reply(requests[2],true)and a.Status=='PreviewValid'and a.InFlight==nil and not a:canCommit())
timers[2]();ck(a.Status=='PreviewValid','late timeout cannot erase exact accepted preview')
ck(a:point(-56,-48)and #requests==3);ck(not reply(requests[3],false,'StaleLayoutRevision')and a.NeedsRefresh)
ck(a:refresh()and #refreshes==1 and a.RefreshPending and #timers==4,'refresh explicitly armed')
timers[4]();ck(a.NeedsRefresh and not a.RefreshPending and not a:canEdit(),'lost refresh callback unlocks explicit refresh, not editing')
ck(a:refresh()and #refreshes==2 and #timers==5)
refreshes[1]();ck(a.RefreshPending,'old refresh callback cannot clear newer request')
ck(a:cancel()and not a.RefreshPending and a.NeedsRefresh,'cancel invalidates refresh and late callbacks, preserves uncertainty')
ck(a:refresh()and #refreshes==3 and #timers==6)
refreshes[2]();timers[5]();ck(a.RefreshPending,'prior session callbacks and timers cannot affect new flight')
ck(a:open(snapshot(),1)and not a.NeedsRefresh and not a.RefreshPending and a:canEdit(),'fresh same-revision authoritative snapshot can recover')
refreshes[3]();timers[6]();ck(a:canEdit()and not a.RefreshPending)
ck(a:select(obj,asset)and a:point(-48,-48));local old=requests[#requests];local timer=timers[#timers]
ck(a:close()and not a.Opened);ck(not reply(old,true));timer();ck(not a.Opened and not a.RefreshPending)

for _,bad in ipairs({function()return false end,function()error('scheduler unavailable')end,function(_,done)done()end})do
 local sends=0
 local ctrl=C.new({ScheduleRequestTimeout=bad,RequestPreview=function()sends+=1 end})
 ck(ctrl:open(snapshot(),1)and ctrl:select(obj,asset))
 ck(ctrl:point(-48,-48)and ctrl.InFlight==nil and ctrl.Status=='PreviewUnavailable'and sends==0,'unarmed or synchronous timeout never dispatches')
end
ck(Rules.NativeActivationAllowed==false,'actual source-only deployment gate unchanged')
print('PASS independent aquarium UI request timeout lifecycle',n,'checks; no native write')
