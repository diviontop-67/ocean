--!nonstrict
-- Actual canonical server rule/view inputs, no GUI or native Studio claims.
-- This Wave2 helper is pure presentation and never mutates owner state.
local R=require('../src/overhaul_ui/OverhaulUICollectionViewRules')
local C=require('../src/aquarium/AquariumCatalog')
local Rules=require('../src/aquarium/AquariumRules')
local P=require('../src/aquarium/AquariumProfile')
local n=0
local function check(v,msg)n+=1;assert(v,msg or tostring(n))end
local function eq(a,b,msg)check(a==b,(msg or '')..' got '..tostring(a)..' expected '..tostring(b))end
local function same(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end
 return true
end
for i=0,6000 do
 local a=assert(R.Rate(i));eq(a.PerMinute,i);eq(a.PerSecond,i/60);eq(a.Approximate,i%3~=0)
 local printed=tonumber((a.SecondsLabel:gsub('[~,]',''):gsub(' Coins/s$','')))
 check(printed and math.abs(printed-i*100/60)<=.005000001,'rate conversion label')
 check(a.Text:find(a.MinuteLabel,1,true)~=nil and a.MinuteLabel:sub(-4)=='/min','exact minute beside fractional display')
end
eq(R.Rate(0).Text,'0 Coins/s (0/min)');eq(R.Rate(3).Text,'5 Coins/s (300/min)')
eq(R.Rate(4).Text,'~6.67 Coins/s (400/min)');eq(R.Rate(6).Text,'10 Coins/s (600/min)')
eq(R.Rate(60).Text,'100 Coins/s (6,000/min)');eq(R.Rate(1200).Text,'2,000 Coins/s (120,000/min)')
eq(R.Rate(1e12).MinuteLabel,'100,000,000,000,000/min')
local hostileNumbers:{any}={-1,1.5,1e12+1,math.huge,-math.huge,0/0,'4',false,{}}
for _,bad in ipairs(hostileNumbers)do eq(R.Rate(bad),nil)end;eq(R.Rate(nil),nil)
local uid=7;local now=1798317600
local p=P.New(uid,now);p.Generation=7;p.PlotId='Plot01';p.Tutorial.Skipped=true
local function view()return Rules.View(p,now+100)end
local function scope(near)
 return {OwnerUserId=uid,Generation=p.Generation,PlotId=p.PlotId,Mode='Aquarium',OwnPlot=true,NearTankId=near}
end
local function tc(v,id,near)return R.TankContext(v,id,scope(near),C)end
local function inc(v,id)return R.Income(v,id,C)end
local function catch(sp,size,frame,count,hist,trip)
 if frame then p.OwnedFrames[frame]=p.OwnedFrames[frame] or P.Copy(p.OwnedFrames['GUPPY-01']);p.ActiveFrame=frame end
 local ok,receipt=Rules.SecureSpecimen(p,sp,size,p.ActiveFrame,count or 1,'Secure',now+1,hist,trip)
 check(ok,'genuine fixture secure '..tostring(receipt));return receipt.SpecimenId
end
local trip1='fixture:7:3:trip:1';local a=catch('PEBBLEFIN','Standard',nil,1,nil,trip1);local b=catch('PEBBLEFIN','Small',nil,1,nil,trip1)
local d=view();local save=P.Copy(d)
eq(inc(d,a).Status,'NotDisplayed');eq(inc(d,a).PerMinute,0);eq(tc(d,a,'TankStarterA').Reason,'UnloadFirst')
check(tc(d,a,'TankStarterA').ExhibitHereTankId==nil and #tc(d,a,'TankStarterA').AvailableTankIds==0,'sealed read-only')
check(same(d,save),'pure read-only')
check(Rules.Unload(p,now+2,trip1));d=view()
eq(tc(d,a,nil).Status,'ApproachTank');eq(tc(d,a,nil).GuideTankId,'TankStarterA')
eq(tc(d,a,'TankStarterA').ExhibitHereTankId,'TankStarterA');eq(tc(d,a,'TankStarterB').ExhibitHereTankId,'TankStarterB')
eq(tc(d,a,'TankStarterC').NearReason,'TankUnavailable','locked optional tank not guessed')
eq(#tc(d,a,'TankStarterA').AvailableTankIds,2)
for _,key in ipairs({'OwnerUserId','Generation','PlotId','OwnPlot','Mode'})do
 local stale=scope('TankStarterA');stale[key]=if type(stale[key])=='number'then stale[key]+1 elseif type(stale[key])=='boolean'then false else 'foreign'
 local r=R.TankContext(d,a,stale,C);eq(r.Status,'ReadOnly');eq(r.ExhibitHereTankId,nil);eq(r.GuideTankId,nil);check(not r.ManageHere)
end
local busy=scope('TankStarterA');busy.Busy=true;eq(R.TankContext(d,a,busy,C).Status,'Busy');eq(R.TankContext(d,a,nil,C).Status,'ReadOnly')
local function preview(x)return R.DisplayPreview(x,a,tc(x,a,'TankStarterA'),C)end
-- Latest intentional catalogue rebalance: Standard Pebblefin 53 whole units, UI denomination 100.
eq(d.Specimens[a].SaleCoins, C.SchoolSaleCoins('PEBBLEFIN','Standard',1,nil))
eq(d.Specimens[a].SaleCoins*100,5300)
eq(preview(d),'Display · est. aquarium gain +10 Coins/s (base)')
local limited=P.Copy(d);limited.Aquarium.RoomFlowCap=0
eq(preview(limited),'Visitor limit reached · +0 Coins/s')
limited.Aquarium.Construction={PublicTanks={}}
eq(preview(limited),'Private tank · open to visitors to earn')
eq(R.DisplayPreview(d,a,R.TankContext(d,a,busy,C),C),nil)
check(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=a,TankId='TankStarterA'},now+3),'actual owner exhibit')
d=view();local forecast=Rules.Forecast(p,now+100,true);local income=inc(d,a)
eq(preview(d),nil)
local trial=P.Copy(p);local earned,visits=Rules.Accrue(trial,now+63)
eq(visits,1);eq(earned*100,600);eq(income.Text,'Est. base income: 10 Coins/s (600/min)')
eq(income.Status,'Displayed');eq(income.TankId,'TankStarterA');eq(income.PerMinute,forecast.EstimatedCoinsPerMin[a]);eq(income.PerSecond,forecast.EstimatedCoinsPerMin[a]/60);eq(income.PoolCoinsPerMin,forecast.CoinsPerMin)
check(income.Text:find('Est. base income:',1,true)and income.Text:find('Coins/s',1,true)and income.Text:find('/min',1,true),'rate not unlabeled or promised payout')
eq(tc(d,a,'TankStarterA').Status,'ManageHere');check(tc(d,a,'TankStarterA').ManageHere)
eq(tc(d,a,nil).GuideTankId,'TankStarterA');eq(tc(d,a,nil).Status,'ApproachExhibit')
eq(tc(d,a,'TankStarterB').Status,'ExhibitHere');eq(tc(d,a,'TankStarterB').ExhibitHereTankId,'TankStarterB','actual move to free tank')
eq(tc(d,b,'TankStarterA').NearReason,nil);eq(tc(d,b,'TankStarterA').ExhibitHereTankId,'TankStarterA')
eq(tc(d,b,'TankStarterB').ExhibitHereTankId,'TankStarterB')
check(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=b,TankId='TankStarterB'},now+4),'actual second exhibit');d=view()
local oldIncome=inc(d,a);local pool=Rules.Forecast(p,now+100,true).CoinsPerMin
eq(oldIncome.PerMinute+inc(d,b).PerMinute,pool,'real capped integer apportionment, no duplicate income')
local pass=P.Copy(d);pass.MoneyBenefit={Status='Owned',Multiplier=2};pass.Specimens[a].SalePreviewCoins=80
eq(inc(pass,a).PerMinute,oldIncome.PerMinute,'sale and pass are not base exhibit flow')
local noEstimate=P.Copy(d);noEstimate.Specimens[a].EstimatedCoinsPerMin=nil;eq(inc(noEstimate,a).Status,'EstimateUpdating');eq(inc(noEstimate,a).PerSecond,nil)
noEstimate.Specimens[a].EstimatedCoinsPerMin=noEstimate.Aquarium.CoinsPerMin+1;eq(inc(noEstimate,a).Status,'EstimateUpdating')
noEstimate.Specimens[a].EstimatedCoinsPerMin=0;eq(inc(noEstimate,a).Status,'Displayed');eq(inc(noEstimate,a).PerSecond,0,'actual allocated zero')
noEstimate.Aquarium.CoinsPerMin=nil;eq(inc(noEstimate,a).Status,'EstimateUpdating')
local function inconsistent(fn)
 local bad=P.Copy(d);fn(bad)
 local row=inc(bad,a);eq(row.Status,'Updating');eq(row.PerSecond,nil);eq(row.Badge,nil)
 local tank=tc(bad,a,'TankStarterA');eq(tank.Status,'Updating');eq(tank.GuideTankId,nil);eq(tank.ExhibitHereTankId,nil);check(not tank.ManageHere)
end
inconsistent(function(q)q.Specimens[a].TankId='TankStarterB'end)
inconsistent(function(q)q.Aquarium.Tanks.TankStarterA=nil end)
inconsistent(function(q)q.Aquarium.Rooms.StarterHall=nil end)
inconsistent(function(q)q.Aquarium.Tanks.TankStarterA.WaterType='Saltwater'end)
inconsistent(function(q)q.Aquarium.Tanks.TankStarterA.SizeClass='Apex'end)
inconsistent(function(q)q.Aquarium.Tanks.TankStarterB.SpecimenId=a end)
inconsistent(function(q)q.Specimens[a].Location='Stored'end)
check(Rules.ApplyOwner(p,'Store',{SpecimenId=a},now+5),'actual owner store');d=view()
eq(inc(d,a).Status,'NotDisplayed');eq(inc(d,a).Text,'Income: 0 Coins/s');eq(inc(d,a).Badge,nil)
eq(tc(d,a,'TankStarterA').ExhibitHereTankId,'TankStarterA');eq(#tc(d,a,nil).AvailableTankIds,2)
local staleRate=P.Copy(d);staleRate.Specimens[a].EstimatedCoinsPerMin=999;eq(inc(staleRate,a).PerSecond,0,'stored never earns stale rate')
check(Rules.ApplyOwner(p,'Sell',{SpecimenId=a,Confirm=true},now+6),'actual sale');d=view()
eq(inc(d,a).Status,'Unavailable');eq(tc(d,a,'TankStarterA').Status,'Unavailable','stale selected sold record does not remain actionable')
-- Real mixed school closure and canonical tank purchase. A small member
-- cannot evade the largest member's same server compatibility check.
local trip2='fixture:7:3:trip:2';local schooling=catch('BRISTLEBACK','Small','TORTOISE-03',2,'1/0/1',trip2)
check(Rules.Unload(p,now+7,trip2));d=view()
eq(tc(d,schooling,'TankStarterA').BestSize,'Large');eq(tc(d,schooling,'TankStarterA').Status,'NoCompatibleTank')
eq(tc(d,schooling,'TankStarterA').NearReason,'LargerTankRequired')
check(not Rules.ApplyOwner(p,'Exhibit',{SpecimenId=schooling,TankId='TankStarterA'},now+8),'server agrees largest member')
p.Coins=100000;p.Aquarium.XP=650;p.Aquarium.Level=3
check(Rules.ApplyOwner(p,'BuyRoom',{RoomId='ReefWing'},now+9),'genuine unlocked next habitat')
d=view();eq(tc(d,schooling,'TankStarterA').GuideTankId,'TankReefA');eq(tc(d,schooling,'TankReefA').ExhibitHereTankId,'TankReefA')
check(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=schooling,TankId='TankReefA'},now+10),'genuine compatible school exhibit')
d=view();local school=inc(d,schooling);eq(school.School,true);eq(school.PerMinute,Rules.Forecast(p,now+100,true).EstimatedCoinsPerMin[schooling]);check(school.Text:find('school total',1,true)~=nil and school.Badge~=nil);check(school.CompactText:find('Est. base ',1,true)==1 and school.CompactText:find('school total',1,true)~=nil)
local invalidSchool=P.Copy(d);invalidSchool.Specimens[schooling].SchoolSizes='1/0/0';eq(inc(invalidSchool,schooling).Status,'Unavailable');eq(tc(invalidSchool,schooling,'TankReefA').Status,'Unavailable')
local trip3='fixture:7:3:trip:3';local escrow=catch('PEBBLEFIN','Standard','GUPPY-01',1,nil,trip3)
check(Rules.PrepareCrashCargo(p,'escrow_fixture',trip3,now+11),'actual crash cargo');d=view()
eq(inc(d,escrow).PerSecond,0);eq(tc(d,escrow,'TankStarterA').Reason,'CrashRecoveryRequired');eq(tc(d,escrow,'TankStarterA').ExhibitHereTankId,nil)
-- Canonical all-species/size/water/tank matrix, with synthetic exact
-- accepted-shaped read-only rows for cases that require late-game unlocks.
-- Compare only to the *same* actual authoritative compatibility rule.
local x=P.New(11,now);x.Generation=8;x.PlotId='Plot11'
for tankId,tank in pairs(C.Tanks)do x.Aquarium.Rooms[tank.RoomId]=true;x.Aquarium.Tanks[tankId]=P.Copy(tank)end
local canonCats={'Small','Standard','Large'}
local function matrixScope(near)return {OwnerUserId=11,Generation=8,PlotId='Plot11',Mode='Aquarium',OwnPlot=true,NearTankId=near}end
local cases,coreCases,zebraCases=0,0,0
for speciesId,species in pairs(C.Species)do for _,size in ipairs(canonCats)do
 local schools={{Count=1,Size=size,Histogram=nil}}
 if not species.Apex and speciesId~="ZEBRAANGELFISH" then
  table.insert(schools,{Count=2,Size=size,Histogram=if size=='Small'then '1/0/1'elseif size=='Standard'then '0/1/1'else '1/0/1'})
 end
 for _,scenario in ipairs(schools)do for _,water in ipairs({'Freshwater','Saltwater'})do
  x.Aquarium.Tanks.TankDeepA.WaterType=water
  local item={Id='matrix',SpeciesId=speciesId,SizeClass=scenario.Size,Count=scenario.Count,SchoolSizes=scenario.Histogram,Location='Stored'}
  x.Specimens.matrix=item
  local best=assert(C.SchoolBestSize(item.SizeClass,item.Count,item.SchoolSizes));local expected={}
  for tankId,tank in pairs(x.Aquarium.Tanks)do if C.Compatible(speciesId,best,tankId,tank.WaterType)then table.insert(expected,tankId)end end
  table.sort(expected);local out=R.TankContext(x,'matrix',matrixScope(nil),C);check(same(out.AvailableTankIds,expected),'all actual compatible tanks only');eq(out.BestSize,best);eq(out.GuideTankId,expected[1])
  eq(out.Status,if #expected>0 then 'ApproachTank'else 'NoCompatibleTank');eq(out.CompatibleTankCount,#expected)
  eq(R.Income(x,'matrix',C).PerMinute,0)
  for tankId,tank in pairs(x.Aquarium.Tanks)do
   local ok,reason=C.Compatible(speciesId,best,tankId,tank.WaterType);out=R.TankContext(x,'matrix',matrixScope(tankId),C)
   eq(out.ExhibitHereTankId,if ok then tankId else nil);eq(out.NearReason,reason)
   if ok then
    tank.SpecimenId='another';out=R.TankContext(x,'matrix',matrixScope(tankId),C);eq(out.ExhibitHereTankId,nil);eq(out.NearReason,'InvalidAssignment');tank.SpecimenId=nil
   end
  end
  cases+=1
  if speciesId=="ZEBRAANGELFISH"then zebraCases+=1 else coreCases+=1 end
 end end end end
eq(coreCases,78);eq(zebraCases,6);eq(cases,84)
-- Genuine public profile, only currently displayed fish from actual
-- server view. Even an extra forged private field never leaves the helper.
local guest=P.New(21,now);guest.Generation=1;guest.PlotId='Plot02'
local guestTrip='fixture:21:2:trip:1'
local o1,g1=Rules.SecureSpecimen(guest,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now+1,nil,guestTrip)
local o2,g2=Rules.SecureSpecimen(guest,'DARTFIN','Small','GUPPY-01',1,'Perfect',now+2,nil,guestTrip)
check(o1 and o2 and Rules.Unload(guest,now+3,guestTrip));eq(guest.Specimens[g2.SpecimenId].Location,'Stored')
check(Rules.ApplyOwner(guest,'Exhibit',{SpecimenId=g1.SpecimenId,TankId='TankStarterA'},now+4))
check(Rules.ApplyOwner(guest,'Feature',{SpecimenId=g1.SpecimenId},now+5))
local pub=Rules.PublicPlotView(guest,now+10,now+10);pub.PlotId=guest.PlotId;pub.Generation=guest.Generation;pub.Occupied=true
pub.Coins=123456;pub.Tanks.TankStarterA.Specimen.Id=g1.SpecimenId;pub.Tanks.TankStarterA.Specimen.EstimatedCoinsPerMin=999
local roster=R.PublicExhibits(pub,C);check(roster.Ready and #roster.Rows==1 and roster.EmptyTanks==1)
local shown=roster.Rows[1];eq(shown.TankId,'TankStarterA');eq(shown.SpeciesId,'PEBBLEFIN');eq(shown.Count,1);check(shown.Featured)
local allowed={TankId=true,DisplayIndex=true,SpeciesId=true,Name=true,Rarity=true,WaterType=true,SizeClass=true,Count=true,Quality=true,Featured=true}
for k in pairs(shown)do check(allowed[k]==true,'strict public row allowlist')end
check(shown.Id==nil and shown.EstimatedCoinsPerMin==nil and shown.SaleCoins==nil,'no private record fields')
check(not R.PublicExhibits({Occupied=false},C).Ready)
local malformed=P.Copy(pub);malformed.Tanks.TankStarterA.Specimen.SpeciesId='MIREMAW';check(#R.PublicExhibits(malformed,C).Rows==0,'impossible ordinary tank Apex rejected')
malformed=P.Copy(pub);malformed.Tanks.TankStarterA.Specimen.Count=999;check(#R.PublicExhibits(malformed,C).Rows==0,'malformed public count rejected')
malformed=P.Copy(pub);malformed.Tanks.TankStarterA.Specimen.SpeciesId='SECRET';check(#R.PublicExhibits(malformed,C).Rows==0,'unknown species never shown')
malformed=P.Copy(pub);malformed.Loading=true;check(not R.PublicExhibits(malformed,C).Ready)
malformed=P.Copy(pub);malformed.Generation=0;check(not R.PublicExhibits(malformed,C).Ready)
print('V12 Wave2 exact current collection tank/income projections: '..n..' assertions, '..cases..' canonical species/size/school/water cases')
