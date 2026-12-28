--!nonstrict
-- Real memory-DataStore Aquarium transactions, then exact independent
-- owner/vehicle/result packet order. No synthetic reward or gameplay mutation
-- by the HUD, no native Studio/network/hardware claim.
local D=require('../src/overhaul_ui/OverhaulDockReceiptRules')
local L=require('../src/overhaul_ui/OverhaulUILayout')
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local Store=require('../src/aquarium/ProfileStore')
local Aquarium=require('../src/aquarium/AquariumService')
local n=0
local function ck(v,label)n+=1;assert(v,label or 'check '..n)end
local function eq(a,b,label)ck(a==b,(label or '')..' expected '..tostring(b)..' got '..tostring(a))end
local now=1735200000
local backend={Rows={},Writes=0}
function backend:GetAsync(k)return P.Copy(self.Rows[k])end
function backend:UpdateAsync(k,fn)
 local row=fn(P.Copy(self.Rows[k]))
 if row then self.Rows[k]=P.Copy(row);self.Writes+=1 end
 return P.Copy(row)
end
local function seed(uid,frame,coins)
 local p=P.New(uid,now,{Version=1,Status='Complete'})
 if coins then p.Coins=coins end
 if frame then
  p.Tier=if frame=='KRAKEN-04'then 4 else 3
  p.ResearchStars=16;p.ActiveFrame=frame
  local modules=if frame=='KRAKEN-04'then {HullReinforcement=1,PressureSeal=1}else {}
  p.OwnedFrames[frame]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules=P.Copy(modules),OwnedModules=P.Copy(modules)}
  assert(require('../src/aquarium/GearCatalog').GrantFrame(p,frame))
  if frame=='KRAKEN-04'then
   p.Milestones.DeepGrottoSurvey=true
   for _,species in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW'})do p.FishIndex[species]={FirstAt=now,BestSize='Standard',Count=1}end
   ck(R.CanStartMiremaw(p),'actual prerequisite evidence')
  end
 end
 ck(P.Validate(p,uid),'seed only exact valid earned state')
 backend.Rows['User_'..uid]={Data=p}
end
seed(101,'TORTOISE-03');seed(102,'KRAKEN-04');seed(103,'KRAKEN-04',1e12)
seed(104,nil,1000);seed(105,nil,0);seed(106,nil)
local id=0
local store=Store.new({Backend=backend,StoreName=Store.StoreName,Clock=function()return now end,Token=function()id+=1;return 'receipt-fixture-'..id end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local docked,eligible,crashes={},{},{}
local A=Aquarium.new({Store=store,Clock=function()return now end,AuthorizeOwner=function(uid)return docked[uid]==true end,IsDocked=function(uid)return docked[uid]==true end,CanCapture=function(uid)return eligible[uid]==true end,VerifyCrash=function(uid,gen,exp,receipt)local w=crashes[uid];return w and w.Generation==gen and w.ExpeditionId==exp and w.ReceiptId==receipt end})
local world='receipt-test'
local gen,plot={},{}
for uid=101,106 do local ok,a=A:Admit(uid);ck(ok,tostring(a));gen[uid]=a.Generation;plot[uid]=a.PlotId;docked[uid]=true end
local function vehicleId(uid,g)return world..':'..uid..':'..(g or 1)end
local function trip(uid,serial,g)return vehicleId(uid,g)..':trip:'..serial end
local function dockId(uid,serial,g)return vehicleId(uid,g)..':dock:'..serial end
local function seal(uid,exp,species,size,count,hist)
 eligible[uid]=true;docked[uid]=false;id+=1
 local ok,r=A:SecureSpecimen(uid,gen[uid],'receipt-capture:'..id,species,size,A:GetOwnerState(uid).ActiveFrame,count,'Secure',hist,exp)
 ck(ok,tostring(r));return r
end
local function unload(uid,exp,serial,g,reason)
 eligible[uid]=false;docked[uid]=true
 local ok,r=A:Unload(uid,gen[uid],dockId(uid,serial,g),exp);ck(ok,tostring(r))
 r.WorldSessionId=world;r.OwnerUserId=uid;r.VehicleId=vehicleId(uid,g);r.VehicleGeneration=g or 1
 r.PlotId=plot[uid];r.PlotGeneration=gen[uid];r.ReturnReason=reason or 'Return'
 ck(D.validate(r),'actual durable receipt accepted exact envelope')
 eq(r.Revision,A:GetOwnerState(uid).Revision);return r
end
local function model(receipt,p)
 return {SessionId=world,UserId=receipt.OwnerUserId,Vehicle={WorldSessionId=world,OwnerUserId=receipt.OwnerUserId,VehicleId=receipt.VehicleId,Generation=receipt.VehicleGeneration,DockId=receipt.PlotId,ExpeditionId=receipt.ExpeditionId,Phase='Docked',DockBusy=false},Private=p or A:GetOwnerState(receipt.OwnerUserId)}
end
local schoolTrip=trip(101,1)
local school=seal(101,schoolTrip,'PEBBLEFIN','Standard',3,'1/1/1')
local privateBefore=A:GetOwnerState(101)
local beforeWrites=backend.Writes
local mixed=unload(101,schoolTrip,1,nil,'EmergencyRecall')
eq(mixed.Count,1);eq(mixed.FishCount,3);eq(mixed.MassKg,school.MassKg);eq(mixed.CoinsAwarded,0);eq(mixed.UnloadedIds[1],school.SpecimenId)
ck(backend.Writes>beforeWrites);eq(A:GetOwnerState(101).Specimens[school.SpecimenId].Location,'Stored')
local d=D.new();local m=model(mixed,privateBefore);m.Vehicle.Phase='Recall';m.Vehicle.DockBusy=true
ck(d:offer(mixed,m));eq(d:reconcile(m),nil);eq(d:view(m),nil)
m.Vehicle.Phase='Docked';eq(d:reconcile(m),nil);m.Vehicle.DockBusy=false;eq(d:reconcile(m),nil)
m.Private=A:GetOwnerState(101);local accepted=d:reconcile(m);eq(accepted.ReceiptId,mixed.ReceiptId)
local view=d:view(m);eq(view.FishCount,3);eq(view.Count,1);eq(view.CountText,'3 fish  ·  1 entry');eq(view.MassText,D.formatKg(school.MassKg)..'  ·  Stored safely');eq(view.BonusText,nil)
eq(d:reconcile(m),nil);ck(not d:offer(mixed,m));d:dismiss();eq(d:view(m),nil);ck(not d:offer(mixed,m))
local nextTrip=trip(101,2);m.Vehicle.ExpeditionId=nextTrip;m.Vehicle.Phase='Flight';ck(not d:offer(mixed,m));eq(d:view(m),nil)
local empty=unload(101,nextTrip,2)
m=model(empty);ck(d:offer(empty,m));eq(d:reconcile(m).Empty,true);eq(d:view(m),nil);ck(not d:offer(empty,m));eq(empty.FishCount,0);eq(empty.MassKg,0)
-- A legitimate durable receipt may arrive before the independent profile and
-- carrier packets. It waits, never plays or renders early.
local legacy=seal(106,nil,'PEBBLEFIN','Small',1)
local recovered=unload(106,nil,1,nil,'RecoveredPods')
eq(recovered.Count,1);eq(recovered.MassKg,legacy.MassKg);eq(recovered.ExpeditionId,nil)
local waiting=D.new();local initial={SessionId=world,UserId=106};ck(waiting:offer(recovered,initial));eq(waiting:reconcile(initial),nil)
initial.Vehicle=model(recovered).Vehicle;eq(waiting:reconcile(initial),nil)
initial.Private=A:GetOwnerState(106);ck(waiting:reconcile(initial)~=nil);eq(waiting:view(initial).Title,'CARGO RECOVERED')
local alias=P.Copy(recovered);alias.ReturnReason='Return';eq(D.validate(alias),nil)
-- A nonnil exact same-trip recovery is also legitimate when the authoritative
-- dock settles a pending captured receipt; do not reject based on label alone.
alias=P.Copy(mixed);alias.ReturnReason='RecoveredPods';ck(D.validate(alias))
-- Actual MIREMAW and ordinary fish return; bonus only what durable award says.
local bonusRows={}
for _,uid in ipairs({102,103})do
 local exp=trip(uid,1);local one=seal(uid,exp,'PEBBLEFIN','Small',1)
 local giant=seal(uid,exp,'MIREMAW','Large',1)
 local r=unload(uid,exp,1);bonusRows[uid]=r
 eq(r.Count,2);eq(r.FishCount,2);eq(r.MassKg,one.MassKg+giant.MassKg);ck(r.BossReward);eq(r.TrophyId,'MiremawKeeper');eq(r.TrophyTitle,C.MiremawTrophyTitle)
 eq(r.CoinsAwarded,if uid==102 then C.MiremawReturnReward else 0)
 local x=D.new();local mm=model(r);ck(x:offer(r,mm));ck(x:reconcile(mm));local display=x:view(mm)
 eq(display.BonusText,r.TrophyTitle..(if r.CoinsAwarded>0 then '  ·  +'..r.CoinsAwarded..' Coins'else ''))
 eq(A:GetOwnerState(uid).Specimens[giant.SpecimenId].Location,'Stored')
end
-- Wrong world/owner/generation/plot/trip; conflicting count, mass and
-- ordinary bonus are rejected, and exact queued input is detached.
for _,field in ipairs({'WorldSessionId','OwnerUserId','VehicleId','VehicleGeneration','PlotId','PlotGeneration','ExpeditionId','ReceiptId','Revision','Count','FishCount','MassKg','CoinsAwarded','Empty','UnloadedIds','ReturnReason','TrophyTitle','BossReward'})do
 local r=P.Copy(mixed)
 local values={WorldSessionId='wrong',OwnerUserId=102,VehicleId='wrong',VehicleGeneration=2,PlotId='Plot02',PlotGeneration=gen[101]+1,ExpeditionId=nextTrip,ReceiptId='wrong',Revision=-1,Count=3,FishCount=0,MassKg=-1,CoinsAwarded=600,Empty=true,UnloadedIds={school.SpecimenId,school.SpecimenId},ReturnReason='Crash',TrophyTitle='fake',BossReward=true}
 r[field]=values[field]
 local x=D.new();local mm=model(mixed)
 ck(not x:offer(r,mm),'mutation accepted: '..field)
end
local early=D.new();local r0=P.Copy(mixed);local mm=model(mixed);mm.Private=nil
ck(early:offer(r0,mm));r0.UnloadedIds[1]='mutated';r0.FishCount=999
mm.Private=A:GetOwnerState(101);local prom=early:reconcile(mm);eq(prom.FishCount,mixed.FishCount);eq(prom.UnloadedIds[1],school.SpecimenId)
mm.Vehicle.Generation=2;mm.Vehicle.VehicleId=vehicleId(101,2);mm.Vehicle.ExpeditionId=trip(101,1,2)
eq(early:view(mm),nil);ck(not early:offer(mixed,mm))
local bounded=D.new();local noState={SessionId=world,UserId=101}
for i=1,20 do local r=P.Copy(mixed);r.VehicleGeneration=i;r.VehicleId=vehicleId(101,i);r.ExpeditionId=trip(101,1,i);r.ReceiptId=dockId(101,1,i);r.Revision=i
 ck(bounded:offer(r,noState));ck(#bounded.Pending<=4)
end
eq(#bounded.Pending,4);eq(bounded:reconcile(noState),nil);eq(bounded:view(nil),nil);eq(bounded:reconcile(nil),nil)
-- Exact crash choice comes only from actual admitted durable owner action.
for _,uid in ipairs({104,105})do
 local exp=trip(uid,1);local one=seal(uid,exp,'PEBBLEFIN','Large',1)
 eligible[uid]=false;docked[uid]=true
 local receipt='crash-'..uid;crashes[uid]={Generation=gen[uid],ExpeditionId=exp,ReceiptId=receipt}
 ck(A:MarkCrashStarted(uid,gen[uid],receipt,exp));local ok,esc=A:PrepareCrashCargo(uid,gen[uid],receipt,exp);ck(ok,tostring(esc))
 local owner=A:GetOwnerState(uid);local offer=D.crashOffer(owner.CrashRecovery);ck(offer);eq(offer.Count,1);eq(offer.SpecimenCount,1);eq(offer.MassKg,one.MassKg);eq(offer.Cost,math.max(1,math.ceil(owner.Coins/10)))
 eq(offer.CanAfford,uid==104);eq(offer.MassText,D.formatKg(one.MassKg))
 local function command(choice,request)
  local p=A:GetOwnerState(uid)
  return A:ApplyOwner(uid,{Generation=gen[uid],Sequence=p.NextSequence,RequestId=request,Action='ResolveCrash',Payload={EscrowId=esc.EscrowId,Choice=choice}})
 end
 if uid==105 then local fail=command('Recover','cannot-pay');ck(not fail.Ok);eq(A:GetOwnerState(uid).CrashRecovery.Cost,esc.Cost)end
 local choice=if uid==104 then 'Recover'else 'Leave'
 local before=A:GetOwnerState(uid);local sequence=before.NextSequence
 local ack=command(choice,'decision-'..uid);ck(ack.Ok,tostring(ack.Reason))
 local v=D.crashDecision(ack.Result);ck(v);eq(v.Recovered,uid==104);eq(v.Count,1);eq(v.MassKg,one.MassKg);eq(v.CoinsSpent,if uid==104 then esc.Cost else 0);eq(A:GetOwnerState(uid).Coins,before.Coins-v.CoinsSpent)
 local again=A:ApplyOwner(uid,{Generation=gen[uid],Sequence=sequence,RequestId='decision-'..uid,Action='ResolveCrash',Payload={EscrowId=esc.EscrowId,Choice=choice}})
 ck(again.Ok and again.Replayed);eq(again.Result.CoinsSpent,v.CoinsSpent);eq(A:GetOwnerState(uid).Coins,before.Coins-v.CoinsSpent)
 local bad=P.Copy(ack.Result);bad.Choice=if choice=='Recover'then 'Leave'else 'Recover';eq(D.crashDecision(bad),nil)
end
-- Actual production dock layout; card is strictly separated from the real
-- top rail, action and any active ownership control, both normal and trophy.
local placements=0
for _,size in ipairs({{1366,768},{1280,720},{844,390},{720,320},{640,360}})do
 for _,mode in ipairs({'Dock','Aquarium'})do for _,input in ipairs({'Touch','Keyboard','Gamepad'})do
  for _,inset in ipairs({{},{Top=36,Bottom=10,Left=8,Right=8}})do
   local l=L.layout(size[1],size[2],inset,input,mode,{})
   local blocks={};for _,key in ipairs({'Wallet','Index','More','Map','Region','Objective','Primary'})do if l[key]then table.insert(blocks,l[key])end end
   if mode=='Aquarium'then for _,r in pairs(l.Tabs or {})do table.insert(blocks,r)end;table.insert(blocks,l.Visitor)end
   for _,bonus in ipairs({false,true})do for _,comfort in ipairs({{0,1},{8,1.15}})do
    local place=D.cardLayout(l.Safe,blocks,comfort[1],bonus,comfort[2])
    if place then
     placements+=1;local r=place.Rect;ck(r.X>=l.Safe.X and r.Y>=l.Safe.Y and r.X+r.W<=l.Safe.X+l.Safe.W and r.Y+r.H<=l.Safe.Y+l.Safe.H)
     ck(place.ButtonY+44<=r.H and r.W-68>=44)
     for _,b in ipairs(blocks)do ck(r.X+r.W<=b.X-6 or r.X>=b.X+b.W+6 or r.Y+r.H<=b.Y-6 or r.Y>=b.Y+b.H+6,'no active-control overlap')end
    elseif mode=='Dock'and inset.Top==nil then error('unsupported actual Dock '..size[1]..'x'..size[2]..' '..input..' bonus='..tostring(bonus))end
   end end
  end
 end end
end
-- Explicit supported native CoreUI safe dimensions (the Roblox-shaped
-- fixture's root subtracts 8x48 physical pixels before layout). Largest
-- text may use the tight vertical trophy or horizontal result banner.
for _,widthHeight in ipairs({{844,390},{720,320},{640,360}})do
 local l=L.layout(widthHeight[1]-8,widthHeight[2]-48,{},'Touch','Dock',{})
 local blocks={};for _,name in ipairs({'Wallet','Index','More','Region','Objective','Primary'})do if l[name]then table.insert(blocks,l[name])end end
 for _,bonus in ipairs({false,true})do
  local result=D.cardLayout(l.Safe,blocks,12,bonus,1.15)
  ck(result,'actual compact safe region must show both kinds of confirmed result')
  local r=result.Rect;ck(L.inside(r,l.Safe))
  if widthHeight[1]==640 then ck(result.Banner,'compact horizontal banner in empty lane')
  elseif widthHeight[1]==720 and bonus then ck(result.Compact,'short-landscape compact vertical trophy')end
  if result.Banner then ck(r.W-result.DetailsWidth-13-49>=44)end
  for _,b in ipairs(blocks)do ck(r.X+r.W<=b.X-6 or r.X>=b.X+b.W+6 or r.Y+r.H<=b.Y-6 or r.Y>=b.Y+b.H+6,'actual inset controls stay visible')end
 end
end
eq(D.cardLayout({X=0,Y=0,W=170,H=110},{},8,true,1.15),nil)
ck(placements>=180,'responsive normal and bonus routes')
print('V12 actual durable dock receipt and crash presentation checks:',n,'placements:',placements)
