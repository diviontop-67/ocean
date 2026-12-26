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
local Rules=require('../src/aquarium/AquariumRules')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local UI=require('../src/overhaul_ui/OverhaulUIModel')
local Context=require('../src/submarine/SubmarineInteractionContext')
local Merchant=require('../src/aquarium/MerchantCatalog')
local Access=require('../src/aquarium/MerchantAccessService')
local checks=0
local function check(v,msg) checks+=1;assert(v,msg or 'check '..checks) end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local config=luau.load(fs.readFile('src/overhaul_world/WorldConfig.luau'),{environment={Vector3=roblox.Vector3}})()
local assetRoot=roblox.Instance.new('Folder')
local artBounds=luau.load(fs.readFile('src/overhaul_world/WorldArtBounds.luau'),{environment={Vector3=roblox.Vector3}})()
local env={script={Parent={WorldConfig='canonical-config',WorldArtBounds='verified-art-bounds'}},require=function(name)if name=='canonical-config'then return config elseif name=='verified-art-bounds'then return artBounds end;error('unexpected module '..tostring(name))end,
 Vector3=roblox.Vector3,CFrame=roblox.CFrame,Color3=roblox.Color3,UDim2=roblox.UDim2,UDim=roblox.UDim,Enum=roblox.Enum,Instance=roblox.Instance,
 game={GetService=function()return assetRoot end}}
local worldBuilder=luau.load(fs.readFile('src/overhaul_world/WorldBuilder.luau'),{environment=env})()
local root=roblox.Instance.new('Folder');root.Name='QAWorldRoot'
local world,why=worldBuilder.Build(root,{templates=assetRoot,allowFallback=true,catalog=C});check(world~=nil,tostring(why));check(world:GetAttribute('QAVisualFallback')==true);eq(#world.Plots:GetChildren(),6)
-- Lune native Instance doesn't derive Position from CFrame automatically as
-- Studio BasePart does. Mirror the actual builder-authored transform only.
local function mirrorPositions(parent)for _,x in ipairs(parent:GetDescendants())do if x:IsA('BasePart')then x.Position=x.CFrame.Position end end end
mirrorPositions(world)
local now=1700300000;local serial=0;local db={Data={}}
function db:GetAsync(key)return P.Copy(self.Data[key])end
function db:UpdateAsync(key,fn)local next=fn(P.Copy(self.Data[key]));if next then self.Data[key]=P.Copy(next);return P.Copy(next)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'lease-'..serial end,JobId='native-ui-fixture',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local positions={};local a;local leases=Access.new({Now=function()return now end,Duration=90})
local function actualContext(uid,admission)
 local ctx=Context.Resolve(world,config,positions[uid],uid,admission.PlotId,admission.Generation);ctx.OwnerUserId=uid;ctx.PlotId=admission.PlotId;ctx.Generation=admission.Generation;ctx.Docked=true;ctx.Living=true;return ctx
end
a=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function(uid,action,payload,admission)
 local ctx=actualContext(uid,admission);if Merchant.RequiredMerchant(action)then if not leases:Authorize(uid,admission.Generation,action,ctx)then return false end;ctx.ActiveMerchantId=leases:Snapshot(uid,admission.Generation,ctx).ActiveMerchantId end
 return Context.Authorize(ctx,action,payload,a:GetOwnerState(uid))end,IsDocked=function()return true end,CanCapture=function()return true end})
local function merchantDto(uid,admission,ctx,accepted,reason)
 local dto=leases:Snapshot(uid,admission.Generation,ctx);dto.WorldSessionId='world-fixture';dto.OwnerUserId=uid;dto.Accepted=accepted;dto.Reason=reason;return dto
end
local function openMerchant(model,uid,admission,id)
 local marker=Context.MerchantMarker(world,id,uid,admission.PlotId,admission.Generation);check(marker~=nil,'actual merchant marker missing '..id);positions[uid]=marker.Position
 local ctx=actualContext(uid,admission);eq(ctx.NearMerchantId,id);if Merchant.RequiresOwnPlot(id)then check(ctx.OwnPlot)end;model:setContext(ctx)
 local opened,why=leases:Open(uid,admission.Generation,id,ctx);check(opened,tostring(why));local dto=merchantDto(uid,admission,ctx,true,why);check(model:merchantState(dto,now));check(model:merchantValid(id));return ctx
end
local uid,visitor=501,502;local ok,ad=a:Admit(uid);check(ok);local vok,vad=a:Admit(visitor);check(vok)
local function sync(id)local dto=a:GetPublicPlot(id);local success,why=worldBuilder.SetPlotState(world,dto);check(success,tostring(why));mirrorPositions(world.Plots:FindFirstChild(id));return dto end
local dto=sync(ad.PlotId);sync(vad.PlotId);local plot=world.Plots:FindFirstChild(ad.PlotId);local neighbor=world.Plots:FindFirstChild(vad.PlotId)
eq(plot:GetAttribute('OwnerUserId'),uid);eq(neighbor:GetAttribute('OwnerUserId'),visitor);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);check(plot.Rooms.ReefWing:FindFirstChild('TankReefA')==nil);check(plot.Rooms.StarterHall:FindFirstChild('TankStarterC')==nil);check(plot.Rooms.StarterHall:FindFirstChild('OptionalTankPad_TankStarterC')~=nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing').CanCollide);local reefPad=plot.Rooms.ReefWing:FindFirstChild('ExpansionPad');check(reefPad~=nil);eq(reefPad:GetAttribute('Cost'),1200);eq(reefPad:GetAttribute('RoomId'),'ReefWing');local optionalPad=plot.Rooms.StarterHall.OptionalTankPad_TankStarterC:FindFirstChild('SnapPad');check(optionalPad~=nil);eq(optionalPad:GetAttribute('Cost'),350)
local ui=UI.new(uid);check(ui:setSession('world-fixture'));check(ui:vehicle({OwnerUserId=uid,WorldSessionId='world-fixture',Generation=1,VehicleId='fixture-vehicle',Revision=1,Phase='Docked',FrameId='GUPPY-01',CanBoard=true}));check(ui:profile(a:GetOwnerState(uid)));check(ui:viewPlot(dto));positions[uid]=plot.Markers.Entrance.Position;positions[visitor]=plot.Markers.Entrance.Position;ui:setContext(Context.Resolve(world,config,positions[uid],uid,ad.PlotId,ad.Generation));eq(ui:mode(),'Aquarium')
local visits=UI.new(visitor);check(visits:setSession('world-fixture'));check(visits:profile(a:GetOwnerState(visitor)));check(visits:viewPlot(dto));visits:setContext(Context.Resolve(world,config,positions[visitor],visitor,vad.PlotId,vad.Generation));eq(visits:mode(),'Visit');check(not visits:canOwnerAction('BuyRoom'));check(not visits:canOwnerAction('Sell'));eq(visits.ViewedPlot.Coins,nil);positions[visitor]=reefPad.Position;local visitState=a:GetOwnerState(visitor);local steal=a:ApplyOwner(visitor,{Generation=vad.Generation,Sequence=visitState.NextSequence,RequestId='foreign-pad',Action='BuyRoom',Payload={RoomId='ReefWing'}});check(not steal.Ok);eq(steal.Reason,'OwnerInteractionRequired')
-- The other owner's physical contractor and old price pad are not a
-- valid interaction. Even actual own nearby contractor does not grant a
-- new purchase until the explicit server accepted merchant open.
local ownContractor=plot.Markers:FindFirstChild('AquariumContractor');check(ownContractor and ownContractor:GetAttribute('MerchantId')=='AquariumContractor')
positions[visitor]=ownContractor.Position;local stranger=actualContext(visitor,vad);check(not stranger.OwnPlot);check(stranger.NearMerchantId~='AquariumContractor');check(not leases:Open(visitor,vad.Generation,'AquariumContractor',stranger))
positions[uid]=ownContractor.Position;local nearOwn=actualContext(uid,ad);eq(nearOwn.NearMerchantId,'AquariumContractor');ui:setContext(nearOwn);check(not ui:canOwnerAction('BuyTank'));local beforeNoOpen=a:GetOwnerState(uid);local missingOpen=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=beforeNoOpen.NextSequence,RequestId='no-npc-open',Action='BuyTank',Payload={TankId='TankStarterC'}});check(not missingOpen.Ok);eq(missingOpen.Reason,'OwnerInteractionRequired');eq(a:GetOwnerState(uid).Coins,beforeNoOpen.Coins);eq(a:GetOwnerState(uid).NextSequence,beforeNoOpen.NextSequence)
local request=0
local function contextFor(action,payload)
 local required=Merchant.RequiredMerchant(action);if required then openMerchant(ui,uid,ad,required);return end
 local tankId=payload and payload.TankId
 if action=='Store' or action=='Feature' or action=='UseTreat' then local x=a:GetOwnerState(uid).Specimens[payload.SpecimenId];tankId=x and x.TankId end
 if (action=='Exhibit' or action=='Store' or action=='Feature' or action=='UseTreat') and tankId then local tank=plot.Rooms:FindFirstChild(tankId,true);check(tank~=nil);check(tank:FindFirstChild('Interact')~=nil);positions[uid]=tank.Interact.Position
 elseif action=='CollectIncome' then positions[uid]=plot.Markers.Register.Position

 else positions[uid]=plot.Markers.Entrance.Position end
 local ctx=actualContext(uid,ad);check(ctx.OwnPlot==true);ui:setContext(ctx);ui:merchantState(merchantDto(uid,ad,ctx),now)
end
local function act(action,payload)
 request+=1;check(ui:profile(a:GetOwnerState(uid)));contextFor(action,payload);local cmd=ui:beginOwner(action,payload or {},'native-request-'..request);check(cmd~=nil,'UI did not authorize actual owner action '..action)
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
-- Already committed request can replay once even away from the merchant; no
-- second spend or profile change. A NEW request directly from the old pad
-- is denied despite a prior legitimate visit to the contractor.
positions[uid]=plot.Markers.BuildTerminal.Position;local away=actualContext(uid,ad);leases:Snapshot(uid,ad.Generation,away);ui:setContext(away);ui:merchantState(merchantDto(uid,ad,away),now)
local replay=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=purchased.Sequence,RequestId=purchased.RequestId,Action='BuyRoom',Payload={RoomId='ReefWing'}});check(replay.Ok and replay.Replayed);eq(replay.State.Coins,purchased.State.Coins)
local oldPadAttempt=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=a:GetOwnerState(uid).NextSequence,RequestId='old-build-terminal-bypass',Action='BuyTank',Payload={TankId='TankStarterC'}});check(not oldPadAttempt.Ok);eq(oldPadAttempt.Reason,'OwnerInteractionRequired');check(not ui:canOwnerAction('BuyTank'))

check(purchased.State.Aquarium.Rooms.ReefWing);check(ui.Private.Aquarium.Rooms.ReefWing);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),true);check(plot.Rooms.ReefWing~=locked);check(plot.Rooms.StarterHall==oldStarter,'unchanged starter room not rebuilt')
check(plot.Rooms.ReefWing:FindFirstChild('TankReefA')~=nil);check(plot.Rooms.ReefWing:FindFirstChild('TankReefB')~=nil);check(plot.Rooms.ReefWing:FindFirstChild('VisitorPath')~=nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing')==nil);eq(neighbor.Rooms.ReefWing:GetAttribute('Unlocked'),false);check(neighbor.LockedPortals:FindFirstChild('Portal_ReefWing')~=nil)
local rejected,reason=worldBuilder.SetPlotState(world,priorDto);check(not rejected);eq(reason,'StalePlotState')
act('Exhibit',{SpecimenId=first,TankId='TankReefA'});act('Feature',{SpecimenId=first});eq(plot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');eq(plot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenFeatured'),true);check(plot:GetAttribute('VisitorTarget')<=8)
-- Actual optional standalone tank pad/door collision and timed enrichment.
-- Earn additional Coins through actual catches/sales, not a balance write.
for i=1,4 do if a:GetOwnerState(uid).Coins>=450 then break end
 local ids={capture('native/optional/'..i..'/a','PEBBLEFIN'),capture('native/optional/'..i..'/b','DARTFIN'),capture('native/optional/'..i..'/c','BRISTLEBACK')};unload('native/optional/unload/'..i);for _,id in ipairs(ids)do act('Sell',{SpecimenId=id,Confirm=true})end
end
local starter=plot.Rooms.StarterHall
local tankBuy=act('BuyTank',{TankId='TankStarterC'});eq(tankBuy.Result.CoinsSpent,350);check(starter:FindFirstChild('OptionalTankPad_TankStarterC')==nil);local extra=starter:FindFirstChild('TankStarterC');check(extra~=nil);check(extra.TankCollision.CanCollide);check(extra:FindFirstChild('FishBounds')~=nil);check(neighbor.Rooms.StarterHall:FindFirstChild('TankStarterC')==nil)
act('Exhibit',{SpecimenId=first,TankId='TankStarterC'});eq(extra:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');act('BuyTreat',{});act('UseTreat',{SpecimenId=first});eq(extra:GetAttribute('TreatActive'),true);check(extra:GetAttribute('TreatEndsAt')>now)
contextFor('RemoveTank',{TankId='TankStarterC'});local denied=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=a:GetOwnerState(uid).NextSequence,RequestId='native-occupied-remove',Action='RemoveTank',Payload={TankId='TankStarterC'}});check(not denied.Ok);eq(denied.Reason,'StoreSpecimenFirst');check(starter:FindFirstChild('TankStarterC')==extra)
advance(90);eq(extra:GetAttribute('TreatActive'),false);act('Store',{SpecimenId=first});act('RemoveTank',{TankId='TankStarterC'});check(starter:FindFirstChild('TankStarterC')==nil);check(starter:FindFirstChild('OptionalTankPad_TankStarterC')~=nil)
act('Exhibit',{SpecimenId=first,TankId='TankReefA'});act('Feature',{SpecimenId=first})
-- Actual owner contractor is also the only upgrade/configuration route for
-- decorations. Direct old socket/build access cannot mutate/remove it.
if a:GetOwnerState(uid).Coins<C.Decorations.RiverPlant.Price then local x=capture('native/decor-funding','BRISTLEBACK');unload('native/decor-unload');act('Sell',{SpecimenId=x,Confirm=true})end
local socket='Decor_StarterHall_01';local dec=act('BuyDecoration',{SocketId=socket,DecorId='RiverPlant',Rotation=0});eq(dec.State.Aquarium.Decorations[socket].DecorId,'RiverPlant');check(plot.Decorations:FindFirstChild(socket)~=nil);check(neighbor.Decorations:FindFirstChild(socket)==nil)
local firstDecor=plot.Decorations:FindFirstChild(socket);local rotate=act('RotateDecoration',{SocketId=socket,Rotation=90});eq(rotate.State.Aquarium.Decorations[socket].Rotation,90);check(plot.Decorations:FindFirstChild(socket)~=firstDecor)
positions[uid]=plot.Markers.BuildTerminal.Position;local oldBuild=actualContext(uid,ad);leases:Snapshot(uid,ad.Generation,oldBuild);ui:setContext(oldBuild);ui:merchantState(merchantDto(uid,ad,oldBuild),now);local noDirectRemove=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=a:GetOwnerState(uid).NextSequence,RequestId='direct-remove-decor',Action='RemoveDecoration',Payload={SocketId=socket}});check(not noDirectRemove.Ok);eq(noDirectRemove.Reason,'OwnerInteractionRequired');check(not ui:canOwnerAction('RemoveDecoration'));check(plot.Decorations:FindFirstChild(socket)~=nil)
local dRemoved=act('RemoveDecoration',{SocketId=socket});eq(dRemoved.State.Aquarium.Decorations[socket],nil);eq(plot.Decorations:FindFirstChild(socket),nil)
local oldOwnerDto=a:GetPublicPlot(ad.PlotId);check(a:Release(uid,ad.Generation));leases:Remove(uid);local empty=sync(ad.PlotId);eq(empty.Revision,0);eq(plot:GetAttribute('OwnerUserId'),0);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);eq(plot:GetAttribute('VisitorTarget'),0);eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),nil);check(plot.LockedPortals:FindFirstChild('Portal_ReefWing')~=nil)
local bad,badReason=worldBuilder.SetPlotState(world,oldOwnerDto);check(not bad);eq(badReason,'StalePlotState')
local joined,new=a:Admit(503);check(joined);eq(new.PlotId,ad.PlotId);check(new.Generation>ad.Generation);sync(new.PlotId);eq(plot:GetAttribute('OwnerUserId'),503);eq(plot.Rooms.ReefWing:GetAttribute('Unlocked'),false);eq(plot.Rooms.StarterHall.TankStarterA:GetAttribute('SpecimenSpeciesId'),nil)
local rejoined,restored=a:Admit(uid);check(rejoined);check(restored.PlotId~=ad.PlotId);sync(restored.PlotId);local restoredPlot=world.Plots:FindFirstChild(restored.PlotId);positions[uid]=restoredPlot.Markers.AquariumContractor.Position;local restoredCtx=actualContext(uid,restored);eq(leases:Snapshot(uid,restored.Generation,restoredCtx).ActiveMerchantId,nil);check(not leases:Authorize(uid,restored.Generation,'BuyRoom',restoredCtx));eq(restoredPlot.Rooms.ReefWing:GetAttribute('Unlocked'),true);eq(restoredPlot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenSpeciesId'),'PEBBLEFIN');eq(restoredPlot.Rooms.ReefWing.TankReefA:GetAttribute('SpecimenFeatured'),true)
-- Later-wing physical transition proof from a valid prior earned-state
-- precondition fixture. The separate timed playthrough proves the actual
-- earned Coin/XP/survey route, while this checks native room/water plumbing.
local lateUid=504;local persisted=P.New(lateUid,now,{Version=1,Status='Complete'});persisted.Coins=20000;persisted.Aquarium.XP=2000;persisted.Aquarium.Level=5;persisted.ResearchStars=11;persisted.Tier=3;persisted.Milestones.SaltwaterSurvey=true;persisted.Milestones.DeepGrottoSurvey=true
check(Rules.ApplyOwner(persisted,'BuyRoom',{RoomId='ReefWing'},now));check(Rules.ApplyOwner(persisted,'BuyRoom',{RoomId='BrineGallery'},now));check(Rules.ApplyOwner(persisted,'BuyFrame',{FrameId='MANTA-02'},now));check(Rules.ApplyOwner(persisted,'SelectFrame',{FrameId='MANTA-02'},now));local caught,glow=Rules.SecureSpecimen(persisted,'GLOWGILL','Standard','MANTA-02',1,'Secure',now);check(caught);check(Rules.Unload(persisted,now));check(P.Validate(persisted,lateUid));db.Data.User_504={Data=persisted}
local lateOk,lateAd=a:Admit(lateUid);check(lateOk);sync(lateAd.PlotId);local latePlot=world.Plots:FindFirstChild(lateAd.PlotId);positions[lateUid]=latePlot.Markers.AquariumContractor.Position;local lateUI=UI.new(lateUid);check(lateUI:setSession('world-fixture'));check(lateUI:vehicle({OwnerUserId=lateUid,WorldSessionId='world-fixture',Generation=1,VehicleId='late-fixture-vehicle',Revision=1,Phase='Docked',FrameId='MANTA-02',CanBoard=true}));check(lateUI:profile(a:GetOwnerState(lateUid)));check(lateUI:viewPlot(a:GetPublicPlot(lateAd.PlotId)));lateUI:setContext(actualContext(lateUid,lateAd))
local function lateAction(action,payload,expected)
 local id=Merchant.RequiredMerchant(action);if id then openMerchant(lateUI,lateUid,lateAd,id)else local ctx=actualContext(lateUid,lateAd);lateUI:setContext(ctx);lateUI:merchantState(merchantDto(lateUid,lateAd,ctx),now)end
 local cmd=lateUI:beginOwner(action,payload,'late-native-'..tostring(checks));check(cmd~=nil);local reply=a:ApplyOwner(lateUid,cmd);check(lateUI:receipt(reply));eq(reply.Ok,expected);if reply.Ok then sync(lateAd.PlotId)end;return reply
end
eq(latePlot.Rooms.RiverGallery:GetAttribute('Unlocked'),false);check(latePlot.LockedPortals:FindFirstChild('Portal_RiverGallery')~=nil);eq(latePlot.Rooms.DeepDome:GetAttribute('Unlocked'),false);check(latePlot.LockedPortals:FindFirstChild('Portal_DeepDome')~=nil)
local river=lateAction('BuyRoom',{RoomId='RiverGallery'},true);eq(river.Result.CoinsSpent,3000);eq(latePlot.Rooms.RiverGallery:GetAttribute('Unlocked'),true);check(latePlot.Rooms.RiverGallery:FindFirstChild('TankRiverA')~=nil);check(latePlot.Rooms.RiverGallery:FindFirstChild('VisitorPath')~=nil);check(latePlot.LockedPortals:FindFirstChild('Portal_RiverGallery')==nil)
local invalidWater=lateAction('BuyRoom',{RoomId='DeepDome'},false);eq(invalidWater.Reason,'WaterChoiceRequired');eq(latePlot.Rooms.DeepDome:GetAttribute('Unlocked'),false)
local deep=lateAction('BuyRoom',{RoomId='DeepDome',WaterType='Saltwater'},true);eq(deep.Result.CoinsSpent,8500);eq(deep.State.Aquarium.Tanks.TankDeepA.WaterType,'Saltwater');eq(latePlot.Rooms.DeepDome:GetAttribute('Unlocked'),true);check(latePlot.LockedPortals:FindFirstChild('Portal_DeepDome')==nil);check(latePlot.Rooms.DeepDome:FindFirstChild('VisitorPath')~=nil)
local deepTank=latePlot.Rooms.DeepDome.TankDeepA;eq(deepTank:GetAttribute('WaterType'),'Saltwater');check(deepTank:GetAttribute('SelectableWater'));check(deepTank:GetAttribute('DeepOnly'));positions[lateUid]=deepTank.Interact.Position;lateUI:setContext(Context.Resolve(world,config,positions[lateUid],lateUid,lateAd.PlotId,lateAd.Generation));local e=lateAction('Exhibit',{SpecimenId=glow.SpecimenId,TankId='TankDeepA'},true);eq(e.State.Specimens[glow.SpecimenId].Location,'Exhibited');eq(deepTank:GetAttribute('SpecimenSpeciesId'),'GLOWGILL');eq(deepTank:GetAttribute('WaterType'),'Saltwater')
check(a:Release(lateUid,lateAd.Generation));leases:Remove(lateUid);sync(lateAd.PlotId);eq(latePlot.Rooms.DeepDome:GetAttribute('Unlocked'),false);local rj,newLate=a:Admit(lateUid);check(rj);sync(newLate.PlotId);local restoredDeep=world.Plots:FindFirstChild(newLate.PlotId).Rooms.DeepDome.TankDeepA;eq(restoredDeep:GetAttribute('SpecimenSpeciesId'),'GLOWGILL');eq(restoredDeep:GetAttribute('WaterType'),'Saltwater')
check(worldBuilder.Destroy(world));print('Actual economy/UI/native world fallback integration: '..checks..' assertions passed')
