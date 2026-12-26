-- Offline pure presentation checks against canonical V1.2 server shapes.
local L=require('../src/overhaul_ui/OverhaulUILayout')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local Profile=require('../src/aquarium/AquariumProfile')
local n=0
local function check(x,msg)n+=1;assert(x,msg)end
local sizes={{320,568},{360,640},{390,844},{844,390},{640,360},{720,320},{800,480},{1024,600},{1366,768},{1920,1080},{280,653}}
local visibleFlight={'Objective','Wallet','Index','More','Region','Target','Status','Pods','Primary','Secondary','Weapon1','Weapon2','Sonar','Ability'}
local visibleDock={'Objective','Wallet','Index','More','Region','Primary','Quickbar','PlotDirectory','Visitor'}
for _,size in ipairs(sizes)do for _,input in ipairs({'Keyboard','Gamepad','Touch'})do for _,mode in ipairs({'Flight','Combat','Capture','Boss','Dock','Aquarium','Visit'})do
 local m=L.layout(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},input,mode)
 local list=if mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss' then table.clone(visibleFlight) else table.clone(visibleDock)
 if mode=='Aquarium' then for _,id in ipairs({'Build','Animals','Supplies','Manage'})do list[#list+1]=id end end
 if m.Touch and (mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss') then for _,id in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do table.insert(list,id)end end
 local filtered={}
 for _,id in ipairs(list)do if not (m.Compact and id=='PlotDirectory') then table.insert(filtered,id)end end;list=filtered
 for i,id in ipairs(list)do local a=m[id] or (m.Tabs and m.Tabs[id]);if a then
   check(L.inside(a,m.Safe),string.format('%s outside %sx%s %s %s',id,size[1],size[2],input,mode))
   if id=='Primary' or id=='Secondary' or id=='More' or id=='Objective' or id=='Index' or id=='Build' or id=='Animals' or id=='Supplies' or id=='Manage' then check(a.W>=44 and a.H>=44,id..' tap')end
   for j=i+1,#list do local other=list[j];local b=m[other] or(m.Tabs and m.Tabs[other]);if b then check(not L.overlap(a,b),string.format('%s overlaps %s on %sx%s %s %s',id,other,size[1],size[2],input,mode)) end end
  end end
 local dialog=L.modal(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},'Hangar');check(L.inside(dialog.Panel,m.Safe),'modal safe');check(dialog.Close.W>=44 and dialog.Close.H>=44,'close tap')
end end end
print('layout bounds',n)
local m=U.new(7);check(m:setSession('session'),'session');local function vehicle(rev,phase,gen)
 return {OwnerUserId=7,WorldSessionId='session',Generation=gen or 2,VehicleId='sub-7',Revision=rev,Phase=phase,FrameId='GUPPY-01',CanBoard=phase=='Docked',CanDock=false,Hull=100,HullMax=100,Shield=50,ShieldMax=50}
end
check(m:vehicle(vehicle(1,'Docked')),'vehicle');check(m:primary(1).Action=='Board','board');check(not m:vehicle(vehicle(0,'Flight')),'stale vehicle')
check(m:vehicle(vehicle(2,'Flight')),'flight')
local target={Id='fish1',SpeciesId='PEBBLEFIN',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1,Name='Pebblefin'}
local cap={SessionId='session:2:sub-7',ServerTime=4,Phase='IDLE',Creatures={target},PodCount=0,PodCapacity=3,SonarReadyAt=1,SelectedTarget=target,CanEnter=true}
check(m:capture(cap),'composite actual capture session');check(m:primary(4).Action=='Capture:Enter','explicit selection enter')
local bad=table.clone(cap);bad.SessionId='session';check(not m:capture(bad),'raw session rejected');bad=table.clone(cap);bad.ServerTime=3;check(not m:capture(bad),'stale capture')
local aim=table.clone(cap);aim.Phase='AIM';aim.Target=target;aim.CaptureEnabled=true;aim.ServerTime=5;check(m:capture(aim),'aim');check(m:primary(5).Action=='Capture:Grab','grab')
local pending=table.clone(aim);pending.Saving=true;pending.ServerTime=6;check(m:capture(pending),'saving');check(not m:primary(6).Enabled,'no capture while saving')
check(m:vehicle(vehicle(3,'Docked')),'dock');check(m.Capture==nil,'dock clears capture');check(not m:capture(aim),'late old capture')
local profile=Profile.New(7,100);profile.PlotId='Plot01';profile.Generation=1
local state=R.View(profile,100);state.PlotId='Plot01';state.Generation=1
check(m:profile(state),'actual private DTO');check(m:viewPlot({PlotId='Plot02',OwnerUserId=8,Generation=1,Occupied=true,Name='Neighbor',Coins=900,Tanks={Tank={Specimen={SpeciesId='PEBBLEFIN',Count=1,Featured=true,Id='PRIVATE'}}}}),'public');check(m:mode()=='Visit','visit mode');check(not m:canOwnerAction('Sell'),'visitor cannot sell');check(m.ViewedPlot.Coins==nil and m.ViewedPlot.Tanks.Tank.Specimen.Id==nil,'public fields allowlisted')
check(m:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true,Name='Mine'}),'own plot');check(m:mode()=='Aquarium','own mode');check(m:canOwnerAction('Sell'),'owner access')
m:setContext({NearRegister=true});local cmd=m:beginOwner('CollectIncome',{},'id');check(cmd~=nil,'owner request');check(m:receipt({RequestId='id',Sequence=cmd.Sequence,Ok=false,Reason='SavePending'}),'pending ack');check(m:retryOwner()==cmd,'retry same exact request');check(m:beginOwner('Sell',{},'other')==nil,'one in flight');check(m:receipt({RequestId='id',Sequence=cmd.Sequence,Ok=true,State=state}),'confirmed');check(m.Pending==nil,'release transaction')
check(not U.energy(4,{{EnergyCost=2},{EnergyCost=3}},1).Valid,'over budget');check(U.energy(4,{{EnergyCost=2}},2,2).Valid,'valid equip');check(not U.energy(4,{},2,0/0).Ready,'NaN blocked')
check(m:setSession('next'),'rollover');check(m.Vehicle==nil and m.Private==nil and m.ViewedPlot==nil,'clear stale')
print('overhaul UI checks',n)
