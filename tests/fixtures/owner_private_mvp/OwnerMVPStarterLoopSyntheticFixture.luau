-- Isolated synthetic aquarium-only test driver. No startup, remotes, live storage, native admission, capture, or unrelated actions.
local M={NativeActivationAllowed=false,SyntheticFixtureOnly=true}
local UID=902001;local SENTINEL=902000;local START=1700500100
local allowed={BuyNextPiece=true,ExhibitStarter=true,SellSample=true,CollectIncome=true,SaveTest=true,ReloadTest=true}
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function ints(x)return type(x)=='number'and x==math.floor(x)and x>=0 and x<=1e12 end
local function only(t,fields,max)if type(t)~='table'or getmetatable(t)~=nil then return false end;local n=0;for k in pairs(t)do n+=1;if n>max or not fields[k]then return false end end;return true end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
function M.new(deps,options)
 assert(type(options)=='table'and options.IsolatedSyntheticTestConfirmed==true and options.NativeActivationAllowed==false,'IsolatedSyntheticFixtureOnly')
 local C,P,R,D,S,A=deps.Catalog,deps.Profile,deps.Rules,deps.ConstructionDomain,deps.ProfileStore,deps.Service
 assert(C and P and R and D and S and A and type(deps.MeasureSize)=='function','ExactActualPureDependenciesRequired')
 local domain=D.new({PricingApprovalSHA256=D.SourceSHA256});assert(#domain.CoreOrder==27 and #domain.PublicOrder==74 and #domain.Keys==884)
 local now=START;local token=0;local function clock()return now end;local function newToken()token+=1;return 'mvp_synthetic_fixture_'..token end
 local backend={Data={},Writes=0,TransformCalls=0,LostAckOnce=false,FailBeforeOnce=false}
 function backend:GetAsync(key)assert(key=='User_'..UID,'Synthetic backend never accepts real account keys');return P.Copy(self.Data[key])end
 function backend:UpdateAsync(key,fn)
  assert(key=='User_'..UID,'Synthetic backend never accepts real account keys');if self.FailBeforeOnce then self.FailBeforeOnce=false;error('synthetic memory write fault')end
  local old=P.Copy(self.Data[key]);self.TransformCalls+=2;local first=fn(P.Copy(old));local v=fn(P.Copy(old));assert(same(first,v),'Replay transform changed its exact result');if v==nil then return nil end
  self.Data[key]=P.Copy(v);self.Writes+=1;if self.LostAckOnce then self.LostAckOnce=false;error('synthetic lost ack after memory write')end;return P.Copy(v)
 end
 local start=P.New(UID,now,{Version=1,Status='Complete'},domain);local samples={'Specimen_'..UID..'_1','Specimen_'..UID..'_2'}
 assert(start.Coins==150 and count(start.Aquarium.Tanks)==0 and count(domain:Decode(start.Aquarium.Construction.PurchasedBits))==0)
 -- Two explicit pre-existing valid stored samples in a synthetic profile fixture only. This is not a live bank, acquisition, or capture reward.
 for _,id in ipairs(samples)do start.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Small',Quality='Secure',Count=1,CapturedAt=now,Location='Stored',MassGrams=C.SpecimenMassGrams('PEBBLEFIN','Small',1,nil)}end
 start.FishIndex.PEBBLEFIN={FirstAt=now,BestSize='Small',Count=2};start.NextSpecimen=3;start.SpecimenHighWater=2;assert(P.Validate(start,UID,domain));backend.Data['User_'..UID]={Data=P.Copy(start)}
 local function newStore()return S.new({Backend=backend,StoreName=S.StoreName,Clock=clock,Token=newToken,LegacyReader=function(id)assert(id==UID);return true,{Version=1,Status='Complete'}end,ConstructionDomain=domain,MeasureSize=deps.MeasureSize,JobId='mvp_synthetic_isolated'})end
 local store=newStore();local syntheticRuntime={Ready=false,Public=false,Proof=nil,PurchaseCalls=0}
 function syntheticRuntime:IsReady()return self.Ready end
 function syntheticRuntime:CanPurchase(user,admission,key,rev)
  self.PurchaseCalls+=1;return self.Ready and user==UID and admission.PlotId=='Plot02'and ints(rev)and domain.Rows[key]~=nil
 end
 function syntheticRuntime:ReadCommissionProof(user,admission,rev)
  if not self.Ready or user~=UID or admission.PlotId~='Plot02'or not self.Proof or self.Proof.Revision~=rev or self.Proof.Generation~=admission.Generation then return nil end
  return P.Copy(self.Proof)
 end
 function syntheticRuntime:IsPublicReady(user,admission,rev)return self.Ready and self.Public and user==UID and admission.PlotId=='Plot02'and ints(rev)end
 local interaction='None';local exactAllowedPiece=nil;local permissionActive=false
 local function authorize(user,action,payload,admission)
  if not permissionActive or user~=UID or admission.PlotId~='Plot02' then return false end
  if action=='BuyConstructionPiece'then return interaction=='AquariumContractor'and payload.PieceId==exactAllowedPiece and payload.WaterType==nil
  elseif action=='Exhibit'then return interaction=='StarterTank'and payload.SpecimenId==samples[1] and payload.TankId=='TankStarterA'
  elseif action=='Sell'then return interaction=='FishSaleCounter'and payload.SpecimenId==samples[2]
  elseif action=='CollectIncome'then return interaction=='Register'
  end;return false
 end
 local service=A.new({IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=false,Store=store,Clock=clock,Capacity=2,AuthorizeOwner=authorize,IsDocked=function()return false end,CanCapture=function()return false end,ConstructionRuntime=syntheticRuntime})
 -- Luau initializer cannot close over not-yet-assigned service local; bind exact server-only docked fixture after construction.
 service.IsDocked=function(user,generation)local a=service:GetAdmission(user);return permissionActive and user==UID and a~=nil and a.Generation==generation and interaction=='AquariumContractor' end
 local denied,blockedReason=service:Admit(UID);assert(not denied and blockedReason=='ConstructionWorldUnavailable'and backend.Writes==0,'Real source must refuse missing native readiness')
 -- Explicit dormant test sentinel reserves logical Plot01 without profile or Ready grant: only Plot02 is actually admitted in fixture.
 local held,hold=service.Plots:Reserve(SENTINEL);assert(held and hold.PlotId=='Plot01'and not hold.Ready and service:GetAdmission(SENTINEL)==nil);syntheticRuntime.Ready=true;local ok,admission=service:Admit(UID);assert(ok and admission.PlotId=='Plot02'and service:GetPublicPlot('Plot01').Occupied==false)
 local state={Collected=false,Saved=false,Reloaded=false,SaveStatus='NotSaved',LastResult=nil,LastRawOwnerCommand=nil,PrivateCommissioned=false,PublicCommissioned=false,InitialReadinessRefusal=blockedReason,SourceSyntheticCompiler=true,Retired=false}
 local function privateProfile()local p=store:Get(UID);return assert(p,'Synthetic profile must have active lease')end
 local function currentAdmit()return assert(service:GetAdmission(UID))end
 local function fixtureCommission(public)
  -- The real service requires a server-only installed geometry proof. This is explicitly a synthetic fixture for the pure test, never actual/native.
  local p=privateProfile();local a=currentAdmit();local b=assert(domain:Decode(p.Aquarium.Construction.PurchasedBits));local required=if public then domain.PublicOrder else domain.CoreOrder;for _,key in ipairs(required)do assert(b[key],'Fixture proof only follows all actual paid prerequisite commands')end
  syntheticRuntime.Proof={OwnerUserId=UID,Generation=a.Generation,PlotId=a.PlotId,Revision=p.Revision,CatalogVersion=D.CatalogVersion,TemporaryBarriersVerified=true,PrivateTanks={TankStarterA=true},PublicRooms=if public then {StarterHall=true}else{},CompleteRooms={},PublicTanks=if public then {TankStarterA=true}else{},Doors=if public then {Entry=true}else{}}
  local yes,reason=service:CommissionConstruction(UID,a.Generation,p.Revision);syntheticRuntime.Proof=nil;if not yes then return false,reason end
  if public then state.PublicCommissioned=true;syntheticRuntime.Public=true else state.PrivateCommissioned=true end;return true,reason
 end
 local function step(p,view)
  local own=assert(domain:Decode(p.Aquarium.Construction.PurchasedBits));local function nextIn(order)for _,key in ipairs(order)do if not own[key]then return key end end;return nil end
  local key=nextIn(domain.CoreOrder);if key then return 'BuildPrivate','AquariumContractor','BuyNextPiece',key end
  if not p.Aquarium.Tanks.TankStarterA then return 'BuildPrivate','None',nil,nil end
  local first=p.Specimens[samples[1]];assert(first and (first.Location=='Stored'or first.Location=='Exhibited'),'Synthetic retained starter specimen lost')
  if first.Location=='Stored'then return 'ExhibitStarter','StarterTank','ExhibitStarter',nil end
  if p.Specimens[samples[2]] then return 'SellSample','FishSaleCounter','SellSample',nil end
  key=nextIn(domain.PublicOrder);if key then return 'BuildPublic','AquariumContractor','BuyNextPiece',key end
  if not p.Aquarium.Construction.PublicRooms.StarterHall then return 'BuildPublic','None',nil,nil end
  if not state.Collected then
   if view.Aquarium.UnclaimedCoins>0 then return 'CollectIncome','Register','CollectIncome',nil end
   return 'AwaitIncome','None',nil,nil
  end
  if not state.Saved then return 'SaveTest','TestSaveControl','SaveTest',nil end
  if not state.Reloaded then return 'ReloadTest','TestSaveControl','ReloadTest',nil end
  return 'Complete','None',nil,nil
 end
 local controller={}
 function controller:Snapshot()
  if state.Retired then error('SyntheticFixtureRetired') end
  local p=privateProfile();local a=currentAdmit();local view=assert(service:GetOwnerState(UID));local public=assert(service:GetPublicPlot('Plot02'));local st,context,action,key=step(p,view);local cv=view.Aquarium.ConstructionView
  local stored,exhibited={},{}
  for _,id in ipairs(samples)do local fish=view.Specimens[id];if fish then
   local name=C.Species[fish.SpeciesId].Name or C.Species[fish.SpeciesId].DisplayName or fish.SpeciesId;local row={SpecimenId=id,SpeciesId=fish.SpeciesId,Name=name,MassGrams=fish.MassGrams,SaleCoins=fish.SalePreviewCoins or fish.SaleCoins,Location=fish.Location};if fish.Location=='Stored'then stored[#stored+1]=row elseif fish.Location=='Exhibited'then exhibited[#exhibited+1]=row end
  end end
  return {TestOnly=true,SyntheticProfile=true,NativeStudioVerified=false,PlotId=a.PlotId,Generation=a.Generation,Revision=p.Revision,Stage=st,AuthorizedCurrentInteraction=context,AllowedActions=if action then{action}else{},Coins=view.Coins,PrivateCoreCount=cv.PrivateCoreCount,PrivateCoreTotal=27,PublicCoreCount=cv.PublicCoreCount,PublicCoreTotal=74,PrivateStarterReady=cv.PrivateStarter==true,PublicStarterReady=cv.PublicStarter==true and syntheticRuntime.Public,StoredFish=stored,ExhibitedFish=exhibited,VisitorsPerMin=public.VisitorsPerMin or 0,VisibleVisitorTarget=public.VisibleVisitorTarget or 0,UnclaimedCoins=view.Aquarium.UnclaimedCoins,SaveStatus=state.SaveStatus,NextPiece=if key then {PieceId=key,Coins=domain.Prices[key].Coins}else nil}
 end
 local function respond(success,reason)return {Success=success,Reason=reason,Snapshot=controller:Snapshot()}end
 function controller:Apply(req)
  if state.Retired then return {Success=false,Reason='SyntheticFixtureRetired'} end
  local snap=controller:Snapshot();if not only(req,{Action=true,ExpectedGeneration=true,ExpectedRevision=true},3)or not allowed[req.Action]or not ints(req.ExpectedGeneration)or not ints(req.ExpectedRevision)then return respond(false,'BadRequest')end
  if req.ExpectedGeneration~=snap.Generation then return respond(false,'StaleGeneration')end;if req.ExpectedRevision~=snap.Revision then return respond(false,'StaleRevision')end
  local p=privateProfile();local view=service:GetOwnerState(UID);local st,context,action,key=step(p,view);if action~=req.Action then return respond(false,'InteractionNotAuthorizedInThisFixtureStage')end
  if action=='SaveTest'then local ok,why=service:Checkpoint(UID);if not ok then state.SaveStatus='SavePending';return respond(false,why)end;state.Saved=true;state.SaveStatus='SavedInTestMemory';return respond(true,nil)
  elseif action=='ReloadTest'then
   local prior=privateProfile();local a=currentAdmit();local released,why=service:Release(UID,a.Generation);if not released then state.SaveStatus='SavePending';state.Retired=true;return {Success=false,Reason=tostring(why)}end
   local durable=backend:GetAsync('User_'..UID);assert(durable and durable.Data and durable.SessionLock==nil,'Synthetic profile release must persist exact durable data before rejoin');local rejoined,b=service:Admit(UID);assert(rejoined and b.Generation~=a.Generation and b.PlotId=='Plot02');local after=privateProfile()
   -- Existing durable data compared after actual new lease; legitimate rejoin analytics fields may change. No rights, fish, balances, paid bits or receipts lost.
   assert(same(prior.Specimens,after.Specimens)and same(prior.Aquarium.Construction,after.Aquarium.Construction)and same(prior.Receipts,after.Receipts)and prior.Coins==after.Coins and same(prior.Aquarium.Tanks,after.Aquarium.Tanks),'Synthetic rejoin lost actual saved aquarium rights or stock')
   state.Reloaded=true;state.SaveStatus='ReloadedFromTestMemory';return respond(true,nil)
  end
  local canonicalAction,payload
  if action=='BuyNextPiece'then canonicalAction='BuyConstructionPiece';payload={PieceId=key}
  elseif action=='ExhibitStarter'then canonicalAction='Exhibit';payload={SpecimenId=samples[1],TankId='TankStarterA'}
  elseif action=='SellSample'then canonicalAction='Sell';payload={SpecimenId=samples[2],Confirm=true}
  elseif action=='CollectIncome'then canonicalAction='CollectIncome';payload={}
  end
  assert(canonicalAction and payload);local c={Generation=snap.Generation,Sequence=p.NextSequence,RequestId='mvp_synthetic_'..p.NextSequence..'_'..canonicalAction,Action=canonicalAction,Payload=payload};interaction=context;exactAllowedPiece=key;permissionActive=true;local called,result=pcall(service.ApplyOwner,service,UID,c);permissionActive=false;interaction='None';exactAllowedPiece=nil;if not called or type(result)~='table' then state.Retired=true;return {Success=false,Reason='FixtureAuthorityUncertain'}end;state.LastResult=P.Copy(result);state.LastRawOwnerCommand=P.Copy(c)
  if not result.Ok then return respond(false,result.Reason)end
  if action=='BuyNextPiece'then
   local after=privateProfile();local owned=assert(domain:Decode(after.Aquarium.Construction.PurchasedBits));local allPrivate,allPublic=true,true;for _,k in ipairs(domain.CoreOrder)do if not owned[k]then allPrivate=false end end;for _,k in ipairs(domain.PublicOrder)do if not owned[k]then allPublic=false end end
   if allPrivate and not after.Aquarium.Tanks.TankStarterA then local ran,ready,why=pcall(fixtureCommission,false);syntheticRuntime.Proof=nil;if not ran then state.Retired=true;return {Success=false,Reason='FixtureCommissionUncertain'}end;if not ready then state.Retired=true;return {Success=false,Reason=tostring(why)}end end
   if allPublic and not after.Aquarium.Construction.PublicRooms.StarterHall then local ran,ready,why=pcall(fixtureCommission,true);syntheticRuntime.Proof=nil;if not ran then state.Retired=true;return {Success=false,Reason='FixtureCommissionUncertain'}end;if not ready then state.Retired=true;return {Success=false,Reason=tostring(why)}end end
  elseif action=='CollectIncome'then state.Collected=true end
  return respond(true,nil)
 end
 -- Server-only read for the separately staged actual source group; this
 -- only describes the two effective *synthetic* paid rights. No installation,
 -- physics, visibility, native readiness or real-account entitlement grant.
 function controller:HasStarterAConditionalFinishForTestOnly()
  if state.Retired or not service:GetAdmission(UID) then return false end
  local p=store:Get(UID);if not p then return false end;local bits=domain:Decode(p.Aquarium.Construction.PurchasedBits)
  return bits~=nil and bits['StarterHall:Bay:02_01:Foundation']==true and bits['StarterHall:Bay:02_01:FloorTile:02']==true
 end
 -- Trusted offline test clock, NOT UI action or runtime. No live override of a real server clock.
 function controller:AdvanceSyntheticClockForTestOnly(seconds)assert(ints(seconds)and seconds<=90);now+=seconds;return self:Snapshot()end
 -- Internal proof access for actual source tests only, never returned to UI or exposed through a remote.
 function controller:ReadSyntheticAuditForTestOnly()return {Profile=privateProfile(),BackendWrites=backend.Writes,TransformCalls=backend.TransformCalls,ActualStoredEnvelope=backend:GetAsync('User_'..UID),LastCanonicalOwnerCommand=P.Copy(state.LastRawOwnerCommand),LastCanonicalOwnerResult=P.Copy(state.LastResult),ActualPrivateCommissionFixture=state.PrivateCommissioned,ActualPublicCommissionFixture=state.PublicCommissioned,ActualMissingReadinessAdmissionRefusal=state.InitialReadinessRefusal,ActualSyntheticRuntimeReady=syntheticRuntime.Ready,ActualPlot01Occupied=service:GetPublicPlot('Plot01').Occupied,CanonicalDomainEditionSHA256=D.SourceSHA256,PrivateSampleIds=P.Copy(samples),NativeGameplayActivated=false,SyntheticFixtureOnly=true}end
 function controller:ReplayLastCanonicalOwnerForTestOnly()assert(state.LastRawOwnerCommand);local w=backend.Writes;local c=P.Copy(state.LastRawOwnerCommand);local result=service:ApplyOwner(UID,c);return result,backend.Writes-w end
 return controller
end
return table.freeze(M)
