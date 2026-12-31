-- Two local, transport-free contracts: owner-only actions default to deny;
-- drift doesn't replan an unavailable chart route every rendered frame.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local rb=require('@lune/roblox')
local process=require('@lune/process')
local args=process.args
local prefix=if #args>0 then args[1]..'/'else ''
local function source(path,env)
 return luau.load(fs.readFile(prefix..path),{environment=env,injectGlobals=true,debugName=path})()
end
local count=0
local function eq(v,e)count+=1;assert(v==e, tostring(v)..' expected '..tostring(e))end
local merchant={RequiredMerchant=function(_)return nil end}
local ctx=source('src/submarine/SubmarineInteractionContext.luau',{require=function(_)return merchant end})
for _,a in ipairs({'Sell','FavouriteSpecimen','BuyTreat','RenameAquarium','ResolveCrash'})do
 eq(ctx.Authorize({OwnPlot=true},a,{},nil),true)
 eq(ctx.Authorize({OwnPlot=false},a,{},nil),false)
end
for _,a in ipairs({'UndeclaredAction','FutureStorefront',''})do eq(ctx.Authorize({OwnPlot=true},a,{},nil),false)end
eq(ctx.Authorize({OwnPlot=true},false,{},nil),false)
eq(ctx.Authorize({OwnPlot=false},'ClaimQuest',{},nil),true)
eq(ctx.Authorize({OwnPlot=true},'CollectIncome',{},nil)==true,false)
eq(ctx.Authorize({OwnPlot=true,NearRegister=true},'CollectIncome',{},nil),true)
local V=rb.Vector3
local at=10;local traversals=0;local connected=false
local w={Gate={BoundaryZ=0,Center=V.zero,HalfLength=4},Island={Center=V.zero,HalfExtents=V.new(20,2,20)},CanOccupy=function()return true end,LevelHullExtent=function()return V.new(1,1,1)end,CanTraverse=function()traversals+=1;return connected end}
local frame={};local function stub(name)
 if string.find(name,'SubmarineConfig')then return {getFrame=function()return frame end}end
 if string.find(name,'WorldConfig')then return w end
 if string.find(name,'OverhaulUIMapRules')then return {MaxRouteLegs=16,ValidateWaypoint=function()return true end}end
 error('Unexpected module '..name)
end
local nav=source('src/submarine/SubmarineMapNavigation.luau',{Vector3=V,require=stub,os={clock=function()return at end}})
local s={Position=V.new(10,-4,20),FrameId='Test',VehicleId='Chart',WorldSessionId='Test',Generation=1,ExpeditionId='Fixture',Phase='Flight'}
local r=assert(nav.New(s,V.new(100,-4,25),'Coast'))
eq(nav.Resolve(r,s),nil)
local baseline=traversals;assert(baseline>5)
for i=1,20 do s.Position=V.new(10+i*2.5,-4,20);at=10+i*.02;eq(nav.Resolve(r,s),nil)end
eq(traversals,baseline)
at=10.51;connected=true;local reachable=nav.Resolve(r,s);assert(reachable and reachable.Name=='Coast' and traversals>baseline and r.FailedAt==nil and r.FailedReason==nil)
local r2=assert(nav.New(s,V.new(11,-4,21),'New'));assert(nav.Resolve(r2,s)~=nil)
print('PASS owner-only context + bounded unavailable local chart work',count,'checks')
