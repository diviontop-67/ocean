--!nonstrict
-- Repository-relative integration of actual generated modular geometry, actual
-- owner server projection and the actual standalone UI controller. No live
-- remotes/boot/store calls; client-origin moves are only the documented DTO.
local fs=require('@lune/fs')
local C=require('../src/aquarium/AquariumCatalog')
local D=require('../src/aquarium/AquariumConstructionDomain')
local P=require('../src/aquarium/AquariumProfile')
local Policy=require('../src/aquarium/OwnerAquariumModularFloorPolicy')
local Server=require('../src/aquarium/OwnerAquariumDesignServerProjection')
local Data=require('../src/aquarium/OwnerAquariumModularLayoutData')
local Rules=require('../src/overhaul_ui/OverhaulAquariumDesignRules')
local loader=assert(loadstring(fs.readFile('src/overhaul_ui/OverhaulAquariumDesignController.luau')))
local env:{[string]:any}={task={delay=function(seconds,callback)assert(seconds==12 and type(callback)=="function")end},script={Parent={OverhaulAquariumDesignRules='Rules'}},require=function(name)assert(name=='Rules');return Rules end}
local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(loader,dynamicEnvironment);local Controller=loader()
local n=0;local function ck(v,label)n+=1;assert(v,label or('check '..n))end
local function eq(a,b,l)ck(a==b,(l or'')..' expected '..tostring(b)..' got '..tostring(a))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local spec=Data
local d=D.new({PricingApprovalSHA256=D.SourceSHA256});local compile,why=Policy.Compile(spec,d);ck(compile,tostring(why))
local floors={StarterHall='F01',ReefWing='F02',RiverGallery='F03',BrineGallery='F03',DeepDome='F04',ApexHall='F05'}
local function context(profile,floor)return{OwnerUserId=profile.OwnerUserId,PlotId='Plot03',PlotGeneration=15,RouteRevision=7,SourceSHA256=spec.SourceSHA256,LayoutSHA256=spec.LayoutSHA256,ProfileRevision=profile.Revision,CurrentFloorId=floor}end
local sf={FloorId=true,LayoutRevision=true,ProfileRevision=true,GridStepUnits=true,UnitsPerStud=true,CoordinateLimitUnits=true,Options=true,Positions=true,SourceOnly=true,NativeActivationAllowed=true}
local rf={Ok=true,Reason=true,FloorId=true,PriorLayoutRevision=true,ExpectedProfileRevision=true,Moves=true,SourceOnly=true,NativeActivationAllowed=true,ReservationOnlyObjectIds=true}
local mf={ObjectId=true,AssetId=true,X=true,Z=true,Yaw=true}
local function snapshot(profile,floor,record)
 local ss,reason=Server.Snapshot(compile,d,profile,record,context(profile,floor));ck(ss,tostring(reason));ck(Rules.snapshot(ss));for k in pairs(ss)do ck(sf[k],k)end;eq(ss.NativeActivationAllowed,false);eq(ss.SourceOnly,true)
 return ss
end
local function read(profile,record)local r,e=Policy.Read(compile,d,profile,record);ck(r,tostring(e));return r end
local calls,accepted,denied=0,0,0;local latest=nil
local function bind(getProfile,floor,record)
 return function(request,respond)
  local profile=getProfile();local before=P.Copy(profile);local prior=P.Copy(record);calls+=1
  local fields=0;for k in pairs(request)do fields+=1;ck(k=='ExpectedLayoutRevision'or k=='ExpectedProfileRevision'or k=='Moves')end;eq(fields,3)
  for _,m in ipairs(request.Moves)do local keys=0;for k in pairs(m)do keys+=1;ck(mf[k],k)end;eq(keys,5)end
  -- This invokes only the actual exported server DTO adapter, rather than
  -- recreating the projection in the test or returning domain internals.
  local reply,reason=Server.PreviewReply(compile,d,profile,record,context(profile,floor),request);ck(reply,tostring(reason))
  for k in pairs(reply)do ck(rf[k],k)end;eq(reply.NativeActivationAllowed,false);eq(reply.SourceOnly,true);eq(reply.FloorId,floor);ck(same(reply.Moves,request.Moves))
  if reply.Ok then accepted+=1;eq(reply.Reason,nil)else denied+=1;ck(reply.Reason);eq(reply.ReservationOnlyObjectIds,nil)end
  ck(same(profile,before),'preview edited canonical profile');ck(same(record,prior),'preview edited durable record');latest=reply;respond(reply)
 end
end
local commits=0;local function uncommissionedCommit()commits+=1;error('native modular commit must remain disabled')end
local fresh=P.New(100,1700500100,nil,d);local view=read(fresh,nil);eq(view.HistoricalPurchasedCount,0);eq(next(view.ActiveOwnedCandidates),nil)
local s=snapshot(fresh,'F01',view.Record);eq(#s.Options,3);eq(#s.Positions,3);local a=spec.Defaults.TankStarterA
local ctrl=Controller.new({RequestPreview=bind(function()return fresh end,'F01',view.Record),NativeCommitEnabled=true,RequestCommit=uncommissionedCommit});ck(ctrl:open(s,1));ck(ctrl:select('TankStarterA',a.AssetId));ck(ctrl:view().Ghost.ReservationOnly and ctrl:view().Ghost.FootprintOnly);ck(ctrl:point(a.X-4,a.Z));eq(ctrl:view().Status,'PreviewValid');eq(latest.ReservationOnlyObjectIds[1],'TankStarterA');ck(ctrl:view().Ghost.FootprintOnly);ck(not ctrl:commit());eq(next(fresh.Aquarium.Tanks),nil);eq(read(fresh,view.Record).HistoricalPurchasedCount,0);eq(fresh.Aquarium.Construction.PurchasedBits,d:EmptyBits())
ck(ctrl:point(0,0));eq(latest.Ok,false);eq(latest.Reason,'OutsideCompatibleBuildZone');eq(ctrl:view().Status,latest.Reason);eq(ctrl:view().Ghost.State,'Invalid');ck(not ctrl:canCommit());eq(#snapshot(fresh,'F02',nil).Options,0)
local legit={ExpectedLayoutRevision=0,ExpectedProfileRevision=fresh.Revision,Moves={{ObjectId='TankStarterA',AssetId=a.AssetId,X=a.X-4,Z=a.Z,Yaw=0}}};local forged=P.Copy(legit);forged.Coins=0;local reject,r=Server.PreviewReply(compile,d,fresh,nil,context(fresh,'F01'),forged);eq(reject,nil);eq(r,'MalformedMoveBatch');local badctx=context(fresh,'F01');badctx.OwnerUserId+=1;reject,r=Server.Snapshot(compile,d,fresh,nil,badctx);eq(reject,nil);eq(r,'UnverifiedLayoutContext')
local old=P.New(101,1700500100);old.Aquarium.Rooms={};old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true
for room,def in pairs(C.Rooms)do old.Aquarium.Rooms[room]=true;for _,id in ipairs(def.Tanks)do old.Aquarium.Tanks[id]=P.Copy(C.Tanks[id])end;for i=1,4 do old.Aquarium.Decorations[('Decor_%s_%02d'):format(room,i)]={DecorId=({'RiverPlant','ReefCoral','ViewingBench','GlowLamp'})[i],Rotation=0}end end
old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC);local full=P.Reconcile(old,101,1700500100,d);ck(full and P.Validate(full,101,d));local before=P.Copy(full);local ordinary,fixed=0,0;local fv=read(full,nil);eq(fv.HistoricalPurchasedCount,884)
for id,t in pairs(C.Tanks)do
 local f=floors[t.RoomId];local snap=snapshot(full,f,fv.Record);local ui=Controller.new({RequestPreview=bind(function()return full end,f,fv.Record),RequestCommit=uncommissionedCommit,NativeCommitEnabled=true});ck(ui:open(snap,1));local pos=fv.BlueprintPositions[id]
 if id=='TankApexA'then ck(not ui:select(id,pos.AssetId));eq(ui:view().Status,'ImmutableCanonicalTank');eq(ui:view().Ghost,nil);fixed+=1
 else
  ck(ui:select(id,pos.AssetId));eq(ui:view().Ghost.ReservationOnly,false);local found=false
  for _,delta in ipairs({{4,0},{-4,0},{0,4},{0,-4}})do
   ck(ui:point(pos.X+delta[1],pos.Z+delta[2]));if ui:view().Status=='PreviewValid'then ck(latest.Ok);eq(#latest.ReservationOnlyObjectIds,0);eq(ui:view().Ghost.FootprintOnly,false);ck(not ui:commit());found=true;break end
  end
  ck(found,'no actual alternate location for '..id);ordinary+=1
 end
 ui:Destroy()
end
 eq(ordinary,9);eq(fixed,1);ck(same(full,before));eq(read(full,fv.Record).HistoricalPurchasedCount,884)
-- Genuine stale revision with a valid new owner context, not a fake response:
-- the exact old UI opened before a newer trusted profile reached the server.
local newer=P.Copy(full);newer.Revision+=1;ck(P.Validate(newer,101,d));local oldS=snapshot(full,'F01',fv.Record);local stale=Controller.new({RequestPreview=bind(function()return newer end,'F01',fv.Record)});ck(stale:open(oldS,1));ck(stale:select('TankStarterA',a.AssetId));ck(stale:point(a.X-4,a.Z));eq(latest.Reason,'StaleOwnerProfile');eq(stale:view().NeedsRefresh,true);ck(not stale:canEdit());ck(not stale:commit())
-- Stored server occupant changes cannot be bypassed using a prior visible free
-- option. Verify even a same-revision inconsistent client source cannot move it.
local occupied=P.Copy(full);local sid='Specimen_101_1';occupied.Specimens[sid]={Id=sid,SpeciesId='PEBBLEFIN',SizeClass='Small',Quality='Secure',Count=1,CapturedAt=1700500100,Location='Exhibited',TankId='TankStarterA',MassGrams=C.SpecimenMassGrams('PEBBLEFIN','Small',1,nil)};occupied.SpecimenHighWater=1;occupied.NextSpecimen=2;occupied.FishIndex.PEBBLEFIN={FirstAt=1700500100,BestSize='Small',Count=1};occupied.Aquarium.Tanks.TankStarterA.SpecimenId=sid;ck(P.Validate(occupied,101,d))
local actualOccupied=snapshot(occupied,'F01',fv.Record);local oc=Controller.new({RequestPreview=bind(function()return occupied end,'F01',fv.Record)});ck(oc:open(actualOccupied,1));ck(not oc:select('TankStarterA',a.AssetId));eq(oc:view().Status,'OccupiedTankCannotMove')
local pre=Controller.new({RequestPreview=bind(function()return occupied end,'F01',fv.Record)});ck(pre:open(oldS,1));ck(pre:select('TankStarterA',a.AssetId));ck(pre:point(a.X-4,a.Z));eq(latest.Reason,'OccupiedTankCannotMove');eq(pre:view().Ghost.State,'Invalid');ck(not pre:canCommit())
eq(commits,0);local commit,reason=Server.Commit();eq(commit,false);eq(reason,'NativeModularLayoutDisabled')
print('Actual repository-relative UI -> server projection -> measured modular geometry PASS',n,'assertions;',calls,'actual DTO requests;',accepted,'accepted;',denied,'denied; 9 ordinary alternates, Apex fixed, old884 unchanged, zero native writes')
