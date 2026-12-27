-- Exact server DTO acceptance and original conditional skill-lane policy.
local L=require('../src/overhaul_ui/OverhaulUILayout')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local n=0;local function ck(x,msg)n+=1;assert(x,msg)end
local dims={{844,390},{720,320},{640,360},{932,430},{1024,600},{1366,768},{1920,1080},{390,844},{360,640},{320,568},{280,653}}
for _,s in ipairs(dims)do for _,input in ipairs({'Keyboard','Gamepad','Touch'})do
 local m=L.layout(s[1],s[2],{Left=4,Right=4,Top=36,Bottom=12},input,'Capture',{Challenge=true})
 local normal=L.layout(s[1],s[2],{Left=4,Right=4,Top=36,Bottom=12},input,'Capture')
 local tag=string.format('%sx%s %s',s[1],s[2],input)
 ck(m.Challenge and L.inside(m.Challenge,m.Safe) and not m.MapMini,'safe skill-only gauge '..tag);ck(normal.Challenge==nil,'normal no skill clutter')
 ck(m.Primary.W>=44 and m.Primary.H>=44 and m.Secondary.W>=44 and m.Secondary.H>=44,'real hold/cancel targets '..tag)
 local visible={'Status','Pods','Primary','Secondary','Challenge'};if not m.Touch and m.Index then table.insert(visible,'Index')end;if m.VoyageHud then ck(m.Wallet==nil and m.More==nil and m.Challenge.H<=62,'no voyage money/menu/timer card '..tag)end;if input=='Touch'then for _,k in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do table.insert(visible,k)end end
 for i,key in ipairs(visible)do local r=m[key];ck(r and L.inside(r,m.Safe),key..' safely fits '..tag)
  for j=i+1,#visible do local other=visible[j];ck(not L.overlap(r,m[other]),key..' overlaps '..other..' '..tag)end
 end
 ck(m.Status.X==normal.Status.X and m.Status.Y==normal.Status.Y and m.Pods.X==normal.Pods.X and m.Pods.Y==normal.Pods.Y,'approved health/weight lane unchanged')
end end
local now=1800000000;local M=U.new(7);M:setSession('world');local v={OwnerUserId=7,WorldSessionId='world',VehicleId='vehicle',ExpeditionId='trip-1',Generation=2,Revision=1,Phase='Capture'};ck(M:vehicle(v),'accepted scoped carrier')
local function sample(id,time,phase)
 return {SessionId='trip-1',ExpeditionId='trip-1',ServerTime=time,Phase=phase or 'CHALLENGE',Challenge={Id=id,Target01=.2,BandCenter01=.55,BandWidth01=.4,Progress01=.25,TimeLeft01=.8,Held=false,StartedAt=now-1,EndsAt=now+9,ServerTime=time}}
end
local a=sample('attempt-1',now);ck(M:capture(a) and M:mode()=='Capture','actual accepted challenge');local cv=U.challengeView(a,now);ck(cv.CanHold and cv.Progress01==.25 and cv.TimeLeft01==.8,'no speculative progress');ck(M:primary(now).Action=='Capture:ChallengeHold' and not M:mapAvailable(),'exclusive primary/route while challenge')
ck(U.challengeView(a,now+5).TimeLeft01==.4 and U.challengeView(a,now+100).TimeLeft01==0 and not U.challengeView(a,now+100).CanHold,'visual absolute nonnumeric deadline never extends')
for _,k in ipairs({'Target01','BandCenter01','BandWidth01','Progress01','TimeLeft01','StartedAt','EndsAt','ServerTime'})do local b=sample('attempt-1',now+.1);b.Challenge[k]=0/0;ck(not M:capture(b),'nonfinite challenge '..k)end
local b=sample('attempt-1',now+.1);b.Challenge.BandWidth01=0;ck(not M:capture(b),'zero band');b=sample('attempt-1',now+.1);b.Challenge.EndsAt+=1;ck(not M:capture(b),'same id cannot extend deadline');b=sample('attempt-1',now-.1);ck(not M:capture(b),'old timestamp rejected');b=sample('attempt-1',now+.1);b.SessionId='wrong-trip';ck(not M:capture(b),'wrong expedition rejected')
b=sample('attempt-1',now+.2,'RETRIEVING');b.Challenge=nil;ck(M:capture(b) and not U.challengeView(b,now+.2),'server retrieval stage retires prior challenge');b=sample('attempt-1',now+.3);ck(not M:capture(b),'retired attempt cannot resurrect');b=sample('attempt-2',now+.3);ck(M:capture(b),'fresh actual attempt accepted');v=table.clone(v);v.ExpeditionId='trip-2';v.Revision=2;ck(M:vehicle(v) and M.Capture==nil and not M:capture(b),'new trip cannot recover prior state')
print('V12 capture skill UI policy/layout checks',n)
