local R=require('@lune/roblox');local V,C=R.Vector3,R.CFrame
local Catalog=require('../src/subcapture/CreatureCatalog')
local Rules=require('../src/subcapture/CreatureRules')
local Attack=require('../src/subcapture/CreatureAttackRules')
local Boss=require('../src/subcapture/MiremawRules')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local World=require('../src/overhaul_world/WorldConfig')
local n=0;local function ck(ok,msg)n+=1;assert(ok,msg or 'failure')end
local function eq(a,b,msg)ck(a==b,(msg or 'equal')..': '..tostring(a)..'/'..tostring(b))end
local function near(a,b,t) return math.abs(a-b)<=(t or .0001) end
local o=V.new(0,-78.5,0);local facing=V.new(1,0,0)
for _,size in ipairs({'Small','Standard','Large'})do
 local e=Rules.New({Id='boss-size/'..size,SpeciesId='MIREMAW',ZoneId='DeepGrotto',Center=o,Position=o,HalfExtents=V.new(6,2.5,6),Seed=1,SizeClass=size},100)
 eq(e.SizeClass,'Standard','one exact certified 60-stud private body');eq(Rules.Snapshot(e).Length,60)
end
ck(Attack.SweepContains(o,facing,o+V.new(13.99,4.49,0),14,4.5),'true sweep horizontal arc and vertical edge')
ck(not Attack.SweepContains(o,facing,o+V.new(8,4.51,0),14,4.5),'above slab truly safe')
ck(not Attack.SweepContains(o,facing,o+V.new(8,-4.51,0),14,4.5),'below slab truly safe')
ck(not Attack.SweepContains(o,facing,o+V.new(-8,0,0),14,4.5),'opposite half truly safe')
ck(not Attack.SweepContains(o,facing,o+V.new(14.1,0,0),14,4.5),'outside horizontal range safe')
for i=0,100 do local t=i/100;ck(near(Attack.FrontRadius(14,t),14*t),'exact expanding radius')end
ck(Attack.FrontCrosses(o,o+V.new(8,0,0),o+V.new(8,0,0),7,9,14),'actual stationary crossing')
ck(not Attack.FrontCrosses(o,o+V.new(8,0,0),o+V.new(8,0,0),1,2,14),'ahead of front safe')
ck(not Attack.FrontCrosses(o,o+V.new(8,0,0),o+V.new(8,0,0),9,10,14),'already behind front no hit')
ck(not Attack.FrontCrosses(o,o+V.new(15,0,0),o+V.new(16,0,0),13,14,14),'outside max radius safe')
ck(Attack.FrontCrosses(o,o+V.new(9,0,0),o+V.new(6,0,0),6,7,14),'moving actor crosses visible front')
local sum=0;for i=1,3 do sum+=Attack.PulseDamage(28,i,3)end;eq(sum,28,'triple total old boss budget')
local function make(id)
 local s=Catalog.Get(id);local e=Rules.New({Id='fixture/'..id,SpeciesId=id,ZoneId=s.Zones[1],Center=o,Position=o,HalfExtents=s.Boss and V.new(6,2.5,6) or V.new(50,12,50),Seed=13,SizeClass='Standard',PrivateOwner=s.Boss and 1 or nil},0)
 local a={UserId=1,Generation=3,VehicleId='vehicle',ExpeditionId='trip',WaterType=s.WaterType,ZoneId=e.ZoneId,Position=o+V.new(6,0,0),Speed=0,BrightLight=true}
 if s.Boss then e.PrivateExpedition=a.ExpeditionId end
 local time=8;local hits,holds,releases,beats={},{},{},{};local clear=true;local accepted=true;local holdAccepted=true;local motionAccepted=true;local intent=nil;local current=true
 local cb={Clear=function()return clear end,ValidPosition=function()return true end,Damage=function(uid,amount,kind,eid,gen,trip)
  table.insert(hits,{Uid=uid,Amount=amount,Kind=kind,At=time,Attack=e.Telegraph and e.Telegraph.AttackId,Radius=e.Telegraph and e.Telegraph.FrontRadius,Generation=gen,Trip=trip,Entity=eid});return accepted end,
  Hold=function(uid,endsAt,eid,holdId,kind,gen,trip)table.insert(holds,{Owner=uid,Ends=endsAt,Id=holdId,Kind=kind,Gen=gen,Trip=trip,Entity=eid});return holdAccepted end,
  ReleaseHold=function(uid,eid,holdId,gen,trip)table.insert(releases,{Uid=uid,Entity=eid,Id=holdId,Generation=gen,Trip=trip})end,
  IsHoldCurrent=function()return current end,ResolveHold=function()return intent end,
  HoldMotion=function(uid,eid,holdId,kind,endsAt,gen,trip)table.insert(beats,{Kind=kind,Id=holdId,At=time,Ends=endsAt,Trip=trip});return motionAccepted end}
 local function step(dt)time+=dt;Rules.Step(e,time,a,function(uid)return uid==a.UserId and a or nil end,cb)end
 local function start()Rules.Step(e,time,a,function()return a end,cb)end
 return {E=e,A=a,Step=step,Start=start,Now=function()return time end,Hits=hits,Holds=holds,Releases=releases,Beats=beats,
  Clear=function(x)clear=x end,Damage=function(x)accepted=x end,Hold=function(x)holdAccepted=x end,Motion=function(x)motionAccepted=x end,Intent=function(x)intent=x end,Current=function(x)current=x end}
end
-- Entire skipped tell/active interval cannot create an unseen hit or latch.
for _,id in ipairs({'DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW','GLOWGILL','MIREMAW'})do
 local f=make(id);if id=='MIREMAW'then f.E.AttackCount=2 end
 f.Start();eq(f.E.State,'TELL','real warning '..id)
 f.Step(10);eq(f.E.State,'RECOVERY','skipped tell falls safely into recovery '..id);eq(#f.Hits,0);eq(#f.Holds,0)
 local g=make(id);if id=='MIREMAW'then g.E.AttackCount=2 end;g.Start()
 local elapsed=g.E.Telegraph.ActiveAt-g.Now()
 g.Step(elapsed+.01);eq(g.E.State,'RECOVERY','large hitch crossing into active never creates unseen hit '..id);eq(#g.Hits,0)
end
do
 local f=make('BRISTLEBACK');f.Start()
 while f.E.State=='TELL'do f.Step(.05)end
 eq(f.E.State,'ACTIVE');eq(#f.Hits,0)
 f.Step(.80);eq(f.E.State,'RECOVERY');eq(#f.Hits,0,'hitch skips active safely')
end
-- Real accepted triple sweep after plate1: three discrete tells and impacts,
-- exactly old aggregate budget and a long actual recovery with no free plate.
do
 local f=make('MIREMAW');f.E.BossProgress=1;f.Start()
 local ids={};local tells={};local last=nil
 for _=1,190 do
  local e=f.E;local t=e.Telegraph
  if e.State=='TELL' and t then
   if not ids[t.AttackId]then table.insert(tells,{Id=t.AttackId,Pulse=t.PulseIndex,Duration=t.ActiveAt-t.StartsAt});ids[t.AttackId]=true end
   ck(t.VerticalHalf==4.5 and t.PulseCount==3,'true triple telegraph geometry')
   ck(not Boss.Window(e,f.Now()),'no exposed plate during separate tells')
  elseif e.State=='RECOVERY'then break end
  f.Step(.05)
 end
 eq(#tells,3,'actual independent readable triple tells');eq(#f.Hits,3,'three actual hits only')
 local total=0;for i,h in ipairs(f.Hits)do total+=h.Amount;eq(h.Attack,tells[i].Id,'hit exact accepted pulse');eq(tells[i].Pulse,i);ck(tells[i].Duration>=1.35,'independent warning');if i>1 then ck(h.At-f.Hits[i-1].At>=1.35,'actual dodge interval')end end
 eq(total,28,'no damage inflation');eq(f.E.BossProgress,1,'not automatic restraint');eq(f.E.State,'RECOVERY');ck(Boss.Window(f.E,f.Now()),'real final plate opportunity');ck(f.E.StateEndsAt-f.Now()>=5.49,'existing full recovery')
end
do
 local f=make('MIREMAW');f.E.BossProgress=1;f.Start();local dodge=0
 for _=1,190 do
  local e=f.E;local t=e.Telegraph
  if e.State=='TELL' and t then f.A.Position=o+V.new(6,6,0) end
  if e.State=='ACTIVE' and e.HitConsumed then f.A.Position=o+V.new(6,0,0);dodge+=1 end
  if e.State=='RECOVERY'then break end
  f.Step(.05)
 end
 eq(#f.Hits,0,'all three true vertical dodges safe');eq(f.E.State,'RECOVERY');ck(dodge>0,'actual active sweep windows observed')
end
-- Real expanding MudBurst, not one instant full-radius impact, no duplicate.
do
 local f=make('MIREMAW');f.E.AttackCount=1;f.A.Position=o+V.new(8,0,0);f.Start();eq(f.E.Telegraph.Kind,'MudBurst')
 local lastRadius=0;local partial=false
 for _=1,100 do
  f.Step(.05);local t=f.E.Telegraph
  if f.E.State=='ACTIVE'and t then
   ck(t.FrontRadius>=lastRadius and t.PriorRadius<=t.FrontRadius and t.FrontRadius<=t.Radius,'actual accepted expanding front')
   if t.FrontRadius<7.9 then partial=true;eq(#f.Hits,0,'no early full radius hit')end
   lastRadius=t.FrontRadius
  end
  if f.E.State=='RECOVERY'then break end
 end
 ck(partial and #f.Hits==1 and f.Hits[1].Radius>=8 and f.Hits[1].Radius<10,'one hit when actual radial front arrives')
 eq(f.Hits[1].Amount,28)
end
do
 local f=make('MIREMAW');f.E.AttackCount=1;f.A.Position=o+V.new(16,0,0);f.Start()
 for _=1,70 do f.Step(.05)end;eq(#f.Hits,0,'outside actual radial bound can evade')
end
-- Accepted damage alone is never sufficient to latch a dead/rejected vehicle.
for _,id in ipairs({'ANCHORJAW','MIREMAW'})do
 for _,deny in ipairs({'Damage','Hold'})do
  local f=make(id);if id=='MIREMAW'then f.E.AttackCount=2 end
  f[deny](false);f.Start()
  for _=1,85 do f.Step(.05);if f.E.State=='RECOVERY'then break end end
  eq(#f.Hits,1,'one actual attempted hit');ck(not f.E.HoldOwner and f.E.State=='RECOVERY','fatal/rejected latch cannot hold '..id..deny)
  eq(#f.Holds,deny=='Damage' and 0 or 1,'only live accepted damage may request actual hold')
 end
end
local function startBossHold(f)
 f.E.AttackCount=2;f.Start();eq(f.E.Telegraph.Kind,'Hold')
 ck(f.E.BossBeat and f.E.BossBeat.Kind=='RushTell','accepted rush warning uses exact beat')
 for _=1,80 do f.Step(.05);if f.E.HoldOwner then break end end
 ck(f.E.State=='HOLDING' and f.E.HoldOwner==1 and f.E.BossBeat.Kind=='Clamp' and #f.Hits==1 and #f.Holds==1,'actual accepted live clamp')
 return f.E.HoldStartedAt
end
do
 local f=make('MIREMAW');local at=startBossHold(f);local trip=f.E.HoldExpeditionId;local id=f.E.HoldId
 local seen={Clamp=true};local minY,maxY=f.E.Position.Y,f.E.Position.Y
 for _=1,100 do
  f.Step(.05);local e=f.E;minY=math.min(minY,e.Position.Y);maxY=math.max(maxY,e.Position.Y)
  ck(math.abs(e.Position.X-o.X)<=6.001 and math.abs(e.Position.Y-o.Y)<=2.501 and math.abs(e.Position.Z-o.Z)<=6.001 and math.abs(e.Heading.Y)<.00001,'certified small center movement/horizontal heading, no impossible surface breach')
  if e.BossBeat then seen[e.BossBeat.Kind]=true;eq(e.BossBeat.ExpeditionId,trip,'exact beat owner/trip');ck(e.BossBeat.EndsAt>f.Now()-.001,'fresh beat interval')end
  if not e.HoldOwner then break end
 end
 for _,k in ipairs({'Clamp','Lift','Roll','Dive','Release'})do ck(seen[k],'actual accepted ordered beat '..k)end
 eq(#f.Beats,3,'actual bounded vehicle motion callback for three beats');eq(f.Beats[1].Kind,'Lift');eq(f.Beats[2].Kind,'Roll');eq(f.Beats[3].Kind,'Dive')
 for _,b in ipairs(f.Beats)do eq(b.Id,id);eq(b.Trip,trip);ck(b.Ends<=at+4.00001,'no modifier beyond real hold')end
 ck(not f.E.HoldOwner and f.Now()-at<=4.05 and minY<maxY-.30,'actual motion and bounded unconditional release')
 eq(#f.Releases,1);eq(f.Releases[1].Id,id);eq(#f.Hits,1);eq(f.Hits[1].Amount,28);eq(f.E.State,'RECOVERY');eq(f.E.BossProgress,0)
end
do
 local f=make('MIREMAW');local at=startBossHold(f)
 while f.E.HoldOwner do f.Intent({Roll=f.E.HoldExpectedSide,Surge=.7});f.Step(.05)end
 ck(f.Now()-at<1.5 and #f.Releases==1 and #f.Hits==1,'early skill escape prevents forced full sequence')
end
do
 local f=make('MIREMAW');local at=startBossHold(f)
 while f.E.HoldOwner do f.Intent({Roll=0,Surge=0,ActiveAbility='AnchorLock'});f.Step(.05)end
 ck(f.Now()-at<1.05 and #f.Hits==1,'actual AnchorLock counterplay remains')
end
do
 local f=make('MIREMAW');local at=startBossHold(f);f.Motion(false)
 while f.E.HoldOwner do f.Step(.05)end
 ck(f.Now()-at<.65 and #f.Releases==1,'denied real movement modifier releases safely, no pretend later beat')
end
do
 local f=make('ANCHORJAW');f.Start();for _=1,60 do f.Step(.05);if f.E.HoldOwner then break end end
 ck(f.E.HoldOwner==1,'normal Anchorjaw exact latch');local old=f.E.HoldId;f.A.Generation=4;f.A.ExpeditionId='nextTrip';f.Step(.05)
 ck(not f.E.HoldOwner and #f.Releases==1 and f.Releases[1].Id==old and f.Releases[1].Generation==3 and f.Releases[1].Trip=='trip','release old exact token only after trip replacement')
end
do
 local f=make('DARTFIN');f.Start();f.A.ExpeditionId='fresh';for _=1,50 do f.Step(.05)end
 eq(#f.Hits,0,'old warning never hits new trip')
end
-- Actual private real WorldConfig encounter and accepted callback contract.
do
 local now=100;local damage,hold,motion,release={},{},{},{}
 local function pos(p)return V.new(p.X,p.Y,p.Z)end
 local anchor=pos(World.MiremawAnchor)
 local vehicle={OwnerUserId=1,Generation=7,VehicleId='ship1',ExpeditionId='trip1',WorldSessionId='ecology',FrameId='KRAKEN-04',Phase='Flight',Pose=C.new(anchor+V.new(6,0,0)),WaterType='Freshwater',Velocity=V.zero}
 local other=table.clone(vehicle);other.OwnerUserId=2;other.VehicleId='ship2';other.ExpeditionId='trip2'
 local currentToken
 local enc=Encounter.new({Now=function()return now end,WorldId='ecology',ClearPath=function()return true end,ValidPosition=function()return true end,
 Damage=function(uid,gen,amount,reason,targetId,trip)table.insert(damage,{uid,gen,amount,reason,targetId,trip});return uid==1 and trip=='trip1'end,
 Hold=function(uid,gen,untilTime,targetId,trip,id,beat)currentToken=id;table.insert(hold,{uid,gen,targetId,trip,id,beat});return true end,
 IsHoldCurrent=function(uid,gen,trip,targetId,id)return currentToken==id and uid==1 and gen==7 and trip=='trip1'end,
 SetCreatureHoldMotion=function(uid,gen,trip,targetId,id,beat,ends)table.insert(motion,{uid,gen,trip,targetId,id,beat,ends});return currentToken==id end,
 ReleaseHold=function(uid,gen,trip,targetId,id)table.insert(release,{uid,gen,trip,targetId,id});if currentToken==id then currentToken=nil end;return true end})
 enc:ConfigureWorld(World);enc:SetActors({vehicle,other});local e=assert(enc:EnsureBoss(1,vehicle,true));ck(e.BossBeat and e.BossBeat.Kind=='AmbushOrbit' and e.BossBeat.ExpeditionId=='trip1','actual private initial orbit')
 e.AttackCount=2;e.NextAttackAt=now+.05
 for _=1,150 do now+=.05;enc:SetActors({vehicle,other});enc:Step();ck(enc:_bossPositionSafe(e.Position),'actual world certified envelope')end
 eq(#damage,1,'private boss one actual accepted hit');eq(damage[1][1],1,'never collateral other ship');eq(#hold,1);eq(#motion,3);eq(#release,1)
 eq(hold[1][4],'trip1');eq(hold[1][6],'Clamp');eq(release[1][3],'trip1');ck(not enc:CanSee(2,e),'private boss never exposed to other owner')
end
-- No giant fallback into random cave if its actual certified origin is blocked.
do
 local enc=Encounter.new({Now=function()return 100 end,WorldId='ecology',ClearPath=function()return true end,ValidPosition=function(_,r)return r<4 end});enc:ConfigureWorld(World)
 local a={OwnerUserId=1,Generation=1,VehicleId='ship',ExpeditionId='trip',WorldSessionId='ecology',FrameId='KRAKEN-04',Phase='Flight',Pose=C.new(World.MiremawAnchor.X,World.MiremawAnchor.Y,World.MiremawAnchor.Z),WaterType='Freshwater',Velocity=V.zero}
 ck(not enc:EnsureBoss(1,a,true),'blocked actual boss arena fails closed')
end
print('V12 distinct creature attack, accepted liveness/hitch/escape and bounded MIREMAW ecology tests:',n)
