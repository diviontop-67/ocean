local Skill=require('../src/subcapture/CaptureSkillRules')
local Species={'PEBBLEFIN','DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW','GLOWGILL'}
local n=0
local function check(ok,msg) n+=1;if not ok then error(msg or 'failed',2) end end
local function play(id,seed,delay,mode)
 local s=assert(Skill.Begin(id,'attempt/1',seed,100))
 local hist={};local held=false;local dt=.025;local nextInput=0;local nextSample=0;local target0=0;local target1=0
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
 local wins={0,0,0};local samples=80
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
 check(wins[1]>=samples*.95 and wins[2]>=samples*.90 and wins[3]>=samples*.80,'unfair '..id)
end
check(Skill.Begin('MIREMAW','id',1,0)==nil,'boss remains distinct')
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
