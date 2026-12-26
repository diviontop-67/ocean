-- Real source modules, isolated fake platform adapters only.
-- The numeric ID is a test sentinel, never an actual configured pass.
local M=require("../src/aquarium/MonetizationCatalog")
local Service=require("../src/aquarium/PassEntitlementService")
local TEST_ID=413
local fixtures={}
local count=0;local function check(value,msg)count+=1;assert(value,msg or ("check "..count))end
local function eq(a,b,msg)check(a==b,(msg or "equality").." expected "..tostring(b)..", got "..tostring(a))end
local function fixture(ids,platformDisabled)
 local f={uid=109,clock=1766793600,player={UserId=109},gen=1,world="world-a",plot="Plot01",proof={Owned=false,Active=false},info={IsForSale=true,TargetId=TEST_ID,PriceInRobux=999},Calls=0,MetadataCalls=0,FallbackCalls=0,Changes={},CallbackErrors={}}
 local mp={}
 function mp:GetPassOwnershipAsync(player,id)
  f.Calls+=1;eq(player,f.player,"exact current authenticated player");eq(id,TEST_ID,"exact configured sentinel")
  local result=f.proof
  if f.failOwnership then error("temporary Marketplace outage")end
  if f.yieldOwnership then coroutine.yield("ownership-pending")end
  return result
 end
 function mp:UserOwnsGamePassAsync()
  f.FallbackCalls+=1;error("trial-confused fallback must never be called")
 end
 function mp:PromptGamePassPurchase()
  error("Entitlement service must never open a purchase prompt")
 end
 function mp:GetProductInfoAsync(id,infoType)
  f.MetadataCalls+=1;eq(id,TEST_ID,"exact product metadata pass")
  eq(infoType,"GamePass-test-enum","explicit middleware info type")
  local result=f.info
  if f.failMetadata then error("price metadata outage")end
  if f.yieldMetadata then coroutine.yield("metadata-pending")end
  return result
 end
 f.service=Service.new({MarketplaceService=mp,Clock=function()return f.clock end,
  GetCurrentPlayer=function(uid)return if uid==f.uid then f.player else nil end,
  IsAdmissionCurrent=function(uid,gen,world,player,plot)
   return f.live~=false and uid==f.uid and gen==f.gen and world==f.world and player==f.player and plot==f.plot
  end,
  ConfiguredIds=ids,PlatformDisabled=platformDisabled,GamePassInfoType="GamePass-test-enum",
  OnChanged=function(uid,gen,world,snap)
   local callbackOK,callbackError=pcall(function()
   eq(uid,f.uid,"change only exact owner");eq(gen,f.gen,"change only exact generation");eq(world,f.world,"change exact session")
   eq(snap.PlotId,f.plot,"change exact plot")
   local latest=f.Changes[#f.Changes]
   if latest and latest.Generation==snap.Generation and latest.WorldSessionId==snap.WorldSessionId and latest.PlotId==snap.PlotId and latest.OwnerUserId==snap.OwnerUserId and latest.Player==f.player then
    check(snap.Revision>latest.Revision,"same live identity monotonic display revision")
   end
   snap.Player=f.player -- isolated fixture only
   table.insert(f.Changes,snap)
   end);if not callbackOK then table.insert(f.CallbackErrors,tostring(callbackError))end
  end})
 function f:admit() return self.service:Admit(self.player,self.uid,self.gen,self.world,self.plot)end
 function f:status() local snap=self.service:Snapshot(self.uid,self.gen);return snap and snap.Offers.DoubleMoney end
 function f:money()return self.service:GetMoneyEntitlement(self.uid,{UserId=self.uid,Generation=self.gen,PlotId=self.plot})end
 function f:prompt()return self.service:AuthorizePrompt(self.uid,self.gen,self.world,"DoubleMoney",self.player)end
 table.insert(fixtures,f)
 return f
end

-- Catalog is completely dormant without actual configuration.
eq(#M.Order,1,"only one implemented offer")
eq(M.Order[1],"DoubleMoney","canonical live offer key")
eq(next(M.ConfiguredIds),nil,"no actual real pass IDs")
check(M.Planned.MutationChance2x.PaidRandom==true and M.Get("MutationChance2x")==nil,"paid mutation truly dormant")
for _,key in ipairs({"MutationChance2x","HullLivery","AquariumDecor","CollectorArchive","ResearchEdition","Unknown"})do
 check(not M.IsSupported(key),"not a live purchase " .. key)
 local v,why=M.ValidateConfiguredIds({[key]=TEST_ID});eq(v,nil);eq(why,"InvalidPassConfiguration")
end
for _,v in ipairs({false,"413",0,-1,0.5,math.huge,-math.huge,0/0,9007199254740992})do
 check(not M.ValidPassId(v),"invalid ID")
 local bad=M.ValidateConfiguredIds({DoubleMoney=v});eq(bad,nil,"reject invalid configured ID")
end
local validated=M.ValidateConfiguredIds({DoubleMoney=TEST_ID})
eq(validated.DoubleMoney,TEST_ID)
check(table.isfrozen(validated),"configured ID map immutable copy")
eq(M.ValidateConfiguredIds("not table"),nil)
eq(M.GetConfiguredId("DoubleMoney",M.ConfiguredIds),nil)
eq(M.GetConfiguredId("MutationChance2x",{MutationChance2x=TEST_ID}),nil)

do
 local f=fixture(nil);check(f:admit());local v=f:status()
 eq(v.Status,"Disabled");eq(v.Multiplier,1);eq(v.PassId,nil);eq(v.CanPrompt,false);eq(v.Checking,false)
 eq(f:money(),"Disabled");eq(f.service:CheckOwned(f.uid,f.gen,"MutationChance2x"),"Disabled")
 local yes,id,why=f:prompt();eq(yes,false);eq(id,nil);eq(why,"Disabled")
 check(not f.service:OnPurchaseFinished(f.player,TEST_ID,true),"disabled ignores signal")
 eq(f.Calls+f.MetadataCalls+f.FallbackCalls,0,"default free game performs zero platform calls")
 local revisions=#f.Changes;check(f:admit(),"same admission idempotent");eq(#f.Changes,revisions)
 check(not f.service:Remove(f.uid,f.gen,f.world,"Plot99"),"wrong plot cannot remove")
 check(f.service:Remove(f.uid,f.gen,f.world,f.plot));eq(f.service:Snapshot(f.uid,f.gen),nil)
end

do
 local f=fixture({DoubleMoney=TEST_ID},true);check(f:admit());eq(f:money(),"Disabled");eq(f:status().PassId,nil)
 local ok,id=f:prompt();eq(ok,false);eq(id,nil);eq(f.Calls+f.MetadataCalls,0,"explicit Studio QA cannot use platform")
 local bad=fixture({MutationChance2x=TEST_ID});check(bad:admit());eq(bad.service.ConfigurationError,"InvalidPassConfiguration");eq(bad:money(),"Disabled");eq(bad.Calls,0,"malformed config fails free-safe")
end

do
 local f=fixture({DoubleMoney=TEST_ID})
 check(not f.service:Admit({UserId=f.uid},f.uid,f.gen,f.world,f.plot),"untrusted same numeric user ID")
 check(not f.service:Admit(f.player,f.uid,f.gen+1,f.world,f.plot),"wrong admission")
 check(not f.service:Admit(f.player,f.uid,f.gen,f.world,"Plot99"),"wrong plot")
 check(f:admit());local snap=f.service:Snapshot(f.uid,f.gen)
 eq(snap.OwnerUserId,f.uid);eq(snap.PlotId,f.plot);eq(snap.WorldSessionId,f.world);eq(snap.Generation,f.gen);eq(snap.SchemaVersion,1)
 local v=f:status();eq(v.Status,"Unverified");eq(v.Multiplier,nil);eq(v.CanPrompt,false);eq(v.PassId,TEST_ID)
 eq(f.Calls,0,"read-only snapshot no platform")
 eq(f.service:GetMoneyEntitlement(f.uid,{Generation=f.gen,PlotId="Plot02"}),"Unavailable","wrong plot no award")
 eq(f.service:GetMoneyEntitlement(f.uid,{Generation=f.gen+1,PlotId=f.plot}),"Unavailable","old generation no award")
 eq(f.service:GetMoneyEntitlement(f.uid,{UserId=f.uid+1,Generation=f.gen,PlotId=f.plot}),"Unavailable","misbound user no award")
 eq(f.Calls,0,"invalid scope no platform")
 f.proof={Owned=true,Active=true};eq(f:money(),"Owned");eq(f:status().Multiplier,2);eq(f:status().CheckedAt,f.clock)
 eq(f:money(),"Owned");eq(f.Calls,2,"each actual money action rechecks live")
 local before=f.Calls
 local s=f.service:GetMoneyStatus(f.uid,f.gen);s.Status="NotOwned";s.Multiplier=111
 for _=1,20 do eq(f:status().Status,"Owned")end
 eq(f.Calls,before,"snapshot is independent and never yields")
 -- Purchase revocation and non-owners cannot inherit stale cached benefit.
 f.proof={Owned=false,Active=false};eq(f:money(),"NotOwned");eq(f:status().Multiplier,1);check(f:status().CanPrompt)
 f.proof={Owned=false,Active=true,Trial=true};eq(f:money(),"NotOwned");check(f:status().TrialActive);check(not f:status().CanPrompt)
 f.proof={Owned=true,Active=false};eq(f:money(),"NotOwned")
 for _,malformed in ipairs({false,{}, {Owned=true}, {Active=true}, {Owned="true",Active=true}, {Owned=true,Active=1}, {Owned=1,Active=true}})do
  f.proof=malformed;eq(f:money(),"Unavailable","strict explicit boolean proof")
  eq(f:status().Multiplier,nil);check(not f:status().CanPrompt)
 end
 f.proof=nil;eq(f:money(),"Unavailable")
 f.failOwnership=true;eq(f:money(),"Unavailable");eq(f:status().CheckedAt,nil);f.failOwnership=false
 eq(f.FallbackCalls,0,"no trial-confused fallback")
 f.proof={Owned=true,Active=true}
 f.live=false;local calls=f.Calls;eq(f:money(),"Unavailable");eq(f.Calls,calls,"no current lease/admission no platform")
 eq(f.service:Snapshot(f.uid,f.gen),nil)
 f.live=true;f.clock=0/0;eq(f:money(),"Unavailable");eq(f.Calls,calls,"invalid clock no platform")
 f.clock=1766793601;eq(f:money(),"Owned")
 -- Same claimed admission, but fake Studio synthetic uid mismatch is never sent to a platform API.
 f.player.UserId=-1;calls=f.Calls;eq(f:money(),"Unavailable");eq(f.Calls,calls)
end

do
 local f=fixture({DoubleMoney=TEST_ID});check(f:admit())
 local proof={Owned=true,Active=true};f.proof=proof;f.yieldOwnership=true
 local co=coroutine.create(function()return f:money()end)
 local ok,label=coroutine.resume(co);check(ok);eq(label,"ownership-pending")
 check(f:status().Checking,"in-flight verification visible but not an auth token")
 local calls=f.Calls;eq(f:money(),"Unavailable","single-flight never uses stale result");eq(f.Calls,calls)
 local oldPlayer,oldPlot=f.player,f.plot
 f.player={UserId=f.uid};f.plot="Plot02"
 check(f:admit(),"same numeric generation on new plot is a different record")
 check(not f.service:Remove(f.uid,f.gen,f.world,oldPlot),"old removal can't clear current plot")
 local ok2,result=coroutine.resume(co);check(ok2);eq(result,"Unavailable","old yielding proof rejected")
 eq(f:status().Status,"Unverified");eq(f.service:Snapshot(f.uid,f.gen).PlotId,f.plot)
 check(not f.service:OnPurchaseFinished(oldPlayer,TEST_ID,true),"old listener ignored")
 f.yieldOwnership=false;f.proof={Owned=false,Active=false};eq(f:money(),"NotOwned")
 -- A release that invalidated a current pending query does not poison the replacement.
 f.yieldOwnership=true
 local co2=coroutine.create(function()return f:money()end)
 check(coroutine.resume(co2));f.live=false
 local b,r=coroutine.resume(co2);check(b);eq(r,"Unavailable");eq(f.service:Snapshot(f.uid,f.gen),nil)
 f.live=true;f.yieldOwnership=false;eq(f:money(),"NotOwned")
end

do
 local f=fixture({DoubleMoney=TEST_ID});check(f:admit())
 local ca=f.Calls
 check(not f.service:OnPurchaseFinished(f.player,TEST_ID,false));check(not f.service:OnPurchaseFinished(f.player,TEST_ID+1,true))
 check(not f.service:OnPurchaseFinished({UserId=f.uid},TEST_ID,true));eq(f.Calls,ca)
 f.proof={Owned=false,Active=true,Trial=true}
 local accepted,status=f.service:OnPurchaseFinished(f.player,TEST_ID,true)
 check(accepted);eq(status,"NotOwned");check(f:status().TrialActive,"true marketplace signal can be trial, no durable benefit")
 f.proof={Owned=true,Active=true};local a,s=f.service:OnPurchaseFinished(f.player,TEST_ID,true);check(a);eq(s,"Owned")
 -- Old in-flight result is invalidated by verified purchase signal and new check.
 f.yieldOwnership=true;f.proof={Owned=true,Active=true}
 local co=coroutine.create(function()return f:money()end);check(coroutine.resume(co))
 f.yieldOwnership=false;f.proof={Owned=false,Active=false}
 local refreshed,st=f.service:OnPurchaseFinished(f.player,TEST_ID,true);check(refreshed);eq(st,"NotOwned")
 local ok,res=coroutine.resume(co);check(ok);eq(res,"Unavailable")
 eq(f:status().Status,"NotOwned","late result cannot restore older owned state")
 f.yieldOwnership=true;local slow=coroutine.create(function()return f:money()end);check(coroutine.resume(slow))
 f.clock+=16;local p,r=coroutine.resume(slow);check(p);eq(r,"Unavailable","long stalled proof cannot authorize new gain")
end

do
 local f=fixture({DoubleMoney=TEST_ID});check(f:admit())
 local ok,id,why=f:prompt();check(ok);eq(id,TEST_ID);eq(why,"Ok")
 eq(f.Calls,1);eq(f.MetadataCalls,1)
 local st=f:status();eq(st.PriceInRobux,nil,"server price never published");eq(st.PriceRobux,nil)
 local localQuote=M.QuoteFromProductInfo(st,{TargetId=TEST_ID,IsForSale=true,PriceInRobux=299})
 eq(localQuote.PriceInRobux,299,"actual client query price");eq(localQuote.PassId,TEST_ID);check(localQuote.IsForSale)
 local quoteRegional=M.QuoteFromProductInfo(st,{TargetId=TEST_ID,IsForSale=true,PriceInRobux=143})
 eq(quoteRegional.PriceInRobux,143,"regional price is not hardcoded")
 for _,price in ipairs({false,"299",0,-1,.5,math.huge,0/0,1e10})do eq(M.QuoteFromProductInfo(st,{IsForSale=true,PriceInRobux=price}),nil,"unavailable actual price")end
 eq(M.QuoteFromProductInfo(st,{TargetId=TEST_ID+1,IsForSale=true,PriceInRobux=99}),nil)
 eq(M.QuoteFromProductInfo(st,{IsForSale=false,PriceInRobux=99}),nil)
 eq(M.QuoteFromProductInfo({Key="MutationChance2x",PassId=TEST_ID,Status="NotOwned",CanPrompt=true},{IsForSale=true,PriceInRobux=99}),nil)
 eq(M.QuoteFromProductInfo({Key="DoubleMoney",PassId=TEST_ID,Status="Owned",CanPrompt=true},{IsForSale=true,PriceInRobux=99}),nil)
 eq(M.QuoteFromProductInfo({Key="DoubleMoney",PassId=TEST_ID,Status="NotOwned",CanPrompt=true,TrialActive=true},{IsForSale=true,PriceInRobux=99}),nil)
 eq(M.QuoteFromProductInfo({Key="DoubleMoney",PassId=TEST_ID,Status="NotOwned",CanPrompt=true,Checking=true},{IsForSale=true,PriceInRobux=99}),nil)
 f.info={IsForSale=false};local a,b,c=f:prompt();eq(a,false);eq(b,nil);eq(c,"NotForSale")
 f.info={IsForSale=true,TargetId=TEST_ID+1};a,b,c=f:prompt();eq(a,false);eq(b,nil);eq(c,"Unavailable")
 f.info={IsForSale=true,TargetId=TEST_ID};f.failMetadata=true;a,b,c=f:prompt();eq(a,false);eq(b,nil);eq(c,"Unavailable");f.failMetadata=false
 f.proof={Owned=true,Active=true};local meta=f.MetadataCalls;a,b,c=f:prompt();eq(a,false);eq(b,nil);eq(c,"Owned");eq(f.MetadataCalls,meta)
 f.proof={Owned=false,Active=true};a,b,c=f:prompt();eq(a,false);eq(b,nil);eq(c,"TrialActive");eq(f.MetadataCalls,meta)
 f.proof={Owned=false,Active=false};f.yieldMetadata=true
 local co=coroutine.create(function()return f:prompt()end);local good,result=coroutine.resume(co);check(good);eq(result,"metadata-pending")
 check(f:status().Checking);eq(f:money(),"Unavailable","no overlapping grant during prompt preflight")
 -- Fresh owned result from true purchase signal invalidates stale first prompt.
 f.proof={Owned=true,Active=true};f.yieldMetadata=false
 check(f.service:OnPurchaseFinished(f.player,TEST_ID,true))
 local u,o,i,r=coroutine.resume(co);check(u);eq(o,false);eq(i,nil);eq(r,"StaleOffer")
 eq(f:status().Status,"Owned")
 -- Even a successful metadata response cannot permit after the user leaves.
 f.proof={Owned=false,Active=false};f.yieldMetadata=true
 local co2=coroutine.create(function()return f:prompt()end);check(coroutine.resume(co2))
 check(f.service:Remove(f.uid,f.gen,f.world,f.plot))
 local uu,oo,ii,rr=coroutine.resume(co2);check(uu);eq(oo,false);eq(ii,nil);eq(rr,"StaleAdmission")
 check(f:admit());f.service:Destroy()
 eq(f.service:Snapshot(f.uid,f.gen),nil);check(not f:admit());eq(f:money(),"Unavailable")
end
do
 local f=fixture({DoubleMoney=TEST_ID});check(f:admit())
 f.proof={Owned=true,Active=true};eq(f:money(),"Owned")
 eq(f:money(),"Owned")
 local old=f.service:Snapshot(f.uid,f.gen)
 check(f.service:Remove(f.uid,f.gen,f.world,f.plot))
 -- Same real player and exact same still-leased plot/generation/world:
 -- vehicle was replaced, but client private owner model need not reset.
 check(f:admit());local new=f.service:Snapshot(f.uid,f.gen)
 eq(new.OwnerUserId,old.OwnerUserId);eq(new.Generation,old.Generation)
 eq(new.WorldSessionId,old.WorldSessionId);eq(new.PlotId,old.PlotId)
 check(new.Revision>old.Revision,"same identity re-admission uses monotonic service revision")
 eq(new.Offers.DoubleMoney.Status,"Unverified","no old ownership inherited after record removal")
 -- The existing UI accepts strictly newer revision for an identical scope:
 local visible=new
 if old.Revision>visible.Revision then visible=old end
 eq(visible,new,"delayed old status cannot overwrite new display")
 f.proof={Owned=false,Active=false};eq(f:money(),"NotOwned")
 check(f.service:Snapshot(f.uid,f.gen).Revision>new.Revision)
end
for _,f in ipairs(fixtures)do check(#f.CallbackErrors==0,table.concat(f.CallbackErrors," | "))end
print("V12 pass entitlements: "..count.." checks passed")
