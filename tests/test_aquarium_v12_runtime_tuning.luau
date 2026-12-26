--!nonstrict
-- Actual durable profile purchases feeding the actual server vehicle service.
-- Fixture engine movement adapters only, no Studio physics or combat claim.
local rb=require('@lune/roblox');Vector3,CFrame=rb.Vector3,rb.CFrame
script={}
local SC=require('../src/submarine/SubmarineConfig')
local S=require('../src/submarine/SubmarineSessionService')
local P=require('../src/aquarium/AquariumProfile')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function approx(a,b)check(math.abs(a-b)<1e-5,tostring(a)..' != '..tostring(b))end
local now=1700800000;local token=0;local db={Rows={}}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v);return P.Copy(v)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return math.floor(now)end,Token=function()token+=1;return 'token-'..token end,JobId='runtime-tuning',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local svc;local aquarium=A.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function(uid,_,_,adm)local s=svc:GetState(uid);return s and svc:IsDocked(uid,s.Generation) and svc:GetPlotGeneration(uid,s.Generation)==adm.Generation end,IsDocked=function(uid,gen)local st=svc:GetState(uid);return st and svc:GetPlotGeneration(uid,st.Generation)==gen and svc:IsDocked(uid,st.Generation)end,CanCapture=function(uid,gen,id)local st=svc:GetState(uid);return st and st.FrameId==id and svc:GetPlotGeneration(uid,st.Generation)==gen and svc:CanCapture(uid,st.Generation)end})
local dockProof={};local selected={};local world='profile-runtime'
svc=S.new({Now=function()return now end,WorldSessionId=world,CurrentAdmission=function(uid,gen,plot)local a=aquarium:GetAdmission(uid);return a and a.Generation==gen and a.PlotId==plot and store:HasActiveLease(uid)end,
 OwnsFrame=function(uid,gen,id)local o=aquarium:GetOwnerState(uid);return o and o.Generation==gen and o.OwnedFrames[id]~=nil and o.ActiveFrame==id end,
 FrameTuning=function(uid,gen,id)return aquarium:GetFrameTuning(uid,gen,id)end,
 DockPose=function(uid,plot,frame)return CFrame.new((uid-700)*35,-8,0)end,
 RegionAt=function()return {Id='StormglassBasin',WaterType='Freshwater'}end,
 CreateVehicle=function(uid,frame,pose,id,generation)local handle={Root={Pose=pose},Id=id};selected[uid]=handle;return handle end,
 MoveVehicle=function(handle,pose)handle.Root.Pose=pose;return true end,DestroyVehicle=function(handle)handle.Destroyed=true end,
 FilterMotion=function(_,_,_,candidate)return candidate end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()end,
 OnDocked=function(uid,gen,plotGen,receipt,reason)dockProof[uid]={Gen=gen,PlotGen=plotGen,Receipt=receipt,Reason=reason};return true end,
 PublishState=function()end,PublishResult=function()end})
local uid=701;local ok,ad=aquarium:Admit(uid);check(ok);local admitted,reason=svc:Admit(uid,ad,'GUPPY-01');check(admitted,tostring(reason));local base=SC.Frames['GUPPY-01']
local function state()return assert(svc:GetState(uid))end
local function frame()return svc.Owners[uid].Frame end
local function owner()return aquarium:GetOwnerState(uid)end
local actionId=0;local function action(name)local st=state();actionId+=1;local ok,why=svc:HandleAction(uid,{Generation=st.Generation,RequestId=actionId,Action=name});check(ok,tostring(why))end
local function tick(dt)now+=dt;svc:Step(dt)end
local req=0
local function op(actionName,data)local o=owner();req+=1;local r=aquarium:ApplyOwner(uid,{Generation=ad.Generation,Sequence=o.NextSequence,RequestId='runtime-op-'..req,Action=actionName,Payload=data or {}});check(r.Ok,tostring(r.Reason));return r end
local function refresh()local done,r=svc:RefreshFrameTuning(uid,state().Generation);check(done,tostring(r))end
local function expedition(n,count)
 action('Board');check(svc:SetCaptureMode(uid,state().Generation,true));for i=1,count or 3 do local species=({'PEBBLEFIN','DARTFIN','BRISTLEBACK'})[(i-1)%3+1];local ok,r=aquarium:SecureSpecimen(uid,ad.Generation,'runtime/capture/'..n..'/'..i,species,'Standard','GUPPY-01');check(ok,tostring(r))end
 check(svc:SetCaptureMode(uid,state().Generation,false));action('Dock')
 for _=1,210 do tick(1/30);if state().Phase=='Docked'then break end end;eq(state().Phase,'Docked')
 local p=dockProof[uid];check(p~=nil);local saved,why=aquarium:Unload(uid,p.PlotGen,p.Receipt);check(saved,tostring(why));check(svc:CompleteDockTransaction(uid,p.Gen,p.Receipt,true));eq(state().DockBusy,false)
 for id,x in pairs(owner().Specimens)do if x.Location=='Stored' and x.Sellable then op('Sell',{SpecimenId=id,Confirm=true})end end
 tick(1)
end
-- Real earned profile money funds actual utility purchases.
eq(state().SonarRange,90);eq(state().OrdinaryCapacity,3);eq(state().ShieldMax,base.Shield);approx(frame().Accel,base.Accel)
for i=1,4 do expedition(i)end
op('BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});refresh();approx(frame().Accel,base.Accel*1.08);approx(frame().ForwardSpeed,base.ForwardSpeed);approx(frame().StrafeSpeed,base.StrafeSpeed)
op('BuyModule',{FrameId='GUPPY-01',ModuleId='ShieldCapacitor'});refresh();eq(state().ShieldMax,base.Shield+8);eq(state().Shield,base.Shield+8);eq(state().HullMax,base.Hull)
-- Buy another owned module while slots full: no phantom active effect.
op('BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});refresh();eq(state().SonarRange,90);op('RemoveModule',{FrameId='GUPPY-01',ModuleId='ShieldCapacitor'});op('EquipModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});refresh();eq(state().SonarRange,100);eq(state().ShieldMax,base.Shield)
op('BuyModule',{FrameId='GUPPY-01',ModuleId='PodRack'});op('RemoveModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});op('EquipModule',{FrameId='GUPPY-01',ModuleId='PodRack'});refresh();eq(state().OrdinaryCapacity,4);approx(frame().TurnAccel,base.TurnAccel*.96);approx(frame().Accel,base.Accel);eq(owner().PodCapacity,state().OrdinaryCapacity)
-- Rank/level progression retains role scale but never changes all movement.
for i=5,15 do if owner().Coins>=2600 and owner().OwnedFrames['GUPPY-01'].XP>=700 then break end;expedition(i,4)end
for _=1,4 do op('LevelFrame',{FrameId='GUPPY-01'});refresh();approx(frame().ForwardSpeed,base.ForwardSpeed);approx(frame().ReverseSpeed,base.ReverseSpeed);approx(frame().HeaveSpeed,base.HeaveSpeed);approx(frame().StrafeSpeed,base.StrafeSpeed);approx(frame().Accel,base.Accel);approx(frame().TurnAccel,base.TurnAccel*.96)end
op('PromoteFrame',{FrameId='GUPPY-01'});refresh();eq(owner().OwnedFrames['GUPPY-01'].Rank,2);approx(frame().ForwardSpeed,base.ForwardSpeed);approx(frame().Accel,base.Accel);approx(frame().RoleScale,1.10);check(state().RoleScale==nil or math.abs(state().RoleScale-1.10)<1e-5)
-- Real base catalog untouched and no mutable shared frame data between owners.
approx(SC.Frames['GUPPY-01'].Accel,28);eq(SC.Frames['GUPPY-01'].OrdinaryCapacity,3);eq(SC.Frames['GUPPY-01'].Shield,50)
local stale,staleReason=svc:RefreshFrameTuning(uid,state().Generation+1);check(not stale);eq(staleReason,'DockRequired')
-- Further earned grade2 capacity exactly reflected in actual vehicle state.
for i=16,23 do if owner().Coins>=700 then break end;expedition(i,4)end
op('BuyModule',{FrameId='GUPPY-01',ModuleId='PodRack'});refresh();eq(state().OrdinaryCapacity,5);eq(owner().PodCapacity,5);approx(frame().TurnAccel,base.TurnAccel*.93)
-- Actual paid profile gear capacity grows by rank; role bonuses do not
-- change Energy, cargo, movement speed or other unrelated fields.
eq(owner().Gear.Loadouts['GUPPY-01'].EnergyCapacity,5);approx(frame().ForwardSpeed,base.ForwardSpeed);eq(frame().Energy,base.Energy);check(store:HasActiveLease(uid))
-- Empty voyage or emergency before first catch returns cleanly, no pending
-- dock transaction and absolutely no false specimen/coin reward.
action('Board');action('Dock');for _=1,180 do tick(1/30);if state().Phase=='Docked'then break end end;eq(state().Phase,'Docked');local emptyProof=dockProof[uid];local emptyOk,empty=aquarium:Unload(uid,emptyProof.PlotGen,emptyProof.Receipt);check(emptyOk);eq(empty.Count,0);eq(empty.CoinsAwarded,0);check(svc:CompleteDockTransaction(uid,emptyProof.Gen,emptyProof.Receipt,true));eq(state().DockBusy,false);check(state().CanBoard)
svc:Destroy();check(aquarium:Release(uid,ad.Generation));print('Actual earned profile to submarine runtime tuning: '..checks..' assertions passed')
