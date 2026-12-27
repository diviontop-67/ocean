--!nonstrict
-- Small server capture projection exactly equals full owner DTO fields and
-- direct capacity/boss reads equal prior pure validated rules (no mutation).
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local A=require('../src/aquarium/AquariumService')
local S=require('../src/aquarium/ProfileStore')
local now=1700000000;local db={Rows={}};local serial=0
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v);return P.Copy(v)end end
local checks=0;local function check(v,m)checks+=1;assert(v,m or 'check '..checks)end
local function equal(a,b)
 if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local store=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()serial+=1;return 'view-'..serial end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local a=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
local users={}
for _,count in ipairs({1,100,1000})do
 local uid=8000+count;table.insert(users,uid);local p=P.New(uid,now,{Version=1,Status='Complete'});local trip='view-world:'..uid..':1:trip:1';p.FishIndex.PEBBLEFIN={FirstAt=now,BestSize='Large',Count=count}
 for i=1,count do local id='Specimen_'..uid..'_'..i;local size=if i%2==0 then 'Large'else 'Small';p.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass=size,Quality='Secure',Count=1,MassGrams=C.SpecimenMassGrams('PEBBLEFIN',size,1),Location=if i<=2 then 'Pod'else 'Stored',CapturedAt=now,ExpeditionId=if i<=2 then trip else nil}end;p.NextSpecimen=count+1;p.SpecimenHighWater=count
 check(P.Validate(p,uid));db.Rows['User_'..uid]={Data=p};local ok,ad=a:Admit(uid);check(ok)
 local raw=store:Get(uid);local full=a:GetOwnerState(uid);local lean=a:GetCaptureState(uid);check(lean~=nil)
 for key,value in pairs(lean)do check(equal(value,full[key]),'Capture projection drift: '..key..' at '..count)end
 check(lean.Specimens==nil and lean.Aquarium==nil and lean.Coins==nil and lean.Quests==nil);local actual=0;for _ in pairs(full.Specimens)do actual+=1 end;check(actual==count)
 local can,detail=a:CanSecureSpecimen(uid,ad.Generation,'GUPPY-01','DARTFIN','Large',1,nil,trip);local pc,pd=R.CanSecureSpecimen(raw,'DARTFIN','Large','GUPPY-01',1,nil,trip);check(can==pc and equal(detail,pd))
 local forged,reason=a:CanSecureSpecimen(uid,ad.Generation+1,'GUPPY-01','PEBBLEFIN','Standard',1,nil,trip);check(not forged and reason=='StalePlot')
 local boss,missing=a:CanStartMiremaw(uid,ad.Generation);local pb,pm=R.CanStartMiremaw(raw);check(boss==pb and equal(missing,pm))
 -- Caller cannot modify live profile using returned small Gear projection.
 lean.Gear.Loadouts['GUPPY-01'].Slot1='tampered';check(a:GetCaptureState(uid).Gear.Loadouts['GUPPY-01'].Slot1~='tampered');check(equal(raw,store:Get(uid)))
end
now+=121;for _,uid in ipairs(users)do check(a:GetCaptureState(uid)==nil);local stale,reason=a:CanSecureSpecimen(uid,a:GetAdmission(uid).Generation,'GUPPY-01','PEBBLEFIN','Standard');check(not stale and reason=='ProfileUnavailable')end
print('Exact small server capture DTO / read-only parity: '..checks..' checks at 1, 100, 1000 specimens')
