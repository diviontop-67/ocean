-- Actual production ProfileStore/AquariumService fault injection for audit
-- S1/S2/S3. No live account, paid Robux, backend or Studio access.
local P=require("../src/aquarium/AquariumProfile")
local Store=require("../src/aquarium/ProfileStore")
local A=require("../src/aquarium/AquariumService")
local now=1700700000;local serial=0;local n=0
local function check(v,m)assert(v,m);n+=1 end
local function eq(a,b,m)check(a==b,(m or "").." got "..tostring(a).." expected "..tostring(b))end
local backend={Rows={},Writes=0,Calls=0,FailBefore=false,FailAfter=false}
function backend:GetAsync(key)return P.Copy(self.Rows[key])end
function backend:UpdateAsync(key,fn)
 self.Calls+=1
 if self.FailBefore then self.FailBefore=false;error("injected before durable write")end
 local v=fn(P.Copy(self.Rows[key]));if not v then return nil end
 self.Rows[key]=P.Copy(v);self.Writes+=1
 if self.FailAfter then self.FailAfter=false;error("injected after durable write")end
 return P.Copy(v)
end
local function setup(job)
 local store=Store.new({StoreName=Store.StoreName,Backend=backend,Clock=function()return now end,Token=function()serial+=1;return "audit-token-"..serial end,JobId=job,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
 local proofs,crashes,expedition,mode,milestones={},{},{},{},{}
 local svc=A.new({Store=store,Clock=function()return now end,Capacity=6,
 AuthorizeOwner=function()return true end,IsDocked=function(uid)return mode[uid]=="Docked"end,CanCapture=function(uid)return mode[uid]=="Capture"end,
 VerifyExpedition=function(uid,_,id)return expedition[uid]==id end,
 RequireCaptureProof=true,CanSettleRetrievedReceipt=function(uid,_,frame,id,trip)return proofs[uid] and proofs[uid].Id==id and proofs[uid].Trip==trip and frame=="GUPPY-01"end,
 CanSettleCrashReceipt=function(uid,_,frame,id,trip)return proofs[uid] and proofs[uid].Id==id and proofs[uid].Trip==trip and frame=="GUPPY-01"end,
 VerifyCrash=function(uid,_,trip,id)return crashes[uid] and crashes[uid].Trip==trip and crashes[uid].Id==id end,
 VerifyMilestone=function(uid,_,id,kind,value)return milestones[uid] and milestones[uid].Id==id and milestones[uid].Kind==kind and milestones[uid].Value==value end})
 return {Store=store,Service=svc,Proofs=proofs,Crashes=crashes,Exp=expedition,Mode=mode,Milestones=milestones}
end
local function admit(x,uid)
 local ok,a=x.Service:Admit(uid);check(ok,"actual leased owner admission "..uid.." "..tostring(a));return a
end
local function begin(x,uid,trip)
 x.Exp[uid]="auditworld:"..uid..":1:trip:"..trip;x.Mode[uid]="Capture";return x.Exp[uid]
end
local function secure(x,uid,a,receipt,trip)
 x.Proofs[uid]={Id=receipt,Trip=trip}
 local ok,r=x.Service:SecureSpecimen(uid,a.Generation,receipt,"PEBBLEFIN","Standard","GUPPY-01",1,"Secure",nil,trip)
 return ok,r
end
local function death(x,uid,a,trip,id)
 x.Crashes[uid]={Id=id,Trip=trip};check(x.Service:MarkCrashStarted(uid,a.Generation,id,trip),"exact trusted accepted local death evidence")
end
-- S1 exact decision correlation: both choices, failed before and after
-- commit, checkpoint/renewal and mismatched receipt never clear by absence.
for index,case in ipairs({{Choice="Recover",Commit=true},{Choice="Leave",Commit=true},{Choice="Recover",Commit=false},{Choice="Leave",Commit=false}})do
 local x=setup("decision-"..index);local uid=700+index;local a=admit(x,uid);local trip=begin(x,uid,1)
 local cap,r=secure(x,uid,a,"capture/auditworld/"..uid,trip);check(cap,"genuine current durable capture");local fish=r.SpecimenId;x.Proofs[uid]=nil
 local deathId="death/audit/"..uid;death(x,uid,a,trip,deathId)
 local settled,esc=x.Service:PrepareCrashCargo(uid,a.Generation,deathId,trip);check(settled and esc.Count==1,"durable current expedition escrow")
 x.Mode[uid]="Docked"
 local prior=x.Service:GetOwnerState(uid);local cmd={Generation=a.Generation,Sequence=prior.NextSequence,RequestId="audit/choice/"..uid,Action="ResolveCrash",Payload={EscrowId=deathId,Choice=case.Choice}}
 if case.Commit then backend.FailAfter=true else backend.FailBefore=true end
 local failed=x.Service:ApplyOwner(uid,cmd);check(not failed.Ok and failed.Reason=="SavePending","ambiguous exact expected request")
 check(x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip)==nil,"local stale profile cannot invent durable outcome")
 now+=126
 local renewed=x.Service:Admit(uid);check(renewed,"same exact token renews and reconciles true durable state")
 if case.Commit then
  local decision=x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip);check(decision and decision.Choice==case.Choice and decision.ExpeditionId==trip,"exact durable decision confirmed")
  check(not x.Service:ReadCrashDecision(uid,a.Generation+1,deathId,trip)and not x.Service:ReadCrashDecision(uid,a.Generation,deathId.."wrong",trip)and not x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip.."0"),"wrong identity cannot retire current gate")
  local d=x.Service.CrashDecisions[uid];local receipt=x.Store.Entries[uid].Data.Receipts[d.Key];local saved=P.Copy(receipt)
  receipt.Result.EscrowId="wrong-escrow";check(x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip)==nil,"missing offer with mismatched durable result is not proof")
  x.Store.Entries[uid].Data.Receipts[d.Key]=saved
  local replay=x.Service:ApplyOwner(uid,cmd);check(replay.Ok and replay.Replayed and replay.Result.Resolved and replay.Result.Choice==case.Choice,"exact lost-ack request replay")
 else
  check(x.Service:GetOwnerState(uid).CrashRecovery~=nil and not x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip),"before-write outage preserves exact offer")
  local completed=x.Service:ApplyOwner(uid,cmd);check(completed.Ok and not completed.Replayed and completed.Result.Choice==case.Choice,"same before-write request commits once")
  check(x.Service:ReadCrashDecision(uid,a.Generation,deathId,trip)~=nil,"new exact decision now confirmed")
 end
 local final=x.Service:GetOwnerState(uid);eq(final.Coins,prior.Coins-(if case.Choice=="Recover"then esc.Cost else 0),"exact one fee")
 if case.Choice=="Recover"then check(final.Specimens[fish]and final.Specimens[fish].Location=="Stored","recovered own fish")else check(not final.Specimens[fish],"left exact fish only")end
 check(x.Service:RetireCrashDecision(uid,a.Generation,deathId,trip),"only exact confirmed decision retires local record")
 check(x.Service:Release(uid,a.Generation),"actual release")
end
-- S2 all six obsolete owners lose their exact token to another server.
-- Keep auditable known death locally, never write/release the replacement
-- profile, never turn the obsolete death into ordinary free unload.
do
 local old,replacement=setup("stale"),setup("rightful")
 local rows={}
 for uid=801,806 do
  local a=admit(old,uid);local trip=begin(old,uid,1)
  local ok,r=secure(old,uid,a,"capture/lease/"..uid,trip);check(ok,"actual stale voyage cargo")
  old.Proofs[uid]=nil;death(old,uid,a,trip,"death/lease/"..uid);rows[uid]={Admission=a,Trip=trip,Fish=r.SpecimenId}
 end
 now+=121
 for uid=801,806 do
  local b=admit(replacement,uid);rows[uid].Replacement=b;rows[uid].Token=backend.Rows["User_"..uid].SessionLock.Token
 end
 for uid=801,806 do
  local row=rows[uid]
  local ok,why=old.Service:Admit(uid);check(not ok and why=="LeaseLost"and old.Store:TerminalLeaseLoss(uid),"actual stored different token terminal, not retry")
  local before=backend.Calls;local writes=backend.Writes
  check(old.Service:CancelAdmission(uid),"terminal known death stale plot can detach")
  eq(backend.Calls,before,"no backend access on detach");eq(backend.Writes,writes,"no replacement lock or profile mutation")
  check(old.Service:GetAdmission(uid)==nil and backend.Rows["User_"..uid].SessionLock.Token==row.Token,"old local ownership retired; replacement stays")
  check(backend.Rows["User_"..uid].Data.Specimens[row.Fish].Location=="Pod","unknown precommit durable cargo not falsely banked or confiscated")
  check(not old.Service:Unload(uid,row.Admission.Generation,"stale/unload/"..uid,nil),"stale server cannot ordinary unload known death")
 end
 eq(#old.Service.LostLeaseAudit,6,"six immutable bounded death witnesses")
 for _,w in ipairs(old.Service.LostLeaseAudit)do local expected=rows[w.OwnerUserId];check(w.Death.ExpeditionId==expected.Trip and w.Death.ReceiptId=="death/lease/"..w.OwnerUserId and w.Generation==expected.Admission.Generation,"exact auditable owner/death correlation")end
 for uid=901,906 do admit(old,uid)end
 for uid=801,806 do check(replacement.Service:GetAdmission(uid)~=nil and backend.Rows["User_"..uid].SessionLock.Token==rows[uid].Token,"no new player stole valid other server token")end
end
-- S3 independent high-water pressure. Simulate historically completed
-- records exactly at the old limits instead of claiming elapsed hours;
-- actual new captures, settlements and replay remain real transactions.
do
 local x=setup("registry");local uid=1001;local a=admit(x,uid);local trip=begin(x,uid,1)
 for i=1,10000 do x.Service.Claims["closed/claim/"..i]={Owner=2001,Generation=1,Fingerprint="historic",ExpeditionId="oldworld:2001:1:trip:"..i,Receipt={SpecimenId="old"},At=now-181}end
 x.Service.ClaimCount=10000
 local ok,r=secure(x,uid,a,"new/capture/1",trip);check(ok,"closed capture cache at old exact ceiling does not prevent new legal capture")
 check(x.Service.ClaimCount<10 and x.Service.Claims["new/capture/1"]~=nil,"closed historical claims pruned, live exact claim retained")
 x.Proofs[uid]=nil;x.Mode[uid]="Docked"
 -- Independent receipt ceiling while current owner has the full retry cache.
 for i=1,20000 do
  x.Service.ServerReceipts[tostring(uid)..":old/"..i]={Owner=uid,Generation=a.Generation,Kind="Milestone",Key="server:old/"..i,Fingerprint="historical",Receipt={Revision=i},At=now-181}
 end
 x.Service.ServerReceiptCount=20001
 local before=x.Service:GetOwnerState(uid)
 local unloaded,u=x.Service:Unload(uid,a.Generation,"new/dock/1",trip);check(unloaded and u.Count==1 and x.Service:GetOwnerState(uid).PodCount==0,"actual durable delivery does not hit permanent server receipt ceiling")
 check(x.Service.ServerReceiptCount<20000 and x.Service.Claims["new/capture/1"]==nil,"settlement prunes completed cache and exact finalized capture claim")
 local same,replayed=x.Service:Unload(uid,a.Generation,"new/dock/1",trip);check(same and replayed.Revision==u.Revision,"durable matching settlement replay before registry allocation")
 check(not x.Service:SecureSpecimen(uid,a.Generation,"new/capture/1","PEBBLEFIN","Standard","GUPPY-01",1,"Secure",nil,trip),"durable finalized trip fence prevents old capture replay")
 local trip2=begin(x,uid,2)
 check(not x.Service:SecureSpecimen(uid,a.Generation,"new/capture/1","PEBBLEFIN","Standard","GUPPY-01",1,"Secure",nil,trip2),"old ID cannot regrant on new trip without exact accepted target proof")
 x.Milestones[uid]={Id="milestone/live/1",Kind="Sonar",Value="Scan"}
 local earned,m=x.Service:AwardMilestone(uid,a.Generation,"milestone/live/1","Sonar","Scan");check(earned,"actual validated milestone proof")
 x.Milestones[uid]=nil
 local prior=x.Service:AwardMilestone(uid,a.Generation,"milestone/live/1","Sonar","Scan");check(prior,"actual durable milestone exact replay before context")
 check(not x.Service:AwardMilestone(uid,a.Generation,"milestone/forged/2","Sonar","Scan"),"unretained server progression proof cannot mint new result")
 -- Actual before-commit pending is not discarded to make room and exact
 -- caller retries safely, with independent settlement capacity available.
 x.Proofs[uid]={Id="new/capture/2",Trip=trip2};backend.FailAfter=true
 local pending,reason=x.Service:SecureSpecimen(uid,a.Generation,"new/capture/2","PEBBLEFIN","Standard","GUPPY-01",1,"Secure",nil,trip2)
 check(not pending and reason=="SavePending","actual ambiguous capture write")
 x.Service:_pruneRegistries(true)
 check(x.Service.Claims["new/capture/2"] and x.Store:HasPendingTransaction(uid,"server:new/capture/2",x.Service.Claims["new/capture/2"].Fingerprint),"exact unresolved pending write preserved under cache pressure")
 local resolved,catch=x.Service:SecureSpecimen(uid,a.Generation,"new/capture/2","PEBBLEFIN","Standard","GUPPY-01",1,"Secure",nil,trip2)
 check(resolved and catch.SpecimenId~=r.SpecimenId,"exact retry resolves one durable new catch")
 x.Proofs[uid]=nil;x.Mode[uid]="Docked"
 check(x.Service:Unload(uid,a.Generation,"new/dock/2",trip2),"second real settlement after old ceiling")
 check(x.Service:Release(uid,a.Generation),"retire completed admission cache")
 local nextUid=1002;local b=admit(x,nextUid);local nextTrip=begin(x,nextUid,1)
 check(secure(x,nextUid,b,"new/other/capture",nextTrip),"fresh player's legitimate catch after prior ceiling")
 x.Proofs[nextUid]=nil;x.Mode[nextUid]="Docked"
 check(x.Service:Unload(nextUid,b.Generation,"new/other/dock",nextTrip),"fresh player docks successfully; no global exhaustion")
end
print("Audit S1/S2/S3 actual crash decision, terminal six-plot lease and registry recovery:",n,"checks")
