-- Offline pure presentation checks against canonical V1.2 server shapes.
local L=require('../src/overhaul_ui/OverhaulUILayout')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local Profile=require('../src/aquarium/AquariumProfile')
local n=0
local function check(x,msg)n+=1;assert(x,msg)end
local sizes={{320,568},{360,640},{390,844},{844,390},{640,360},{720,320},{800,480},{1024,600},{1366,768},{1920,1080},{280,653}}
local visibleFlight={'Objective','Wallet','Index','More','Map','Region','Target','Status','Pods','Primary','Secondary','Weapon1','Weapon2','Sonar','Ability'}
local visibleDock={'Objective','Wallet','Index','More','Map','Region','Primary','Quickbar','PlotDirectory','Visitor'}
for _,size in ipairs(sizes)do for _,input in ipairs({'Keyboard','Gamepad','Touch'})do for _,mode in ipairs({'Flight','Combat','Capture','Boss','Dock','Aquarium','Visit'})do
 local m=L.layout(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},input,mode)
 local list=if mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss' then table.clone(visibleFlight) else table.clone(visibleDock)
 if mode=='Aquarium' then for _,id in ipairs({'Build','Animals','Supplies','Manage'})do list[#list+1]=id end end
 if m.Touch and (mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss') then for _,id in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do table.insert(list,id)end end
 local filtered={}
 for _,id in ipairs(list)do if not (m.Compact and id=='PlotDirectory') then table.insert(filtered,id)end end;list=filtered
 for i,id in ipairs(list)do local a=m[id] or (m.Tabs and m.Tabs[id]);if a then
   check(L.inside(a,m.Safe),string.format('%s outside %sx%s %s %s',id,size[1],size[2],input,mode))
   if id=='Primary' or id=='Secondary' or id=='More' or id=='Objective' or id=='Map' or id=='Index' or id=='Build' or id=='Animals' or id=='Supplies' or id=='Manage' then check(a.W>=44 and a.H>=44,id..' tap')end
   for j=i+1,#list do local other=list[j];local b=m[other] or(m.Tabs and m.Tabs[other]);if b then check(not L.overlap(a,b),string.format('%s overlaps %s on %sx%s %s %s',id,other,size[1],size[2],input,mode)) end end
  end end
 if m.MapMini then
  check(L.inside(m.MapMini,m.Safe),'optional mini safe')
  for _,id in ipairs(list)do local other=m[id] or (m.Tabs and m.Tabs[id]);if other then check(not L.overlap(m.MapMini,other),'mini safe: '..id)end end
 end
 local chart=L.modal(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},'Map');check(L.inside(chart.Panel,m.Safe) and chart.Close.W>=44 and chart.Close.H>=44,'full chart safe')
 local dialog=L.modal(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},'Hangar');check(L.inside(dialog.Panel,m.Safe),'modal safe');check(dialog.Close.W>=44 and dialog.Close.H>=44,'close tap')
 if dialog.Wide then local localPanel={X=0,Y=0,W=dialog.Panel.W,H=dialog.Panel.H};for _,k in ipairs({'Rail','Preview','Detail'})do check(dialog[k] and L.inside(dialog[k],localPanel),'actual showroom '..k..' within modal')end;check(not L.overlap(dialog.Rail,dialog.Preview) and not L.overlap(dialog.Rail,dialog.Detail) and not L.overlap(dialog.Preview,dialog.Detail),'three independent showroom lanes');check(dialog.Rail.W>=44 and dialog.Rail.H>=330 and dialog.Preview.W>0,'large hero and accessible category rail')end
end end end
for _,size in ipairs({{844,390},{720,320},{640,360},{932,430}})do
 local l=L.modal(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},'Hangar',{Touch=true})
 check(l.CompactLandscape and l.Wide,'mobile landscape-first showroom')
 local b={X=0,Y=0,W=l.Panel.W,H=l.Panel.H}
 for _,key in ipairs({'Rail','Preview','Detail'})do check(L.inside(l[key],b),'compact landscape '..key..' inside panel')end
 check(not L.overlap(l.Rail,l.Preview) and not L.overlap(l.Rail,l.Detail) and not L.overlap(l.Preview,l.Detail),'compact landscape lanes separate')
 check(l.Rail.H>=192 and l.Rail.W>=44 and l.Preview.W>0,'four actual 44px tab slots fit landscape')
 check(l.ShowroomAction and l.ShowroomAction.H==44 and L.inside(l.ShowroomAction,l.Preview),'one fixed hero action in mobile');local core=l.MobileCore;local panel={X=0,Y=0,W=l.Detail.W,H=l.Detail.H};local rows={core.Role,core.State,core.Cargo,core.Ability}
 for _,name in ipairs({'HEALTH','SHIELD','SPEED','DEPTH'})do local r=core.Stats[name];check(r.H>=24,'full-width core stat readable row');table.insert(rows,r)end
 for i,a in ipairs(rows)do check(L.inside(a,panel),'mobile essential info inside non-scrolling panel');for j=i+1,#rows do check(not L.overlap(a,rows[j]),'no core stat/metadata overlap')end end
end
do
 for _,dims in ipairs({{1914,1004},{1366,768},{1280,720},{1024,600}})do
  local r=L.modal(dims[1],dims[2],{Left=4,Right=4,Top=36,Bottom=12},'Inventory',{Touch=false})
  check(r.Panel.W/r.Safe.W>=.30 and r.Panel.W/r.Safe.W<=.45 and r.Panel.H/r.Safe.H>=.30 and r.Panel.H/r.Safe.H<=.55,'compact desktop cargo preserves surrounding world')
  check(math.abs(r.Panel.X+r.Panel.W*.5-r.Safe.X-r.Safe.W*.5)<=1 and math.abs(r.Panel.Y+r.Panel.H*.5-r.Safe.Y-r.Safe.H*.5)<=1 and r.Close.W>=44 and r.Close.H>=44 and r.Body.H>=230,'centered scrollable actual cargo with accessible Close')
 end
 local mobile=L.modal(844,390,{Left=4,Right=4,Top=36,Bottom=12},'Inventory',{Touch=true})
 check(mobile.Panel.W==680 and mobile.Panel.H==326 and mobile.Body.H>=250,'existing dedicated mobile landscape cargo size unchanged')
end
local portrait=L.modal(390,844,{},'Hangar',{Touch=true});check(not portrait.Wide and not portrait.CompactLandscape,'temporary portrait still safe compact fallback')
print('layout bounds',n)
local rb=require('@lune/roblox');local V3,CF=rb.Vector3,rb.CFrame;local Capture=require('../src/subcapture/CaptureRules')
local function actionScope(v)return {OwnerUserId=v.OwnerUserId,WorldSessionId=v.WorldSessionId,VehicleId=v.VehicleId,Generation=v.Generation,ExpeditionId=v.ExpeditionId,FrameId=v.FrameId}end
local m=U.new(7);check(m:setSession('session'),'session');local function vehicle(rev,phase,gen)
 return {OwnerUserId=7,WorldSessionId='session',Generation=gen or 2,VehicleId='sub-7',Revision=rev,Phase=phase,FrameId='GUPPY-01',CanBoard=phase=='Docked',CanDock=false,Hull=100,HullMax=100,Shield=50,ShieldMax=50,Position=V3.new(0,-10,0),Pose=CF.new(0,-10,0),WaterType='Freshwater',ExpeditionId=if phase=='Docked'then nil else 'session:2:sub-7:trip:1'}
end
check(m:vehicle(vehicle(1,'Docked')),'vehicle');check(m:primary(1).Action=='Board','board');check(not m:vehicle(vehicle(0,'Flight')),'stale vehicle')
check(m:vehicle(vehicle(2,'Flight')),'flight')
local target={Id='fish1',SpeciesId='PEBBLEFIN',State='CRUISE',Guard=0,GuardMax=0,Stagger=0,StaggerThreshold=1,Name='Pebblefin',CanCatchNow=true,Position=V3.new(0,-10,-10),WaterType='Freshwater',SizeClass='Standard'}
local cap={SessionId=m.Vehicle.ExpeditionId,ExpeditionId=m.Vehicle.ExpeditionId,ActionScope=actionScope(m.Vehicle),ServerTime=4,Phase='IDLE',Creatures={target},PodCount=0,PodCapacity=3,SensorAvailable=true,SonarReadyAt=1,SelectedTarget=target,ManualTargetVisible=true,CanEnter=true}
check(m:capture(cap),'composite actual capture session');check(m:primary(4).Action=='Capture:Enter','explicit selection enter')
local bad=table.clone(cap);bad.SessionId='session';check(not m:capture(bad),'raw session rejected');bad=table.clone(cap);bad.ServerTime=3;check(not m:capture(bad),'stale capture')
check(m:vehicle(vehicle(3,'Capture')),'actual vehicle enters capture');local aim=table.clone(cap);aim.Phase='AIM';aim.Target=target;aim.CaptureEnabled=true;aim.ServerTime=5;aim.WindowActive=true;aim.CaptureDeadline=12;aim.WindowDuration=8;aim.Volume=Capture.ToWorld(m.Vehicle.Pose,Capture.DefaultAim('GUPPY-01'),Capture.Device('GUPPY-01'));check(m:capture(aim),'aim');check(m:primary(5).Action=='Capture:Grab'and m:primary(5).Enabled,'grab')
local pending=table.clone(aim);pending.Saving=true;pending.ServerTime=6;check(m:capture(pending),'saving');check(not m:primary(6).Enabled,'no capture while saving')
check(m:vehicle(vehicle(4,'Docked')),'dock');check(m.Capture==nil,'dock clears capture');check(not m:capture(aim),'late old capture')
local profile=Profile.New(7,100);profile.PlotId='Plot01';profile.Generation=1
local state=R.View(profile,100);state.PlotId='Plot01';state.Generation=1
check(m:profile(state),'actual private DTO');check(m:viewPlot({PlotId='Plot02',OwnerUserId=8,Generation=1,Occupied=true,Name='Neighbor',Coins=900,Tanks={Tank={Specimen={SpeciesId='PEBBLEFIN',Count=1,Featured=true,Id='PRIVATE'}}}}),'public');check(m:mode()=='Visit','visit mode');check(not m:canOwnerAction('Sell'),'visitor cannot sell');check(m.ViewedPlot.Coins==nil and m.ViewedPlot.Tanks.Tank.Specimen.Id==nil,'public fields allowlisted')
check(m:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true,Name='Mine'}),'own plot');check(m:mode()=='Aquarium','own mode');m:setContext({OwnPlot=true});check(m:canOwnerAction('Sell'),'owner access')
m:setContext({OwnPlot=true,NearRegister=true});local cmd=m:beginOwner('CollectIncome',{},'id');check(cmd~=nil,'owner request');check(m:receipt({RequestId='id',Sequence=cmd.Sequence,Ok=false,Reason='SavePending'}),'pending ack');check(m:retryOwner()==cmd,'retry same exact request');check(m:beginOwner('Sell',{},'other')==nil,'one in flight');check(m:receipt({RequestId='id',Sequence=cmd.Sequence,Ok=true,State=state}),'confirmed');check(m.Pending==nil,'release transaction')
check(not U.energy(4,{{EnergyCost=2},{EnergyCost=3}},1).Valid,'over budget');check(U.energy(4,{{EnergyCost=2}},2,2).Valid,'valid equip');check(not U.energy(4,{},2,0/0).Ready,'NaN blocked')
check(m:setSession('next'),'rollover');check(m.Vehicle==nil and m.Private==nil and m.ViewedPlot==nil,'clear stale')
-- Canonical FTUE progression: same durable rules used by server, no manual
-- step advancement. Every device receives exactly one real world/UI guide.
local tutorialProfile=Profile.New(13,500);local guideModel=U.new(13);guideModel.Catalog=C;guideModel:setSession('guideWorld');local revision=0;local now=550
local function profileView()local view=R.View(tutorialProfile,now);view.Generation=1;view.PlotId='Plot01';check(guideModel:profile(view),'tutorial profile');return view end
local function vstate(phase,canBoard,canDock)
 revision+=1;local v={OwnerUserId=13,WorldSessionId='guideWorld',VehicleId='guideSub',DockId='Plot01',Generation=1,Revision=revision,FrameId='GUPPY-01',Phase=phase,CanBoard=canBoard==true,CanDock=canDock==true,Position=V3.new(10,-10,10),Pose=CF.new(10,-10,10),Hull=100,WaterType='Freshwater',ExpeditionId=if phase=='Docked'then nil else 'guideWorld:1:guideSub:trip:1'};check(guideModel:vehicle(v),'tutorial vehicle');return v
end
local function step(id,expectedKind,expectedTarget)
 local t=guideModel:tutorial();check(t and t.Id==id,'Expected tutorial '..id)
 for _,input in ipairs({'Keyboard','Gamepad','Touch'})do local g=guideModel:guidance(input,now,C);local kind=type(expectedKind)=='table' and expectedKind[input] or expectedKind;local target=type(expectedTarget)=='table' and expectedTarget[input] or expectedTarget;check(g~=nil and g.Kind==kind,id..' '..input..' cue kind');check((g.Target or g.Widget)==target,id..' '..input..' exact target');local words=0;for _ in string.gmatch(g.Text,'%S+')do words+=1 end;check(words<=5,id..' simple text')end
end
profileView();vstate('Docked',false);step('Board','World','Board');vstate('Docked',true);step('Board','UI','Primary')
check(R.Milestone(tutorialProfile,'Boarded',true,now),'board proof');profileView();vstate('Flight');step('Move',{Keyboard='World',Gamepad='World',Touch='UI'},{Keyboard='Move',Gamepad='Move',Touch='LeftStick'})
check(R.Milestone(tutorialProfile,'Moved',true,now),'move proof');profileView();local selected={Id='pebble',SpeciesId='PEBBLEFIN',Claimed=false,CanCatchNow=true,Position=V3.new(20,-10,10),Name='Pebblefin'}
local function cs(phase,chosen,pods,enabled,sonarReady)
 now+=1;local v=guideModel.Vehicle;local s={SessionId=v.ExpeditionId,ExpeditionId=v.ExpeditionId,ActionScope=actionScope(v),ServerTime=now,Phase=phase,Creatures={selected},SelectedTarget=chosen and selected or nil,ManualTargetVisible=chosen,CanEnter=chosen,Target=phase=='AIM' and selected or nil,PodCount=pods or 0,PodCapacity=3,SensorAvailable=true,SonarReadyAt=sonarReady or 500,CaptureEnabled=enabled==true,WindowActive=phase=='AIM',CaptureDeadline=if phase=='AIM'then now+8 else nil,WindowDuration=if phase=='AIM'then 8 else nil,Volume=if phase=='AIM'then Capture.ToWorld(v.Pose,Capture.DefaultAim('GUPPY-01'),Capture.Device('GUPPY-01'))else nil};check(guideModel:capture(s),'tutorial capture snapshot')
end
cs('IDLE',false);step('Sonar','UI',{Keyboard='Primary',Gamepad='Primary',Touch='Sonar'});check(R.Milestone(tutorialProfile,'Sonar','PEBBLEFIN',now),'sonar proof');profileView();cs('IDLE',false,nil,nil,now+5);step('Capture',{Keyboard='World',Gamepad='World',Touch='UI'},{Keyboard='Move',Gamepad='Move',Touch='RightStick'});check(guideModel:guidance('Keyboard',now,C).TargetId==nil,'no hidden registry fish guidance');cs('IDLE',true);step('Capture','UI',{Keyboard='Primary',Gamepad='Primary',Touch='Capture'});vstate('Capture');cs('AIM',true,0,false);step('Capture',{Keyboard='World',Gamepad='World',Touch='UI'},{Keyboard='Creature',Gamepad='Creature',Touch='RightStick'})
check(guideModel:guidance('Touch',now,C,true).Widget=='AimToggle','switch steer to aim first');check(guideModel:guidance('Keyboard',now,C).Text=='LINE UP NET','one exact concise aim instruction')
local invalidDeadline=table.clone(guideModel.Capture);invalidDeadline.ServerTime=now+.1;invalidDeadline.CaptureDeadline=now-.1;check(guideModel:capture(invalidDeadline),'expired aim snapshot');check(guideModel:guidance('Keyboard',now,C)==nil and guideModel:guidance('Touch',now,C)==nil,'expired aim instructions suppressed')
cs('AIM',true,0,true);step('Capture','UI',{Keyboard='Primary',Gamepad='Primary',Touch='Capture'})
local okCatch,receipt=R.SecureSpecimen(tutorialProfile,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now);check(okCatch,'capture proof');profileView();vstate('Flight');cs('IDLE',false,1);step('Return','World','Home');check(guideModel:primary(now).Action=='PlotHome','first single specimen return primary');vstate('Flight',false,true);step('Return','UI','Primary')
check(R.Unload(tutorialProfile,now),'unloaded proof');profileView();vstate('Docked');step('Choose','World','OwnAquarium');guideModel:viewPlot({PlotId='Plot01',Generation=1,OwnerUserId=13,Occupied=true});guideModel:setContext({OwnPlot=true});step('Choose','World','Tank')
do
 local t=guideModel.Private.Tutorial
 for _,id in ipairs({'Choose','Income'})do
  guideModel.Private.Tutorial={Id=id,Target='OwnAquariumContractor'}
  guideModel:setContext({OwnPlot=true,NearTankId='TankStarterA',NearRegister=true})
  local cue=guideModel:guidance('Touch',now,C)
  check(U.contractorObjective(guideModel:tutorial()) and not U.contractorObjective({Id=id,Target='OwnAquarium'}),'compact build objective only for contractor')
  check(cue.Target=='Merchant' and cue.TargetId=='AquariumContractor' and cue.Text=='TALK TO CONTRACTOR','build before exhibit/income')
  guideModel:setContext({OwnPlot=true,NearMerchantId='AquariumContractor',NearRegister=true,NearTankId='TankStarterA'})
  check(guideModel:guidance('Touch',now,C).Text=='TAP' and guideModel:primary(now).Action=='Merchant:Open','contractor before overlapping controls')
 end
 guideModel.Private.Tutorial=t
end
guideModel:setContext({OwnPlot=true,NearTankId='TankStarterA',NearRegister=true,NearBuild=true});step('Choose','UI','Primary');check(guideModel:primary(now).Action=='Panel:Animals','near tank wins tutorial over overlapping register/build')
check(R.ApplyOwner(tutorialProfile,'Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterA'},now),'exhibit proof');now+=300;profileView();step('Income','UI','Primary');check(guideModel:primary(now).Action=='Owner:CollectIncome','register action exact')
check(R.ApplyOwner(tutorialProfile,'CollectIncome',{},now),'income proof');for _,quest in ipairs({'FirstContact','FirstCapture','BringItHome','YourFirstExhibit'})do R.ApplyOwner(tutorialProfile,'ClaimQuest',{Kind='Achievements',QuestId=quest},now)end;profileView()
local t=guideModel:tutorial();check(t and t.Id=='Upgrade','upgrade actual');local dealer=if t.Target=='OwnAquariumContractor' or t.Target=='OwnBuildTerminal' then 'AquariumContractor' elseif t.Target=='FrameEngineer' then 'FrameEngineer' else 'UtilityDealer';guideModel:setContext({OwnPlot=true,NearBuild=true,NearForge=true,NearDock=true});local upgradeGuide=guideModel:guidance('Touch',now,C);check(upgradeGuide and upgradeGuide.Kind=='World' and upgradeGuide.Target=='Merchant' and upgradeGuide.TargetId==dealer,'upgrade guides exact world dealer');guideModel:setContext({OwnPlot=true,NearMerchantId=dealer});upgradeGuide=guideModel:guidance('Touch',now,C);check(upgradeGuide and upgradeGuide.Widget=='Primary' and guideModel:primary(now).Action=='Merchant:Open','near dealer guides one talk action');check(R.ApplyOwner(tutorialProfile,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'},now),'actual module purchase');profileView();check(guideModel:tutorial()==nil and guideModel:guidance('Touch',now,C)==nil,'complete clears all tutorial arrows')
-- Actual research/event session fields, global own reward/settings and exact physical permissions.
do
 local W=require('../src/overhaul_world/WorldConfig');local Research=require('../src/aquarium/ResearchProgressionService')
 local badResearch={WorldSessionId='wrong',OwnerUserId=13,PlotGeneration=1,VehicleGeneration=1,Revision=1,Sites={}};check(not guideModel:research(badResearch,W,now),'stale research rejected')
 tutorialProfile.Tier=3;profileView();local v=vstate('Flight');local point=W.DeepSurveyPoint;v.Position=V3.new(point.X,point.Y,point.Z);v.WaterType='Freshwater';v.Velocity=V3.zero
 local aquarium={GetAdmission=function()return {PlotId='Plot01',Generation=1}end,GetOwnerState=function()return guideModel.Private end};local vehicle={GetState=function()return guideModel.Vehicle end,GetPlotGeneration=function()return 1 end,IsActive=function()return true end}
 local service=Research.new({Aquarium=aquarium,Vehicle=vehicle,World=W,WorldId='guideWorld',Now=function()return now end,Spawn=function()end});service:Step({13});local good=assert(service:Snapshot(13));check(guideModel:research(good,W,now),'actual producer research');check(guideModel:nearResearch(now).Id=='DeepGrottoSurvey','actual current nearby survey');check(guideModel:nearResearch(now+3)==nil,'expired survey cannot advertise');local stale=table.clone(good);stale.Revision-=1;check(not guideModel:research(stale,W,now),'old research rev');check(guideModel:worldEvent({WorldSessionId='guideWorld',Phase='Idle',Revision=1},W,now),'world event idle');check(not guideModel:worldEvent({WorldSessionId='old',Phase='Idle',Revision=99},W,now),'wrong world event');service:Destroy()
end
check(guideModel:canOwnerAction('ClaimDailyReward'),'global private daily reward');check(guideModel:canOwnerAction('UpdatePreferences'),'global private preference');check(not guideModel:canOwnerAction('Sell'),'no field sell');vstate('Docked');guideModel:setContext({OwnPlot=true,NearTankId='TankStarterA'});check(not guideModel:canOwnerAction('Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterB'}),'wrong physical tank denied');check(guideModel:canOwnerAction('Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterA'}),'exact physical tank allowed')
for _,size in ipairs(sizes)do for _,input in ipairs({'Keyboard','Gamepad','Touch'})do local layout=L.layout(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},input,'Flight');local cue=L.tutorialPointer(layout,'Primary',{Objective=true,Wallet=true,Index=true,More=true,Region=true,Primary=true,Status=true,Pods=true,LeftStick=layout.Touch,RightStick=layout.Touch});if cue then check(L.inside(cue,layout.Safe),'pointer safe');check(not L.overlap(cue,layout.Primary),'pointer does not cover action')end end end
local timed={Phase='AIM',WindowActive=true,CaptureDeadline=108,WindowDuration=8};local meter=U.captureTimer(timed,104);check(meter and meter.Remaining==4 and meter.Ratio==.5 and meter.Label=='4s','actual timer half');check(U.captureTimer(timed,110).Remaining==0,'timer clamps zero, does not invent success');check(U.captureTimer({Phase='AIM',WindowActive=false,CaptureDeadline=108,WindowDuration=8},104)==nil,'no inactive window');check(U.captureTimer({Phase='TETHER',WindowActive=true,CaptureDeadline=108,WindowDuration=8},104)==nil,'boss independent tether timer');check(U.captureTimer({Phase='AIM',WindowActive=true,CaptureDeadline=0/0,WindowDuration=8},104)==nil,'invalid timer rejected')
-- Crash and Garage share no client-granted movement/local rewards.
local crash=U.new(7);crash:setSession('session');crash:vehicle(vehicle(10,'Flight'));check(crash:capture(cap),'precrash target')
local crashed=vehicle(11,'Crash');crashed.Hull=0;crashed.CrashSequence=1;crashed.LastRecovery='Crash';crashed.CrashEndsAt=24
check(crash:vehicle(crashed) and crash:mode()=='Crash','real crash accepted');check(crash.Capture==nil and not crash:capture(cap),'crash clears capture and rejects late packets');check(not crash:primary(22).Enabled and not crash:open('Settings'),'crash blocks controls/modal');check(not crash:vehicle(vehicle(10,'Flight')),'old vehicle cannot revive crash')
local safeDock=vehicle(12,'Docked');safeDock.LastRecovery='Crash';safeDock.CrashSequence=1;check(crash:vehicle(safeDock) and crash:primary(25).Action=='Board','normal board after actual dock')
local garage=U.new(7);garage:setSession('session');garage:vehicle(vehicle(1,'Docked'));local garageState=table.clone(state);garageState.Tutorial={Completed=true};garage:profile(garageState);garage:setContext({NearHarbor=true})
check(not garage:canOwnerAction('BuyFrame',{FrameId='MANTA-02'}) and not garage:open('Hangar'),'direct harbor upgrade/menu denied');check(garage:cycleFrame(1)=='MANTA-02' and garage:cycleFrame(-1)=='GUPPY-01' and garage:cycleFrame(-1)=='KRAKEN-04','wrap arrow carousel')
local function merchantDto(rev,id,expiry) return {WorldSessionId='session',OwnerUserId=7,Generation=1,PlotId='Plot01',Revision=rev,Accepted=true,ActiveMerchantId=id,NearMerchantId=id,MerchantExpiresAt=expiry or 200} end
local categories={FrameDealer={'BuyFrame','SelectFrame'},FrameEngineer={'LevelFrame','PromoteFrame'},UtilityDealer={'BuyModule','EquipModule','RemoveModule'},GearDealer={'UpgradeWeapon'},AquariumContractor={'BuyAccreditation','BuyRoom','BuyTank','RemoveTank','BuyDecoration','RotateDecoration','RemoveDecoration'}}
garage:setContext({NearMerchantUnavailableId='FrameDealer'});check(not garage:nearMerchant('FrameDealer') and garage:primary(100).Label=='MERCHANT LOADING' and not garage:primary(100).Enabled,'missing actual R15 merchant clearly disabled');local revMerchant=0;for _,id in ipairs({'FrameDealer','FrameEngineer','UtilityDealer','GearDealer','AquariumContractor'})do
 if id=='AquariumContractor' then garage:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true})end
 garage:setContext({OwnPlot=id=='AquariumContractor',NearMerchantId=id});check(not garage:canOwnerAction(categories[id][1],{}),'near only cannot grant '..id);revMerchant+=1;check(garage:merchantState(merchantDto(revMerchant,id),100),'exact merchant lease '..id);check(garage:open(U.MerchantPanels[id]),'exact panel '..id)
 for other,actions in pairs(categories)do for _,action in ipairs(actions)do local payload=if action=='UpgradeWeapon'then {ItemId=garage.Private.Gear.Loadouts['GUPPY-01'].Slot1}else {};check(garage:canOwnerAction(action,payload)==(id==other),'category '..id..' exclusive '..action)end end
 for _,retired in ipairs({'BuyWeapon','EquipWeapon','RemoveWeapon'})do check(not garage:canOwnerAction(retired,{}),'retired fixed action denied even with real merchant lease '..retired)end
 check(not garage:canOwnerAction('UpgradeWeapon',{ItemId='not-assigned'}),'unassigned upgrade denied')
 for other,panel in pairs(U.MerchantPanels)do if other~=id then check(not garage:open(panel),'cross category modal denied '..panel)end end;garage:open(nil)
 garage:setContext({OwnPlot=id=='AquariumContractor'});check(not garage:canOwnerAction(categories[id][1],{}),'leaving near denies same lease')
end
garage:setContext({OwnPlot=true,NearExpansionRoomId='ReefWing',NearExpansionTankId='TankStarterC'});check(not garage:canOwnerAction('BuyRoom',{RoomId='ReefWing'}) and not garage:canOwnerAction('BuyTank',{TankId='TankStarterC'}),'physical pads display not spend');check(garage:primary(100).Action=='Guide:Merchant' or garage:tutorial()~=nil,'pad route contextual')
local wrong=merchantDto(99,'AquariumContractor');wrong.WorldSessionId='wrong';check(not garage:merchantState(wrong,100),'wrong world fails');wrong=merchantDto(99,'AquariumContractor');wrong.Generation=2;check(not garage:merchantState(wrong,100),'wrong generation fails');wrong=merchantDto(99,'AquariumContractor');wrong.PlotId='Plot02';check(not garage:merchantState(wrong,100),'same generation wrong physical plot fails');check(not garage:merchantState(merchantDto(1,'FrameDealer'),100),'stale prior dealer fails')
garage:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'});garage:setMerchantClock(201);check(not garage:canOwnerAction('BuyRoom',{}),'expired lease fails closed');revMerchant+=1;garage:merchantState(merchantDto(revMerchant,'AquariumContractor',250),202);check(garage:canOwnerAction('BuyRoom',{}),'actual refreshed lease');garage:vehicle(vehicle(2,'Flight'));check(not garage:canOwnerAction('BuyRoom',{}) and not garage:open('Build'),'undocked invalidates route');garage:vehicle(vehicle(3,'Docked'));check(not garage:canOwnerAction('BuyRoom',{}),'old lease cannot revive on return')
for _,size in ipairs({{390,844},{844,390},{1366,768}})do local l=L.layout(size[1],size[2],{},'Touch','Crash');check(L.inside(l.Crash,l.Safe) and l.Primary==nil,'crash caption safe alone')end
local trip=U.new(7);trip:setSession('session');local actualTrip=vehicle(21,'Flight');actualTrip.ExpeditionId='actual-trip-A';trip:vehicle(actualTrip);local present=table.clone(cap);present.SessionId='actual-trip-A';present.ExpeditionId='actual-trip-A';present.ActionScope=actionScope(actualTrip);check(trip:capture(present),'canonical accepted expedition ID');local nextTrip=vehicle(22,'Flight');nextTrip.ExpeditionId='actual-trip-B';check(trip:vehicle(nextTrip) and not trip:capture(present) and trip.Capture==nil,'new trip clears old capture even on same vehicle generation')
check(U.exactCoins(1234567890)=='123,456,789,000' and U.coins(1234567890)=='123.5B','exact confirmation vs compact wallet');-- Real durable crash escrow, exact quoted 10% and no optimistic mutation.
local cp=Profile.New(7,100);cp.Coins=153;local exp='session:7:2:trip:1'
check(R.SecureSpecimen(cp,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',101,nil,exp),'actual sealed expedition fish')
local before=R.View(cp,102);check(before.PodFishCount==1 and before.PodMassKg>0,'actual individual fish and mass')
local okEsc,row=R.PrepareCrashCargo(cp,'Escrow_7_1',exp,103);check(okEsc and row.Count==1 and row.Cost==16,'real fixed crash quote')
local offered=R.View(cp,104);offered.Generation=1;offered.PlotId='Plot01';local rr=U.new(7);rr:setSession('session')
local post=vehicle(23,'Docked');post.DockBusy=true;post.CrashRecoveryPending=true;post.CrashRecoveryId='Escrow_7_1';post.LastRecovery='Crash';post.CanBoard=false;rr:vehicle(post);rr:profile(offered)
check(rr:mode()=='Recovery' and rr:crashOffer().Cost==16,'exact recovered carrier + escrow')
check(not rr:primary(104).Enabled and not rr:open('Hangar'),'no launch or other modal during recovery')
check(not rr:canOwnerAction('ResolveCrash',{EscrowId='stale',Choice='Recover'}),'wrong escrow rejected')
check(rr:canOwnerAction('ResolveCrash',{EscrowId='Escrow_7_1',Choice='Recover'}),'real recover choice')
local request=rr:beginOwner('ResolveCrash',{EscrowId='Escrow_7_1',Choice='Recover'},'recoverReq')
check(request and rr.Private.Coins==153 and rr.Private.CrashRecovery.Count==1,'no optimistic debit/restore')
check(rr:receipt({Ok=false,Reason='SavePending',RequestId='recoverReq',Sequence=request.Sequence}) and rr:retryOwner()==request,'same recovery retry only')
local recovered,result=R.ResolveCrash(cp,'Escrow_7_1','Recover',105);check(recovered and result.Count==1 and result.CoinsSpent==16,'actual confirmed recovery and 10% fee')
local after=R.View(cp,106);after.Generation=1;after.PlotId='Plot01';check(rr:receipt({Ok=true,RequestId='recoverReq',Sequence=request.Sequence,Result=result,State=after}) and rr.Private.Coins==137 and rr.Private.CrashRecovery==nil,'authoritative receipt state')
check(rr:mode()=='Recovery','wait for recovered carrier clearance')
post=vehicle(24,'Docked');post.CanBoard=true;rr:vehicle(post);check(rr:mode()=='Dock' and rr:primary(106).Enabled,'after confirmed durable recovery board available')
local poor=Profile.New(7,100);poor.Coins=0;local exp2='session:7:2:trip:2';check(R.SecureSpecimen(poor,'PEBBLEFIN','Small','GUPPY-01',1,'Perfect',101,nil,exp2),'poor actual catch');check(R.PrepareCrashCargo(poor,'Escrow_poor',exp2,102),'poor escrow')
local poorView=R.View(poor,103);poorView.Generation=1;rr=U.new(7);rr:setSession('session');rr:profile(poorView);post=vehicle(25,'Docked');post.CrashRecoveryPending=true;post.DockBusy=true;post.CrashRecoveryId='Escrow_poor';rr:vehicle(post)
check(not rr:canOwnerAction('ResolveCrash',{EscrowId='Escrow_poor',Choice='Recover'}) and rr:canOwnerAction('ResolveCrash',{EscrowId='Escrow_poor',Choice='Leave'}),'unaffordable recover, free leave remains')
local lost,lostReceipt=R.ResolveCrash(poor,'Escrow_poor','Leave',104);check(lost and lostReceipt.Count==1 and lostReceipt.CoinsSpent==0 and poor.Coins==0,'only current escrow lost, free')
for _,size in ipairs(sizes)do for _,device in ipairs({'Keyboard','Touch','Gamepad'})do local l=L.layout(size[1],size[2],{},device,'Recovery');check(L.inside(l.Recovery,l.Safe) and l.Objective==nil,'decision isolated and safe')end end
-- Actual expanded aquarium quote remains optional and physically owned.
local ap=Profile.New(7,100);ap.Coins=18000;ap.Aquarium.LifetimeVisitors=1800;ap.Aquarium.Level=5;ap.Aquarium.XP=2200
for _,room in ipairs({'StarterHall','ReefWing','RiverGallery','BrineGallery','DeepDome'})do ap.Aquarium.Rooms[room]=true;for _,tank in ipairs(C.Rooms[room].Tanks)do ap.Aquarium.Tanks[tank]=Profile.Copy(C.Tanks[tank])end end
for i,row in ipairs({{'PEBBLEFIN','TankStarterA'},{'DARTFIN','TankStarterB'},{'BRISTLEBACK','TankReefA'},{'NEEDLEFIN','TankBrineA'}})do local id='Specimen_7_'..i;local sp,tankId=row[1],row[2];ap.Specimens[id]={Id=id,SpeciesId=sp,SizeClass='Standard',Count=1,Quality='Secure',Location='Exhibited',TankId=tankId,CapturedAt=100,MassGrams=C.SpecimenMassGrams(sp,'Standard',1)};ap.Aquarium.Tanks[tankId].SpecimenId=id;ap.FishIndex[sp]={FirstAt=100,BestSize='Standard',Count=1};ap.FirstExhibits[sp]=true end;ap.NextSpecimen=5
local av=R.View(ap,100);av.Generation=1;av.PlotId='Plot01';check(av.Aquarium.AccreditationView.CanBuy and av.Aquarium.AccreditationView.Cost==18000,'actual earned accreditation exact price')
local am=U.new(7);am:setSession('session');am:vehicle(vehicle(1,'Docked'));am:profile(av);am:viewPlot({PlotId='Plot01',Generation=1,OwnerUserId=7,Occupied=true});am:setContext({OwnPlot=true});check(not am:canOwnerAction('BuyAccreditation',{ExpectedTier=1}),'must approach own station')
am:setContext({OwnPlot=true,NearRegister=true});check(not am:canOwnerAction('BuyAccreditation',{ExpectedTier=1}),'register not contractor');am:setContext({OwnPlot=true,NearMerchantId='AquariumContractor'});check(am:merchantState(merchantDto(1,'AquariumContractor'),100),'actual contractor lease for upgrade');local acr=am:beginOwner('BuyAccreditation',{ExpectedTier=1},'accr');check(acr and am.Private.Coins==18000,'exact owner quote, no optimistic debit')
local okGrowth,res=R.ApplyOwner(ap,'BuyAccreditation',{ExpectedTier=1},101);check(okGrowth and res.CoinsSpent==18000 and ap.Aquarium.Accreditation==1,'actual accreditation mutation confirmed')
check(U.exactCoins(1e12)=='100,000,000,000,000' and U.coins(1e12)=='100.0T','full configured currency cap display')
-- Every actual stored specimen stays accessible with at most 12 native
-- previews per page (including the 1000-record safety cap).
local many={Specimens={}}
for i=1,C.SpecimenCap do local id='Specimen_7_'..i;many.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Standard',Location=if i%2==0 then 'Stored' else 'Exhibited',Count=1}end
local visited={};local first=U.animalPage(many,'All',1)
check(first.Total==1000 and first.Pages==84 and #first.Items==12,'1000-record collection bounded first page')
for i=1,first.Pages do local page=U.animalPage(many,'All',i);check(#page.Items<=U.AnimalPageSize and page.Page==i,'finite preview page');for _,e in ipairs(page.Items)do check(not visited[e.Id],'no duplicate specimen across pages');visited[e.Id]=true end end
local total=0;for _ in pairs(visited)do total+=1 end;check(total==1000,'all real specimens accessible')
local selected=U.animalPage(many,'Stored',1,'Specimen_7_998');local saw=false;for _,e in ipairs(selected.Items)do if e.Id=='Specimen_7_998' then saw=true end end;check(saw and selected.Selected=='Specimen_7_998' and selected.Total==500,'stable selected specimen and filter')
check(U.animalPage(many,'Pod',99,'Specimen_7_1').Selected==nil and #U.animalPage(many,'Pod',99).Items==0,'removed/mismatched filter selection clears')
-- Per-slot monotonic public DTOs use real registry reserve/activation/release
-- and service public projection; vacancy is a positive new generation.
local Registry=require('../src/aquarium/PlotRegistry');local Service=require('../src/aquarium/AquariumService')
local reg=Registry.new(6);local owners={};local sv=setmetatable({Plots=reg,Clock=function()return 100 end,Store={PublicView=function(_,uid,now)local p=owners[uid];return p and R.PublicPlotView(p,100,now)end}},{__index=Service})
for _,uid in ipairs({11,12})do local pp=Profile.New(uid,90);pp.Aquarium.Name='Owner '..uid;owners[uid]=pp end
local pub=U.new(7);pub:setSession('session');check(pub:plotList(sv:GetPublicPlotList()) and #pub.PublicPlots==6,'actual six empty slots')
local ok,reserve=reg:Reserve(11);check(ok,'reserve actual slot');local reserveList=sv:GetPublicPlotList();check(pub:plotList(reserveList) and not pub.PublicPlots[1].Occupied,'actual reserved vacancy')
check(reg:Activate(11,reserve.Generation),'activate same gen');local readyList=sv:GetPublicPlotList();check(pub:plotList(readyList) and pub.PublicPlots[1].OwnerUserId==11,'same-generation ready row accepted')
pub:plotList(reserveList);check(pub.PublicPlots[1].OwnerUserId==11 and pub.PublicPlots[1].Occupied,'stale same-gen reserved row cannot erase active owner')
owners[11].Revision=2;owners[11].Aquarium.Name='Renamed';check(pub:plotList(sv:GetPublicPlotList()),'new actual public revision');pub:plotList(readyList);check(pub.PublicPlots[1].Name=='Renamed','older same-generation revision cannot regress public name')
check(pub:viewPlot(pub.PublicPlots[1]),'actual viewed current row');check(not pub:viewPlot(readyList[1]),'old direct visit revision rejected')
check(reg:Release(11,reserve.Generation),'actual released generation');local emptyList=sv:GetPublicPlotList();check(pub:plotList(emptyList) and not pub.PublicPlots[1].Occupied and not pub.PublicPlots[1].OwnerUserId,'real newer vacancy accepted');pub:plotList(readyList);check(not pub.PublicPlots[1].Occupied,'late released owner cannot return')
local ok2,res2=reg:Reserve(12);check(ok2 and reg:Activate(12,res2.Generation),'second actual owner');check(pub:plotList(sv:GetPublicPlotList()) and pub.PublicPlots[1].OwnerUserId==12,'new actual owner accepted')
local wrong=table.clone(pub.PublicPlots[1]);wrong.OwnerUserId=11;wrong.Revision=999;check(not pub:plotList({wrong}) and pub.PublicPlots[1].OwnerUserId==12,'same generation impossible owner change rejected')
local wrongSession=sv:GetPublicPlotList();wrongSession.SessionId='other-world';check(not pub:plotList(wrongSession),'wrong public list session rejected')
pub:setSession('new-world');check(pub:plotList(reserveList) and not pub.PublicPlots[1].Occupied,'new world resets monotonic plot state')
local nav=U.new(7);nav:setSession('session');check(not nav:mapAvailable() and not nav:open('Map'),'no Map before actual carrier')
nav:vehicle(vehicle(100,'Docked'));check(nav:mapAvailable() and nav:open('Map'),'home map permitted');nav:open(nil)
nav:vehicle(vehicle(101,'Flight'));check(nav:mapAvailable(),'flight map available')
local captureMap=table.clone(aim);captureMap.ServerTime=108;captureMap.WindowActive=true;captureMap.CaptureDeadline=116;check(nav:capture(captureMap) and not nav:mapAvailable() and not nav:open('Map'),'timed capture cannot accidentally open map')
local terminalMap=vehicle(102,'Crash');terminalMap.Hull=0;check(nav:vehicle(terminalMap) and not nav:mapAvailable(),'crash map blocked')
-- Actual supported landscape core HUD geometry incl largest text/cargo,
-- notch and ordinary/skill visibility sets. Check true action lanes, not
-- hidden alternate controls such as Sonar vs AimToggle.
do
 local cases={{844,390,{Left=4,Right=4,Top=36,Bottom=12}},{720,320,{Left=4,Right=4,Top=36,Bottom=12}},{640,360,{Left=4,Right=4,Top=36,Bottom=12}},{640,360,{Left=40,Right=44,Top=36,Bottom=20}},{932,430,{Left=4,Right=4,Top=36,Bottom=12}},{1024,600,{Left=4,Right=4,Top=36,Bottom=12}}}
 local function noOverlap(m,keys,label)
  for i,k in ipairs(keys)do local a=m[k];if a then check(L.inside(a,m.Safe),label..' '..k..' inside');for j=i+1,#keys do local b=m[keys[j]];if b then check(not L.overlap(a,b),label..' '..k..' overlaps '..keys[j])end end end end
 end
 for _,case in ipairs(cases)do for _,giant in ipairs({false,true})do
  local m=L.layout(case[1],case[2],case[3],'Touch','Flight',{GiantCargo=giant});local label=case[1]..'x'..case[2]..' giant='..tostring(giant)
  check(m.VoyageHud and m.MapMini and m.MapMini.W>=72 and m.Map==nil,label..' visible single mini');check(m.Objective==nil and m.Region==nil,label..' no voyage banner')
  check(m.DirectAttacks and not m.Attack and m.Weapon1.W>=72 and m.Weapon1.H>=72 and m.Weapon2.W>=72 and m.Weapon2.H>=72 and m.Primary.W>=56 and m.Primary.H>=56,label..' two large direct slot controls');if m.StyleB then check(m.Weapon2.X+m.Weapon2.W<=m.Rise.X and m.Weapon1.X+m.Weapon1.W<=m.Weapon2.X and m.Primary.X+m.Primary.W<=m.RightStick.X and m.Weapon1.Y+m.Weapon1.H+10<=m.Primary.Y and m.Secondary.X>=m.LeftStick.X+m.LeftStick.W,label..' staggered two-row right-thumb island')else check(m.Weapon2.X+m.Weapon2.W<=m.RightStick.X and m.Weapon1.X+m.Weapon1.W<=m.Weapon2.X and m.Primary.X+m.Primary.W<=m.Weapon1.X and m.Secondary.X>=m.LeftStick.X+m.LeftStick.W,label..' adjacent right-thumb action lane') end
  check(m.Status.W>=132 and m.Pods.H>=(if giant then 48 else 32),label..' transparent readable instrument geometry')
  for _,key in ipairs({'Map','Journal','Index','Cargo','Wallet','More'})do check(m[key]==nil,label..' mobile rail and voyage clutter removed '..key)end;check(m.Status.X==m.Safe.X+3 and m.Status.Y==m.Safe.Y+3 and m.Pods.Y+m.Pods.H<=m.RollLeft.Y and m.RollLeft.Y+m.RollLeft.H<=m.LeftStick.Y,label..' status group close to true safe corner and clear of movement/roll')
  check(m.MapMini.X+m.MapMini.W==m.Safe.X+m.Safe.W-3 and m.MapMini.Y==m.Safe.Y+3,label..' minimap close to true safe corner')
  check(m.RollLeft.X==m.LeftStick.X and m.RollRight.X-m.RollLeft.X-m.RollLeft.W>=10 and m.RollRight.X+m.RollRight.W<m.Secondary.X,label..' left roll group separate from core action lane')
  check(m.Rise.X>=m.RightStick.X-m.Rise.W and m.Dive.X-m.Rise.X-m.Rise.W>=10 and m.Rise.Y+m.Rise.H<=m.RightStick.Y,label..' right depth controls above look')
  if m.StyleB then check(m.Sonar.X+m.Sonar.W+10<=m.Secondary.X and m.Secondary.X+m.Secondary.W+10<=m.Primary.X and m.Ability.X+m.Ability.W+10<=m.Weapon1.X,label..' dedicated lower utility and upper attack/ability lanes')else check(m.Sonar.X==math.floor(m.Primary.X+(m.Primary.W-m.Sonar.W)*.5+.5)and m.Ability.X>=m.Sonar.X+m.Sonar.W+10 and m.Ability.X+m.Ability.W<m.Rise.X-10,label..' separate scan/ability lane') end
  if m.StyleB then check(m.Weapon1.Y==m.Weapon2.Y and m.Weapon2.X-m.Weapon1.X-m.Weapon1.W>=10 and m.RightStick.X-m.Primary.X-m.Primary.W>=10,label..' separated uniform large upper attack row')else check(m.Weapon1.X-m.Primary.X-m.Primary.W>=10 and m.Weapon2.X-m.Weapon1.X-m.Weapon1.W>=10 and m.RightStick.X-m.Weapon2.X-m.Weapon2.W>=10,label..' spacious full-size primary attacks') end;for _,key in ipairs({'FlightMenu','Secondary','Sonar','Weapon1','Weapon2','Ability','Rise','Dive','RollLeft','RollRight'})do check(m[key].W>=44 and m[key].H>=44,label..' '..key..' hit')end
  noOverlap(m,{'Journal','Index','Cargo','More','Wallet','MapMini','Target','Status','Pods','Primary','Attack','Secondary','Sonar','Weapon1','Weapon2','Ability','LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'},label)
  local skill=L.layout(case[1],case[2],case[3],'Touch','Capture',{Challenge=true,GiantCargo=giant});check(skill.Challenge and skill.Challenge.H>=52 and skill.Challenge.H<=62 and skill.MapMini==nil and skill.Attack==nil and not skill.FlightMenu,label..' actual skill lane');check(skill.Secondary.W>=56 and skill.Primary.W>=44 and skill.Primary.H>=44 and skill.Primary.H==skill.Secondary.H and skill.Primary.Y==skill.Secondary.Y,label..' aligned full cancel and hold')
  noOverlap(skill,{'Journal','Index','Cargo','More','Wallet','Status','Pods','LeftStick','RightStick','Rise','Dive','RollLeft','RollRight','Primary','Secondary','Challenge'},label..' skill')
 end end
 for _,input in ipairs({'Keyboard','Gamepad'})do for _,size in ipairs({{640,360},{720,320},{1366,768},{1920,1080}})do
  local m=L.layout(size[1],size[2],{Left=4,Right=4,Top=36,Bottom=12},input,'Flight');check(m.VoyageHud and m.UniformActions and m.DirectAttacks and m.Weapon1.W>=44 and m.MapMini and m.Region==nil and m.Objective==nil and m.Attack==nil and m.More==nil and m.Wallet==nil and m.Map==nil,'desktop uniform contextual actions and automatic mini lane')
  for _,id in ipairs({'Primary','Secondary','Sonar','Weapon1','Weapon2','Ability'})do check(m[id].W==m.Weapon1.W and m[id].H==m.Weapon1.H and m[id].W==m[id].H,input..' uniform square '..id)end
  noOverlap(m,{'Map','Journal','Index','Cargo','More','Wallet','MapMini','Target','Status','Pods','Primary','Attack','Secondary','Sonar','Weapon1','Weapon2','Ability'},input..' modern')
  local packed=L.packDesktopGear(m,{Sonar=true,Ability=true});check(packed.Sonar.X+packed.Sonar.W+m.DesktopGearRow.Gap==packed.Ability.X and packed.Ability.X+packed.Ability.W==m.DesktopGearRow.Right and packed.Weapon1==nil,'only actual secondary tools packed adjacent');check(L.inside(packed.Sonar,m.Safe) and L.inside(packed.Ability,m.Safe),'packed desktop safe');local chart=L.modal(size[1],size[2],{},'Map',{ChartMenu=true});check(chart.ChartMenu.W>=44 and not L.overlap(chart.Title,chart.ChartMenu)and not L.overlap(chart.Close,chart.ChartMenu),'actual chart header Menu no overlap')
 end end
end
print('overhaul UI checks',n)
