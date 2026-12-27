local Skill=require('../src/subcapture/CaptureSkillRules')
local Catalog=require('../src/subcapture/CreatureCatalog')
local Species={'PEBBLEFIN','DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW','GLOWGILL','ZEBRAANGELFISH'}
local n=0
local function check(ok,msg) n+=1;if not ok then error(msg or 'failed',2) end end
local function play(id,seed,delay,mode)
 local s=assert(Skill.Begin(id,'attempt/1',seed,100))
 local hist={};local held=false;local dt=.025;local nextInput=0;local nextSample=0
 for k=0,math.ceil((s.EndsAt-s.StartedAt+.03)/dt) do
  local t=k*dt;local now=100+t
  Skill.Advance(s,now)
  if s.Outcome then break end
  if t+1e-6>=nextSample then
   local v=Skill.Snapshot(s,now);hist[#hist+1]={At=t,Target=v.Target01,Center=v.BandCenter01}
   nextSample+=.10
  end
  if t+1e-6>=nextInput then
   local sample=hist[1];local prior
   for i=1,#hist do if hist[i].At<=t-delay+1e-6 then prior=sample;sample=hist[i] else break end end
   if mode=='hold' then held=true
   elseif mode=='idle' then held=false
   else
    -- Delayed observed marker, imperfect track steering with 6.7Hz input.
    -- No reads of hidden server target trajectory or success state.
    local movement=prior and (sample.Target-prior.Target)/math.max(.10,sample.At-prior.At) or 0
    local prediction=math.clamp(sample.Target+movement*(delay+.09),.07,.93)
    local center=sample.Center
    if prediction-center>.018 then held=true elseif prediction-center<-.018 then held=false end
   end
   if mode~='idle' then Skill.SetHeld(s,held,now) end
   nextInput+=.15
  end
 end
 return s.Outcome,s.Progress,s
end
for _,id in ipairs(Species) do
 local wins={0,0,0};local samples=240
 for seed=1,samples do
  local u,p=play(id,seed,0,'idle');check(u=='SkillFailed',id..' idle solved '..p)
  u,p=play(id,seed,0,'hold');check(u=='SkillFailed',id..' constant hold solved '..p)
  for j,lag in ipairs({0,.12,.25}) do
   local result,progress,s=play(id,seed,lag,'adaptive')
   check(progress>=0 and progress<=1,'bounded progress')
   if result=='Complete' then wins[j]+=1;check(s.CompletedAt<=s.EndsAt,'late complete') end
  end
 end
 print(id,wins[1],wins[2],wins[3],samples)
 check(wins[1]>=samples*.95 and wins[2]>=samples*.95 and wins[3]>=samples*.90,'unfair '..id)
end
-- The actual species catalogue determines hidden duration. Rare fish
-- get time to react, but narrower tracking bands and larger genuine dwell
-- requirements than the beginner's common fish. No client-rarity input.
local durations={Common=10,Uncommon=12.5,Rare=15}
local widths={Common=.36,Uncommon=.34,Rare=.30}
local need={Common=.56,Uncommon=.60,Rare=.62}
for _,id in ipairs(Species)do
 local rarity=Catalog.Get(id).Rarity;local profile=assert(Skill.Profile(id))
 check(profile.Duration==durations[rarity]and profile.Width==widths[rarity]and profile.Need>=need[rarity],'actual rarity profile '..id)
 local c=assert(Skill.Begin(id,'new/'..id,39,1000));check(c.EndsAt-c.StartedAt==durations[rarity]);local start=Skill.Snapshot(c,1000)
 check(start.BandWidth01==widths[rarity]and start.Progress01==0 and start.TimeLeft01==1)
 profile.Duration=99;profile.Width=1;check(Skill.Profile(id).Duration==durations[rarity]and Skill.Profile(id).Width==widths[rarity],'profile view detached')
 -- Even the best possible tracking cannot fill instantly or from a
 -- server hitch/duplicate inputs. The hidden absolute deadline is fixed.
 local elapsed=.20;Skill.Advance(c,1000+elapsed);check(c.Progress==0)
 local t=1000+.25;for _=1,50 do Skill.SetHeld(c,true,t)end
 check(c.Progress<.02,'same timestamp cannot award skill')
 check(c.EndsAt==1000+durations[rarity],'request does not extend attempt')
 Skill.Advance(c,c.EndsAt-.001);check(c.Outcome==nil and c.Progress<1,'not prematurely expired or won')
 Skill.Advance(c,c.EndsAt);check(c.Outcome=='SkillFailed'and c.Progress<1)
 check(Skill.Snapshot(c,c.EndsAt).TimeLeft01==0 and not Skill.SetHeld(c,true,c.EndsAt+.1),'exact timeout and no late resurrection')
 local x=assert(Skill.Begin(id,'deterministic A',77,1000));local y=assert(Skill.Begin(id,'deterministic B',77,1000))
 for k=1,120 do
  local at=1000+k/60
  if k%8==0 then local held=k%16==0;Skill.SetHeld(x,held,at);Skill.SetHeld(y,held,at)else Skill.Advance(x,at);Skill.Advance(y,at)end
  check(x.Target==y.Target and x.Center==y.Center and x.Progress==y.Progress and x.Tick==y.Tick,'deterministic equal accepted clock/input')
 end
end
check(Skill.Begin('MIREMAW','id',1,0)==nil,'boss remains distinct')
check(Skill.Profile('MIREMAW')==nil and Skill.Begin('unknown','id',1,0)==nil,'unsupported creature has no ordinary skill')
check(Skill.Begin('PEBBLEFIN','bad',0/0,0)==nil,'nan invalid')
local s=assert(Skill.Begin('PEBBLEFIN','a',1,0))
check(not Skill.SetHeld(s,1,0),'bool only')
check(Skill.SetHeld(s,true,0),'initial hold')
Skill.Advance(s,.50);check(not Skill.Snapshot(s,.50).Held,'expired heartbeat')
local old=s.Progress
check(not Skill.SetHeld(s,true,.10),'reject backwards time');check(s.Progress==old,'no backdate')
Skill.Advance(s,30);check(s.Outcome=='SkillFailed' and s.Progress<1,'hitch cannot win')
check(not Skill.SetHeld(s,true,31),'terminal cannot reset')
print('capture skill rules',n,'checks')
