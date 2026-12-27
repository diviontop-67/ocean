--!nonstrict
-- Exact historical 14/15-action profile inputs, current 18-action migration and
-- actual owner transaction/save/rejoin. Offline memory backend only.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local n=0;local function chk(v,m)n+=1;assert(v,m or ('check '..n))end
local function eq(a,b,m)chk(a==b,(m or '')..': '..tostring(a)..' != '..tostring(b))end
local function same(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end
 return true
end
local function count(x)local k=0;for _ in pairs(x)do k+=1 end;return k end
-- Frozen literal of the existing pre-map defaults, not guessed from the new
-- table. This tests old custom maps and missing old profile data separately.
local oldDefault={Forward='W',Reverse='S',StrafeLeft='A',StrafeRight='D',Rise='Space',Dive='LeftControl',RollLeft='Q',RollRight='E',ReLevel='X',SearchLight='L',CaptureToggle='LeftShift',Sonar='R',Ability='F',Menu='M'}
local previousDefault=P.Copy(oldDefault);previousDefault.Menu='T';previousDefault.Map='M'
local function actionNames(keys)local actions={};for a in pairs(keys)do table.insert(actions,a)end;table.sort(actions);return actions end
local actions=actionNames(oldDefault)
local function migrated(old,expected)
 local original=P.Copy(old);local out,why=C.ReconcileBindings(old);chk(out,tostring(why));eq(count(out),18);chk(C.ValidBindings(out));chk(same(old,original),'migration preserves input table')
 local repeated=C.ReconcileBindings(out);chk(same(out,repeated)and out~=repeated,'already-migrated table is copied identically')
 if old then
  expected=expected or oldDefault
  for a,k in pairs(old)do if k~=expected[a] or k==C.BindingDefaults[a]then eq(out[a],k,'exact unchanged/custom '..a)end end
 end
 return out
end
local fresh=migrated(nil);eq(fresh.Map,'M');eq(fresh.Menu,'T');eq(fresh.CaptureToggle,'Q');eq(fresh.CaptureCancel,'LeftShift');eq(fresh.GadgetLeft,'J');eq(fresh.GadgetRight,'K');eq(fresh.RollLeft,'Z');eq(fresh.RollRight,'C');eq(fresh.Sonar,'R');chk(same(fresh,C.NewBindings()));eq(count(oldDefault),14);eq(count(previousDefault),15);chk(not C.ValidBindings(oldDefault)and not C.ValidBindings(previousDefault),'both exact historical maps require reconciliation')
local default=migrated(oldDefault);eq(default.Map,'M');eq(default.Menu,'T');chk(same(default,fresh))
chk(same(migrated(previousDefault,previousDefault),fresh),'prior published 15-key defaults migrate exactly')
local custom=P.Copy(oldDefault);custom.Menu='K';custom.Sonar='I';local m=migrated(custom);eq(m.Map,'M');eq(m.Menu,'K');eq(m.Sonar,'I');chk(m.GadgetRight~='K');eq(m.GadgetLeft,'J')
custom=P.Copy(oldDefault);custom.Forward='T';m=migrated(custom);eq(m.Forward,'T');eq(m.Menu,'B','first free alphabetical fallback after all available defaults reserved');eq(m.Map,'M')
-- Every old non-Menu action can own M due to an historical atomic swap.
for _,a in ipairs(actions)do if a~='Menu'then
 custom=P.Copy(oldDefault);custom.Menu=custom[a];custom[a]='M';m=migrated(custom);eq(m[a],'M');eq(m.Menu,custom.Menu);chk(m.Map~='M')
end end
-- All newly requested key collisions preserve the genuine custom action,
-- while another available new desired default never gets stolen by fallback.
for _,key in ipairs({'Q','J','K','Z','C','LeftShift','M','T'})do
 custom=P.Copy(previousDefault)
 local original=custom.Forward;local occupied=nil
 for action,k in pairs(custom)do if k==key then occupied=action;break end end
 custom.Forward=key;if occupied and occupied~='Forward'then custom[occupied]=original end
 m=migrated(custom,previousDefault);eq(m.Forward,key)
 for action,preferred in pairs(C.BindingDefaults)do
  if action~='Forward'and preferred~=key and (not custom[action]or custom[action]==previousDefault[action])then
   local customOwner=false;for oldAction,k in pairs(custom)do if oldAction~=action and k==preferred and k~=previousDefault[oldAction]then customOwner=true end end
   if not customOwner then eq(m[action],preferred,'available default not consumed by collision fallback')end
  end
 end
end
-- Broad exact old14 and old15 collision coverage, deterministic including
-- arbitrary allowed control/letter remaps. New full maps are immutable-on-read.
local available={};for k in pairs(C.AllowedBindingKeys)do table.insert(available,k)end;table.sort(available)
local x=1234567;local function pick(max)x=(x*48271)%2147483647;return x%max+1 end
for _,expected in ipairs({oldDefault,previousDefault})do
 local names=actionNames(expected)
 for _=1,300 do
  local keys=table.clone(available);custom={};for _,a in ipairs(names)do custom[a]=table.remove(keys,pick(#keys))end
  m=migrated(custom,expected);local occupied={};for a,key in pairs(m)do chk(not occupied[key],'no duplicate '..a);occupied[key]=true end
  local again=C.ReconcileBindings(custom);chk(same(m,again),'deterministic historical reconciliation')
 end
end
-- Malformed shapes, duplicates, future/unknown actions and unallowed key
-- values fail closed. Missing entire historical field alone gets defaults.
local invalid={false,10,'W',{}, {Forward='W'}}
local function badMap(base,action,key)local z=P.Copy(base);z[action]=key;table.insert(invalid,z)end
badMap(oldDefault,'Forward',nil);badMap(oldDefault,'Forward','S');badMap(oldDefault,'Forward','Escape');badMap(oldDefault,'Forward',22);badMap(oldDefault,'Unknown','P');badMap(oldDefault,'Map','W');badMap(fresh,'Map','T');badMap(fresh,'Menu','Escape');badMap(fresh,'Sonar',nil);badMap(fresh,'Extra','Z');badMap(fresh,83,'Y')
-- Explicit Map removal from the fresh mapping forms a valid old custom Menu
-- binding, so it is handled additively rather than replacing the custom T.
local oldCustomT=P.Copy(previousDefault);oldCustomT.Map=nil;m=migrated(oldCustomT);eq(m.Menu,'T');eq(m.Map,'M')
local partialNew=P.Copy(fresh);partialNew.GadgetRight=nil;table.insert(invalid,partialNew)
for _,v in ipairs(invalid)do local out,reason=C.ReconcileBindings(v);eq(out,nil);eq(reason,'InvalidControlBindings')end
-- Profile reconcile itself must not mutate economy, fish, trophies, gear,
-- receipts, migration archives, or any comfort settings. Actual V1 migration
-- path restores gear exactly once and adds valid control keys in same pass.
local now=1702000000
local legacy=P.New(701,now,{Version=1,Status='Complete',LegacyProfileFound=true,LegacyFishingFound=true,LegacyProfile={Coins=999,UnlockedCosmetics={OldCoat=true}},LegacyFishing={Inventory={OldCatch=1}},CompatibleSettings={MusicVolume=.3,ReducedMotion=true}})
legacy.ControlBindings=P.Copy(oldDefault);legacy.Preferences.GamepadPreset='Southpaw';legacy.Coins=678;legacy.Revision=12;legacy.NextSequence=8
local got,r=R.SecureSpecimen(legacy,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',now);chk(got);chk(R.Unload(legacy,now));chk(R.ApplyOwner(legacy,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},now));P.Remember(legacy,'owner:7','actual/old/receipt',{Revision=12,SpecimenId=r.SpecimenId})
local unchanged=P.Copy(legacy);local upgraded,why=P.Reconcile(legacy,701,now);chk(upgraded,tostring(why));chk(same(legacy,unchanged),'no destructive edits to historical profile')
local want=P.Copy(legacy);want.ControlBindings=C.NewBindings();chk(same(upgraded,want),'pure reconcile exactly additive control map only');chk(same(P.Reconcile(upgraded,701,now),upgraded),'idempotent profile migration')
local absent=P.Copy(legacy);absent.ControlBindings=nil;local had=P.Reconcile(absent,701,now);chk(had);chk(same(had.ControlBindings,C.NewBindings()))
local v1=P.Copy(legacy);v1.SchemaVersion=1;v1.Gear=nil;local oldOne=P.Reconcile(v1,701,now);chk(oldOne);eq(oldOne.SchemaVersion,C.SchemaVersion);chk(C.ValidBindings(oldOne.ControlBindings));chk(oldOne.Gear~=nil);chk(same(P.Reconcile(oldOne,701,now),oldOne));eq(oldOne.Coins,legacy.Coins);chk(same(oldOne.Specimens,legacy.Specimens))
local future=P.Copy(legacy);future.SchemaVersion=C.SchemaVersion+1;local no,errorReason=P.Reconcile(future,701,now);eq(no,nil);eq(errorReason,'SchemaOrOwnerMismatch')
local corrupt=P.Copy(legacy);corrupt.ControlBindings.Forward='S';no,errorReason=P.Reconcile(corrupt,701,now);eq(no,nil);eq(errorReason,'InvalidControlBindings')
print('Exact control/profile pure migration: '..n..' checks')
-- Real durable owner transactions with an existing account and old saved
-- controls. Fixture intentionally simulates actual memory-backed server
-- release/rejoin and lost acknowledgment, never changes user saves or old stores.
local db={Rows={},Writes=0};local token=0;local legacyReads=0
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 if self.Before then self.Before=false;error('simulated pre-write failure')end
 local v=fn(P.Copy(self.Rows[k]));if not v then return nil end
 self.Rows[k]=P.Copy(v);self.Writes+=1
 if self.After then self.After=false;error('simulated lost acknowledgment after durable write')end
 return P.Copy(v)
end
local mode,trip,crash={},{},{}
local function setup(job)
 local store=Store.new({StoreName=Store.StoreName,Backend=db,Clock=function()return now end,Token=function()token+=1;return 'map-binding-'..token end,JobId=job,LegacyReader=function()legacyReads+=1;return true,{Version=1,Status='Complete',LegacyProfileFound=true,LegacyFishingFound=false,LegacyProfile={UnlockedCosmetics={OldCoat=true}},CompatibleSettings={MusicVolume=.35,ReducedMotion=true}}end})
 local service=A.new({Store=store,Clock=function()return now end,Capacity=6,AuthorizeOwner=function(uid,action,payload)return action=='RemapControl'or action=='ResetControls'or action=='UpdatePreferences'or (mode[uid]=='Docked'and (action~='ResolveCrash'or payload.EscrowId==crash[uid]))end,
 IsDocked=function(uid)return mode[uid]=='Docked'end,CanCapture=function(uid,_,_,exp)return mode[uid]=='Capture'and trip[uid]==exp end,VerifyExpedition=function(uid,_,e)return trip[uid]==e end,VerifyCrash=function(uid,_,e,id)return trip[uid]==e and crash[uid]==id end})
 return service,store
end
local service,store=setup('before-map');local uid=813;local admitted,ad=service:Admit(uid);chk(admitted);local gen=ad.Generation
local function state()return assert(service:GetOwnerState(uid))end
local function op(id,action,payload)local v=state();return {Generation=gen,Sequence=v.NextSequence,RequestId=id,Action=action,Payload=payload or {}}end
local function commit(id,action,payload)local r=service:ApplyOwner(uid,op(id,action,payload));chk(r.Ok,r.Reason);return r end
local function capture(id,species)local got,r=service:SecureSpecimen(uid,gen,id,species,'Standard','GUPPY-01',1,'Secure',nil,trip[uid]);chk(got,tostring(r));return r.SpecimenId end
mode[uid]='Capture';trip[uid]='map-world:813:1:trip:1';local exhibit=capture('old/catch','PEBBLEFIN');local sold=capture('old/sale','DARTFIN');mode[uid]='Docked';chk(service:Unload(uid,gen,'old/unload',trip[uid]));commit('old-exhibit','Exhibit',{SpecimenId=exhibit,TankId='TankStarterA'});commit('old-sell','Sell',{SpecimenId=sold,Confirm=true});commit('old-comfort','UpdatePreferences',{Key='GamepadPreset',Value='Southpaw'})
-- An unresolved legitimate crash escrow survives a binding-only migration.
mode[uid]='Capture';trip[uid]='map-world:813:1:trip:2';local lost=capture('old/current','BRISTLEBACK');mode[uid]='Docked';crash[uid]=trip[uid]..':crash:1';chk(service:MarkCrashStarted(uid,gen,crash[uid],trip[uid]));local ready,offer=service:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]);chk(ready,tostring(offer));eq(offer.Count,1);chk(service:Release(uid,gen))
local key='User_'..uid;local oldStored=P.Copy(db.Rows[key].Data);oldStored.ControlBindings=P.Copy(oldDefault);oldStored.ControlBindings.Menu='K';oldStored.ControlBindings.Forward='M';oldStored.ControlBindings.Sonar='I';db.Rows[key].Data=P.Copy(oldStored);local readersBefore=legacyReads
local oldBefore=P.Copy(db.Rows[key].Data);service,store=setup('after-map');admitted,ad=service:Admit(uid);chk(admitted,tostring(ad));gen=ad.Generation;eq(legacyReads,readersBefore,'no legacy store re-read for existing V12')
local actual=store:Get(uid);chk(actual);eq(actual.ControlBindings.Forward,'M');eq(actual.ControlBindings.Menu,'K');eq(actual.ControlBindings.Sonar,'I');chk(actual.ControlBindings.Map~='M');chk(C.ValidBindings(actual.ControlBindings))
for _,field in ipairs({'Coins','Specimens','FishIndex','FirstExhibits','OwnedFrames','Gear','Aquarium','Trophies','ResearchStars','Tier','Preferences','Migration','FinalizedExpeditions','CrashRecovery','Receipts','ReceiptOrder','NextSequence','NextSpecimen','Revision','Quests','Milestones','DailyRewards','Tutorial'})do chk(same(actual[field],oldBefore[field]),'no migration drift '..field)end
chk(same(db.Rows[key].Data.ControlBindings,actual.ControlBindings),'migrated map durably saved');eq(state().Specimens[exhibit].Location,'Exhibited');eq(state().Specimens[lost].Location,'CrashEscrow');eq(state().CrashRecovery.Cost,offer.Cost)
-- New remap must not skip an outstanding escrow. Exact paid recovery still
-- works once and leaves the unbanked fish and previous exhibit intact.
local blocked=service:ApplyOwner(uid,op('blocked-map','RemapControl',{Action='Map',Key='M'}));eq(blocked.Ok,false);eq(blocked.Reason,'CrashRecoveryRequired');local recovered=commit('old-recover','ResolveCrash',{EscrowId=crash[uid],Choice='Recover'});eq(recovered.Result.Count,1);eq(recovered.Result.CoinsSpent,offer.Cost);eq(state().Specimens[lost].Location,'Stored');eq(state().Specimens[exhibit].Location,'Exhibited')
-- Before-write ambiguity stays unchanged. After-write lost acknowledgment
-- retries exact original request and returns one canonical swap, never two.
local before=store:Get(uid);local requested=op('map-swap','RemapControl',{Action='Map',Key='M'});db.Before=true;local res=service:ApplyOwner(uid,requested);eq(res.Ok,false);eq(res.Reason,'SavePending');chk(same(store:Get(uid).ControlBindings,before.ControlBindings));db.After=true;res=service:ApplyOwner(uid,requested);eq(res.Ok,false);eq(res.Reason,'SavePending');chk(same(store:Get(uid).ControlBindings,before.ControlBindings));res=service:ApplyOwner(uid,requested);chk(res.Ok,res.Reason);eq(res.Result.SwappedAction,'Forward');eq(res.Result.SwappedKey,before.ControlBindings.Map);eq(res.State.ControlBindings.Map,'M');eq(res.State.ControlBindings.Forward,before.ControlBindings.Map);chk(C.ValidBindings(res.State.ControlBindings));eq(res.State.NextSequence,before.NextSequence+1)
local after=store:Get(uid);local writes=db.Writes;local replay=service:ApplyOwner(uid,requested);chk(replay.Ok and replay.Replayed);eq(db.Writes,writes);chk(same(store:Get(uid).ControlBindings,after.ControlBindings));eq(store:Get(uid).NextSequence,after.NextSequence)
-- Exact reverse atomic swap, existing unrelated actions and comfort remain.
local reverse=commit('map-swap-back','RemapControl',{Action='Forward',Key='M'});eq(reverse.Result.SwappedAction,'Map');eq(reverse.State.ControlBindings.Forward,'M');eq(reverse.State.ControlBindings.Map,before.ControlBindings.Map);eq(reverse.State.ControlBindings.Menu,'K');eq(reverse.State.Preferences.GamepadPreset,'Southpaw');eq(reverse.State.Preferences.MusicVolume,.35)
for _,bad in ipairs({{Action='Map',Key='Escape'},{Action='Map',Key='RightAlt'},{Action='FakeMap',Key='P'},{Action='Map',Key=3}})do local writesBefore=db.Writes;local r=service:ApplyOwner(uid,op('invalid-map', 'RemapControl',bad));eq(r.Ok,false);eq(r.Reason,'InvalidBinding');eq(db.Writes,writesBefore)end
local remapped=commit('map-custom','RemapControl',{Action='Map',Key='Z'});eq(remapped.State.ControlBindings.Map,'Z');chk(service:Release(uid,gen));service,store=setup('map-rejoin');admitted,ad=service:Admit(uid);chk(admitted);gen=ad.Generation;eq(legacyReads,readersBefore);eq(state().ControlBindings.Map,'Z');eq(state().ControlBindings.Menu,'K');eq(state().ControlBindings.Forward,'M');eq(state().ControlBindings.Sonar,'I');eq(state().Preferences.GamepadPreset,'Southpaw');eq(state().Specimens[exhibit].Location,'Exhibited');eq(state().Specimens[lost].Location,'Stored');eq(state().Coins,recovered.State.Coins)
-- Real atomic direct-gadget and capture binding swaps are durable too.
local chosen=state().ControlBindings;local leftKey=chosen.GadgetLeft
local directSwap=commit('swap-gadget-right','RemapControl',{Action='GadgetRight',Key=leftKey});eq(directSwap.Result.SwappedAction,'GadgetLeft');eq(directSwap.State.ControlBindings.GadgetRight,leftKey);chk(C.ValidBindings(directSwap.State.ControlBindings))
local beforeReset=store:Get(uid);chk(service:Release(uid,gen));service,store=setup('direct-gadget-rejoin');admitted,ad=service:Admit(uid);chk(admitted);gen=ad.Generation
chk(same(state().ControlBindings,beforeReset.ControlBindings),'custom direct slots durable across real rejoin')
local unchangedEconomy=store:Get(uid);local reset=commit('reset-map','ResetControls',{});eq(reset.State.ControlBindings.Map,'M');eq(reset.State.ControlBindings.Menu,'T');eq(reset.State.ControlBindings.GadgetLeft,'J');eq(reset.State.ControlBindings.GadgetRight,'K');eq(reset.State.ControlBindings.CaptureToggle,'Q');eq(reset.State.ControlBindings.CaptureCancel,'LeftShift');chk(same(reset.State.ControlBindings,C.NewBindings()));for _,field in ipairs({'Coins','Specimens','FishIndex','Aquarium','Gear','OwnedFrames','Preferences','Migration','FinalizedExpeditions','Quests','Milestones'})do chk(same(store:Get(uid)[field],unchangedEconomy[field]),'remap/reset never alters '..field)end
chk(service:Release(uid,gen));service,store=setup('map-reset-rejoin');admitted,ad=service:Admit(uid);chk(admitted);gen=ad.Generation;chk(same(state().ControlBindings,C.NewBindings()));eq(state().Coins,unchangedEconomy.Coins)
-- Existing malformed persisted controls are rejected with no storage write,
-- starter regrant or speculative replacement; confirmed valid account stays.
local invalidUID=814;local malformed=P.New(invalidUID,now,{Version=1,Status='Complete'});malformed.Coins=1099;malformed.ControlBindings=P.Copy(oldDefault);malformed.ControlBindings.Forward='S';db.Rows['User_'..invalidUID]={Data=P.Copy(malformed)};writes=db.Writes;local invalidAd,invalidWhy=service:Admit(invalidUID);eq(invalidAd,false);eq(invalidWhy,'InvalidControlBindings');eq(db.Writes,writes);chk(same(db.Rows['User_'..invalidUID].Data,malformed));eq(service:GetOwnerState(invalidUID),nil)
print('Actual map/direct gadget control migration, atomic durable swaps, crash safety, and rejoin: '..n..' checks passed')
