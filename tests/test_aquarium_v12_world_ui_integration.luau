--!nonstrict
-- Real WorldBuilder runtime source using native Lune Roblox Instances and
-- explicit QA-only procedural fallback (no published/imported art claimed).
-- The same confirmed AquariumService DTO feeds both physical room models
-- and the actual client UI's receipt/ownership state machine.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local roblox=require('@lune/roblox')
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local UI=require('../src/overhaul_ui/OverhaulUIModel')
local checks=0
local function check(v,msg) checks+=1;assert(v,msg or 'check '..checks) end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local config=luau.load(fs.readFile('src/overhaul_world/WorldConfig.luau'),{environment={Vector3=roblox.Vector3}})()
local assetRoot=roblox.Instance.new('Folder')
local env={script={Parent={WorldConfig='canonical-config'}},require=function(name)assert(name=='canonical-config');return config end,
 Vector3=roblox.Vector3,CFrame=roblox.CFrame,Color3=roblox.Color3,UDim2=roblox.UDim2,UDim=roblox.UDim,Enum=roblox.Enum,Instance=roblox.Instance,
 game={GetService=function()return assetRoot end}}
local worldBuilder=luau.load(fs.readFile('src/overhaul_world/WorldBuilder.luau'),{environment=env})()
local root=roblox.Instance.new('Folder');root.Name='QAWorldRoot'
local world,why=worldBuilder.Build(root,{templates=assetRoot,allowFallback=true});check(world~=nil,tostring(why));check(world:GetAttribute('QAVisualFallback')==true);eq(#world.Plots:GetChildren(),6)
local now=1700300000;local serial=0;local db={Data={}}
function db:GetAsync(key)return P.Copy(self.Data[key])end
function db:UpdateAsync(key,fn)local next=fn(P.Copy(self.Data[key]));if next then self.Data[key]=P.Copy(next);return P.Copy(next)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'lease-'..serial end,JobId='native-ui-fixture',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local a=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
local uid,visitor=501,502;local ok,ad=a:Admit(uid);check(ok);local vok,vad=a:Admit(visitor);check(vok)
local function sync(id)local dto=a:GetPublicPlot(id);local success,why=worldBuilder.SetPlotState(world,dto);check(success,tostring(why));return dto end
local dto=sync(ad.PlotId);sync(vad.PlotId);local plot=world.Plots:FindFirstChild(ad.PlotId);local neighbor=world.Plots:FindFirstChild(vad.PlotId)
eq(plot:GetAttribute('OwnerUserId'),uid);eq(neighbor:GetAttribute('OwnerUserId'),visitor);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);check(plot.Rooms.ReefWing:FindFirstChild('TankReefA')==nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing').CanCollide)
local ui=UI.new(uid);check(ui:setSession('world-fixture'));check(ui:vehicle({OwnerUserId=uid,WorldSessionId='world-fixture',Generation=1,VehicleId='fixture-vehicle',Revision=1,Phase='Docked',FrameId='GUPPY-01',CanBoard=true}));check(ui:profile(a:GetOwnerState(uid)));check(ui:viewPlot(dto));ui:setContext({NearBuild=true,NearRegister=true,NearForge=true});eq(ui:mode(),'Aquarium')
local visits=UI.new(visitor);check(visits:setSession('world-fixture'));check(visits:profile(a:GetOwnerState(visitor)));check(visits:viewPlot(dto));eq(visits:mode(),'Visit');check(not visits:canOwnerAction('BuyRoom'));check(not visits:canOwnerAction('Sell'));eq(visits.ViewedPlot.Coins,nil)
local request=0
local function act(action,payload)
 request+=1;check(ui:profile(a:GetOwnerState(uid)));local cmd=ui:beginOwner(action,payload or {},'native-request-'..request);check(cmd~=nil,'UI did not authorize actual owner action '..action)
 local ack=a:ApplyOwner(uid,cmd);check(ui:receipt(ack));check(ack.Ok,action..' '..tostring(ack.Reason));eq(ui.Private.Revision,ack.State.Revision);sync(ad.PlotId)
 return ack
end
local function advance(elapsed)
 while elapsed>0 do local dt=math.min(60,elapsed);now+=dt;elapsed-=dt;check(a:Checkpoint(uid));check(a:Checkpoint(visitor)) end
 sync(ad.PlotId);sync(vad.PlotId)
end
local function capture(id,species)local success,r=a:SecureSpecimen(uid,ad.Generation,id,species,'Standard','GUPPY-01');check(success,tostring(r));return r.SpecimenId end
local function unload(id)local success,r=a:Unload(uid,ad.Generation,id);check(success,tostring(r));sync(ad.PlotId)end
local first=capture('native/catch/1','PEBBLEFIN');local second=capture('native/catch/2','DARTFIN');local third=capture('native/catch/3','BRISTLEBACK');unload('native/unload/1')
act('Exhibit',{SpecimenId=first,TankId='TankStarterA'});eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');check(plot:GetAttribute('VisitorTarget')>0)
act('Exhibit',{SpecimenId=second,TankId='TankStarterB'});act('Store',{SpecimenId=first});act('Exhibit',{SpecimenId=third,TankId='TankStarterA'});eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),'BRISTLEBACK')
check(a:AwardMilestone(uid,ad.Generation,'native/event/1','Event','Stormfront'));check(a:AwardMilestone(uid,ad.Generation,'native/event/2','Event','Whirlpool'))
advance(180)
local coins=a:GetOwnerState(uid).Coins
for trip=1,8 do
 if a:GetOwnerState(uid).Coins>=C.Rooms.ReefWing.Cost then break end
 local ids={capture('native/trip/'..trip..'/a','PEBBLEFIN'),capture('native/trip/'..trip..'/b','DARTFIN'),capture('native/trip/'..trip..'/c','BRISTLEBACK')};unload('native/unload/trip/'..trip)
 for _,id in ipairs(ids) do act('Sell',{SpecimenId=id,Confirm=true}) end
 advance(180);if a:GetOwnerState(uid).Aquarium.UnclaimedCoins>0 then local before=a:GetOwnerState(uid).Coins;local received=act('CollectIncome');check(received.Result.CoinsAwarded>0);eq(a:GetOwnerState(uid).Coins,before+received.Result.CoinsAwarded)end
 -- Actual earned delivery quest and real early objectives; no injected balances.
 local q=a:GetOwnerState(uid).Quests.Achievements;for _,row in ipairs(q)do if row.Progress>=row.Goal and not row.Claimed then act('ClaimQuest',{Kind='Achievements',QuestId=row.Id,PeriodKey=row.PeriodKey})end end
end
local before=a:GetOwnerState(uid);check(before.Coins>coins);check(before.RoomRequirements.ReefWing.CanBuy)
local priorDto=a:GetPublicPlot(ad.PlotId);local oldStarter=plot.Rooms.StarterHall;local locked=plot.Rooms.ReefWing
local purchased=act('BuyRoom',{RoomId='ReefWing'});eq(purchased.Result.CoinsSpent,1200);eq(purchased.State.Coins,before.Coins-1200)
check(purchased.State.Aquarium.Rooms.ReefWing);check(ui.Private.Aquarium.Rooms.ReefWing);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),true);check(plot.Rooms.ReefWing~=locked);check(plot.Rooms.StarterHall==oldStarter,'unchanged starter room not rebuilt')
check(plot.Rooms.ReefWing:FindFirstChild('TankReefA')~=nil);check(plot.Rooms.ReefWing:FindFirstChild('TankReefB')~=nil);check(plot.Rooms.ReefWing:FindFirstChild('VisitorPath')~=nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing')==nil);eq(neighbor.Rooms.ReefWing:GetAttribute('Unlocked'),false);check(neighbor.LockedPortals:FindFirstChild('Portal_ReefWing')~=nil)
local rejected,reason=worldBuilder.SetPlotState(world,priorDto);check(not rejected);eq(reason,'StalePlotState')
act('Exhibit',{SpecimenId=first,TankId='TankReefA'});act('Feature',{SpecimenId=first});eq(plot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');eq(plot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenFeatured'),true);check(plot:GetAttribute('VisitorTarget')<=8)
local oldOwnerDto=a:GetPublicPlot(ad.PlotId);check(a:Release(uid,ad.Generation));local empty=sync(ad.PlotId);eq(empty.Revision,0);eq(plot:GetAttribute('OwnerUserId'),0);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);eq(plot:GetAttribute('VisitorTarget'),0);eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing')~=nil)
local bad,badReason=worldBuilder.SetPlotState(world,oldOwnerDto);check(not bad);eq(badReason,'StalePlotState')
local joined,new=a:Admit(503);check(joined);eq(new.PlotId,ad.PlotId);check(new.Generation>ad.Generation);sync(new.PlotId);eq(plot:GetAttribute('OwnerUserId'),503);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),nil)
local rejoined,restored=a:Admit(uid);check(rejoined);check(restored.PlotId~=ad.PlotId);sync(restored.PlotId);local restoredPlot=world.Plots:FindFirstChild(restored.PlotId);eq(restoredPlot.Rooms.ReefWing:GetAttribute('Unlocked'),true);eq(restoredPlot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');eq(restoredPlot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenFeatured'),true)
check(worldBuilder.Destroy(world));print('Actual economy/UI/native world fallback integration: '..checks..' assertions passed')
