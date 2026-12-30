-- Actual local merchant model + accepted/revoked lease DTOs. Presentation only,
-- no purchase request or shared controller/native interaction.
local D=require('../src/overhaul_ui/HarborDialogue')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local checks=0;local function ck(x,msg)checks+=1;assert(x,msg or ('check '..checks))end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local seen={}
local function fixture(id,panel,userId,sessionId)
 userId=userId or 1;sessionId=sessionId or 'owner-world'
 local m=U.new(userId);m:setSession(sessionId)
 m.Private={OwnerUserId=userId,Generation=1,PlotId='Plot01'};m.Vehicle={Phase='Docked'};m.Context={OwnPlot=true,NearMerchantId=id}
 m.ViewedPlot={PlotId='Plot01',OwnerUserId=userId,Occupied=true,Generation=1};m.Panel=panel
 local function ack(revision,expires,accepted)
  return {WorldSessionId=sessionId,OwnerUserId=userId,Generation=1,PlotId='Plot01',Revision=revision,
   NearMerchantId=id,ActiveMerchantId=id,MerchantExpiresAt=expires,Accepted=accepted}
 end
 return m,ack
end
for id,panel in pairs(U.MerchantPanels) do
 local m,ack=fixture(id,panel)
 -- Original five merchant conversation flow is preserved, now using the real
 -- merchantState admission rather than an incomplete hand-authored lease.
 ck(m:merchantState(ack(1,20,nil),0));ck(not D.begin(m,id,seen,1))
 ck(m:merchantState(ack(1,20,true),0));local d=assert(D.begin(m,id,seen,1))
 ck(d.Line==d.Role.First and d.Panel==panel);eq(d.Lease.Revision,1)
 ck(D.choose(d,m,1,'help') and d.Line==d.Role.Help)
 ck(not D.choose(d,m,2,'shop'))
 m.Context.NearMerchantId=nil;ck(not D.choose(d,m,1,'shop'));m.Context.NearMerchantId=id
 ck(D.choose(d,m,1,'shop') and not D.choose(d,m,1,'shop'))
 ck(D.feedback(id,{Ok=false,Reason='InsufficientCoins'})==d.Role.LowCoins)
 ck(D.feedback(id,{Ok=true})==d.Role.Success)
 d=assert(D.begin(m,id,seen,1));ck(d.Line==d.Role.Return)
 ck(D.choose(d,m,1,'leave') and not D.choose(d,m,1,'shop'))
 -- Reproduction: even with the same vendor and exact same current panel and
 -- character, a new accepted lease revision must invalidate the old callback.
 local old=assert(D.begin(m,id,seen,1));ck(m:merchantState(ack(2,30,true),1));ck(m:merchantValid(id))
 ck(not D.valid(old,m,1));ck(not D.choose(old,m,1,'shop'));ck(not old.Browsing)
 ck(not D.choose(old,m,1,'help'));ck(not D.choose(old,m,1,'leave'));ck(not old.Closed)
 local fresh=assert(D.begin(m,id,seen,1));eq(fresh.Lease.Revision,2);ck(D.valid(fresh,m,1))
 -- A duplicate accepted snapshot doesn't invalidate a current presentation.
 ck(m:merchantState(ack(2,30,true),1));ck(D.valid(fresh,m,1));ck(D.choose(fresh,m,1,'help'))
 -- A newer passive/unaccepted lease cannot leave the old dialogue active;
 -- an actual acceptance of that same revision allows only a newly begun one.
 ck(m:merchantState(ack(3,40,nil),2));ck(m:merchantValid(id))
 ck(not D.valid(fresh,m,1));ck(not D.choose(fresh,m,1,'shop'));ck(not D.begin(m,id,seen,1))
 ck(m:merchantState(ack(3,40,true),2));local newest=assert(D.begin(m,id,seen,1))
 eq(newest.Lease.Revision,3);ck(D.valid(newest,m,1));ck(not D.valid(fresh,m,1));ck(not D.begin(m,id,seen,nil))
 -- A stale rejected old packet cannot replace the current legitimate model.
 ck(not m:merchantState(ack(2,30,false),3));ck(D.valid(newest,m,1))
 -- Existing panel, physical proximity, character, pending action and expiry
 -- behavior remains locally fail-closed; no fake success or server mutation.
 m.Panel='WrongPanel';ck(not D.valid(newest,m,1));m.Panel=panel;ck(D.valid(newest,m,1))
 ck(not D.valid(newest,m,nil));ck(not D.choose(newest,m,nil,'shop'));m.Pending={};ck(not D.choose(newest,m,1,'shop'));m.Pending=nil
 m:setMerchantClock(40);ck(not D.valid(newest,m,1));ck(not D.choose(newest,m,1,'shop'))
 -- Explicitly rejected new lease, even if current physical predicate holds.
 ck(m:merchantState(ack(4,60,false),41));ck(m:merchantValid(id));ck(not D.begin(m,id,seen,1));ck(not D.valid(newest,m,1))
 ck(m:merchantState(ack(5,80,true),42));local last=assert(D.begin(m,id,seen,1));ck(D.valid(last,m,1))
 -- Same vendor, same world/plot/revision/expiry and re-used local character
 -- handle are not sufficient across owners or world admission sessions.
 local other,otherAck=fixture(id,panel,2,'owner-world');ck(other:merchantState(otherAck(5,80,true),42));ck(other:merchantValid(id))
 ck(not D.valid(last,other,1));ck(not D.choose(last,other,1,'shop'))
 local rejoined,rejoinAck=fixture(id,panel,1,'new-world');ck(rejoined:merchantState(rejoinAck(5,80,true),42));ck(not D.valid(last,rejoined,1))
 -- Authoritative cancel/revoke and disconnected actor/session teardown.
 local revoked=ack(6,80,nil);revoked.ActiveMerchantId=nil;revoked.NearMerchantId=nil;revoked.MerchantExpiresAt=nil
 ck(m:merchantState(revoked,43));ck(not D.valid(last,m,1));ck(not D.choose(last,m,1,'shop'))
 ck(m:merchantState(ack(7,90,true),44));local cancel=assert(D.begin(m,id,seen,1));ck(D.choose(cancel,m,1,'leave'));ck(not D.valid(cancel,m,1));ck(not D.choose(cancel,m,1,'shop'))
 local disconnected=assert(D.begin(m,id,seen,1));ck(D.valid(disconnected,m,1))
 m:setSession(nil);ck(not D.valid(disconnected,m,1));ck(not D.choose(disconnected,m,1,'shop'))
end
print('Five merchant conversations + exact accepted lease lifecycle PASS',checks,'assertions')
