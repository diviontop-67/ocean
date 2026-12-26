--!nonstrict
-- Mocked transport only. Official key info, noncached options, leases and
-- throughput policy; never connects to a Roblox live store.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local now=1700900000;local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local allowance=true;local measured=900000;local readOptions={UseCache=false};local serial=0
local db={Data={},Writes=0,Reads=0,KeyMeta={}}
function db:GetAsync(k,opts)eq(opts,readOptions);self.Reads+=1;return P.Copy(self.Data[k])end
function db:UpdateAsync(k,fn)
 local mi=self.KeyMeta[k];local ki=if mi then {GetUserIds=function()return P.Copy(mi.UserIds)end,GetMetadata=function()return P.Copy(mi.Metadata)end}else nil
 local v,users,metadata=fn(P.Copy(self.Data[k]),ki)
 if v then self.Data[k]=P.Copy(v);self.KeyMeta[k]={UserIds=P.Copy(users),Metadata=P.Copy(metadata)};self.Writes+=1;return P.Copy(v)end
end
local s=S.new({Backend=db,StoreName=S.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'lease-'..serial end,JobId='budget-fixture',LegacyReader=function()return true,{Version=1,Status='Complete'}end,GetOptions=readOptions,CanWrite=function()return allowance end,MeasureSize=function()return measured end})
local a=A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function()return true end,CanCapture=function()return true end,IsDocked=function()return true end})
allowance=false;local blocked,reason=a:Admit(801);check(not blocked);eq(reason,'LoadPending');eq(db.Reads,0);eq(db.Writes,0);eq(a:GetAdmission(801),nil)
allowance=true;local ok,ad=a:Admit(801);check(ok);eq(db.KeyMeta.User_801.UserIds[1],801)
db.KeyMeta.User_801.Metadata={Custom='retained'}
local function cmd(action,id,seq)local o=a:GetOwnerState(801);return a:ApplyOwner(801,{Generation=ad.Generation,Sequence=seq or o.NextSequence,RequestId=id,Action=action,Payload={}})end
local r=cmd('BuyTreat','first');check(r.Ok);eq(db.KeyMeta.User_801.Metadata.Custom,'retained');eq(db.KeyMeta.User_801.UserIds[1],801)
local writes=db.Writes;local seq=a:GetOwnerState(801).NextSequence
local deferred=cmd('BuyTreat','second',seq);check(not deferred.Ok);eq(deferred.Reason,'SavePending');eq(db.Writes,writes);eq(a:GetOwnerState(801).Aquarium.Treats,1)
now+=60;local resumed=cmd('BuyTreat','second',seq);check(resumed.Ok);eq(resumed.State.Aquarium.Treats,2)
allowance=false;local denied=cmd('BuyTreat','budget-hint');check(not denied.Ok);eq(denied.Reason,'SavePending');local n=db.Writes
local ck,cr=a:Checkpoint(801);check(not ck);eq(cr,'BudgetLow');eq(db.Writes,n)
now+=81;local renewed,profile=a:Checkpoint(801);check(renewed,tostring(profile));check(s:HasActiveLease(801));eq(db.KeyMeta.User_801.Metadata.Custom,'retained')
check(a:Release(801,ad.Generation));eq(db.Data.User_801.SessionLock,nil);eq(db.KeyMeta.User_801.Metadata.Custom,'retained')
-- Oversize initial migrated record fails closed rather than writing defaults
-- or truncating a player's existing record to fit a budget.
allowance=true;measured=1000001;local oversized,err=a:Admit(802);check(not oversized);eq(err,'ProfileTooLarge');eq(db.Data.User_802,nil);eq(a:GetAdmission(802),nil)
print('DataStore metadata, no-cache reads, budget and urgent lease: '..checks..' assertions passed')
