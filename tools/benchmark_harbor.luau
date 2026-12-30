-- Run with lune run tools/benchmark_harbor.luau. No network, UI or storage.
local C=require('../src/aquarium/AquariumCatalog')
local V=require('../src/overhaul_ui/OverhaulUICollectionViews')
local J=require('../src/overhaul_ui/OverhaulUIJournalRules')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local D=require('../src/overhaul_ui/HarborDialogue')
local M=require('../src/overhaul_world/HarborMotion')
local S=require('../src/overhaul_world/HarborScenes')
local profiles={}
for id=1,6 do
 local p={OwnerUserId=id,Generation=1,PlotId='Plot0'..id,Revision=1,Specimens={},Tutorial={Id='Board'}}
 for i=1,140 do
  p.Specimens[id..'-'..i]={SpeciesId=if i%2==1 then 'PEBBLEFIN' else 'DARTFIN',Count=1,SizeClass='Standard',Location='Stored',CapturedAt=i}
 end
 local m=U.new(id);m:setSession('benchmark');m.Private=p;m.Vehicle={Phase='Docked'}
 m.Context={NearMerchantId='FrameDealer'};m.MerchantClock=0
 assert(m:merchantState({WorldSessionId='benchmark',OwnerUserId=id,Generation=1,PlotId=p.PlotId,Revision=1,NearMerchantId='FrameDealer',ActiveMerchantId='FrameDealer',MerchantExpiresAt=100,Accepted=true},0))
 profiles[id]=m
end
local filters={Search='pebble'}
local function run(reuse)
 local start=os.clock()
 local signature={}
 for _,model in ipairs(profiles) do
  local p=model.Private
  local all=V.specimenRows(p,C)
  local rows=if reuse then V.filtered(all,p,C,filters) else V.specimenRows(p,C,filters)
  assert(#all==140 and #rows==70)
  for _,item in ipairs(rows)do table.insert(signature,item.Id)end
  local g=model:guidance('Touch',0,C)
  assert(g.Target=='Board')
  assert(D.begin(model,'FrameDealer',{},1))
  assert(J.surveys(model,nil,0))
 end
 return (os.clock()-start)*1000,table.concat(signature,'|')
end
local _,expected=run(false)
run(true)
local a,b={},{}
for i=1,9 do
 for j=1,2 do
  local reuse=(i+j)%2==0
  local elapsed,signature=run(reuse)
  assert(signature==expected)
  table.insert(if reuse then b else a,elapsed)
 end
end
table.sort(a);table.sort(b)
print('9 runs, median/max ms: double build',a[5],a[9],'reuse',b[5],b[9])
print('Projected rows per run 1680 -> 840, ordered IDs identical')
local states={}
for i=1,6 do states[i]=M.new('R15');M.play(states[i],'walk',0) end
local function minute()
 local start=os.clock()
 for frame=1,3600 do
  local time=frame/60
  for _,s in ipairs(states)do assert(M.step(s,time,false)==s.Pose)end
  S.sample('Welcome',time%8)
 end
 return (os.clock()-start)*1000
end
local cold=minute()
local warm={}
for _=1,5 do table.insert(warm,minute())end
table.sort(warm)
print('60 simulated seconds, 21600 pose calls, 3600 camera samples, cold/median/max ms',cold,warm[3],warm[5])
