--!nonstrict
-- Server-computed, source-only per-viewer visual plan. Never controls native
-- colliders, water markers, shaft/cabin/doors, visitor/return routes or exterior.
-- Native installation remains deliberately disabled until actual commissioning.
local offlineRequire:any=require -- local Lune source harness only
local Canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumCanonicalDependencies"))else offlineRequire("./OwnerAquariumCanonicalDependencies")
local C=Canonical.Catalog
local P=Canonical.Profile
local M={NativeActivationAllowed=false};local State={};State.__index=State
local floorOf={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local floors={F01=1,F02=2,F03=3,F04=4,F05=5}
local function int(v,lo,hi)return type(v)=="number" and v==math.floor(v) and v>=lo and v<=hi end
local function id(v)return type(v)=="string" and #v>0 and #v<=128 and not string.find(v,"|",1,true) end
local function sha(v)return type(v)=="string" and #v==64 and v:match("^[a-f0-9]+$")~=nil end
local function plain(t)return type(t)=="table" and getmetatable(t)==nil end
local function seq(t,cap)
 if not plain(t) then return false end
 local n=0;for k in pairs(t) do n+=1;if n>cap or not int(k,1,cap) then return false end end
 for i=1,n do if t[i]==nil then return false end end;return true
end
local function contains(list,value)for _,x in ipairs(list)do if x==value then return true end end;return false end
local function copy(t)if type(t)~="table"then return t end;local a={};for k,v in pairs(t)do a[k]=copy(v)end;return a end
local function freeze(t)for _,v in pairs(t)do if type(v)=="table"and not table.isfrozen(v)then freeze(v)end end;return table.freeze(t)end
local function only(t,allowed,max)
 if not plain(t) then return false end;local n=0
 for k in pairs(t) do n+=1;if n>max or not allowed[k] then return false end end;return true
end
local function leaseKey(c)
 if not id(c.PlotId) or not int(c.PlotGeneration,1,1e12) or not int(c.RouteRevision,0,1e12) or not sha(c.SourceSHA256) or not sha(c.LayoutSHA256)then return nil end
 return table.concat({c.PlotId,tostring(c.PlotGeneration),tostring(c.RouteRevision),c.SourceSHA256,c.LayoutSHA256},"|")
end
local groupFields={Id=true,FloorId=true,RoomId=true,Role=true,PaidId=true,DecorSocketId=true,DecorId=true,NearSHA256=true,NearTriangles=true,FarSHA256=true,FarTriangles=true,ClientVisualOnly=true,IndependentPhysicalAuthority=true}
local roles={PaidVisual=true,OwnedDecorationVisual=true,NeutralBaselineVisual=true,ProtectedServerSource=true,ExteriorImmutableSource=true}
local actualSource="522ef9d48e11d0ed820aad983e219045658522b574ed14c6b74b243bf7784215"
local function exactManifest(input)
 local canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumActualVisualManifestData"))else offlineRequire("./OwnerAquariumActualVisualManifestData")
 -- An exact row comparison against the immutable generated manifest closes
 -- self-reported digest, omitted role, and changed payload loopholes.
 local function equal(a,b)
  if a==b then return true end
  if not plain(a)or not plain(b)then return false end
  for k,v in pairs(b)do if not equal(a[k],v)then return false end end
  for k in pairs(a)do if b[k]==nil then return false end end
  return true
 end
 return equal(input,canonical)
end
function M.Compile(manifest,domain)
 if not plain(manifest) or manifest.NativeCommissioned~=false or not sha(manifest.SourceSHA256) or not sha(manifest.LayoutSHA256) or not sha(manifest.ManifestSHA256) or not seq(manifest.Groups,8192) or #domain.Keys~=884 or #domain.TankKeys~=10 then return nil,"InvalidSourceOnlyManifest" end
 if manifest.SourceSHA256==actualSource and not exactManifest(manifest)then return nil,"WrongExactActualVisualManifest"end
 local seen={};local perFloor={F01={},F02={},F03={},F04={},F05={}};local untouched=0
 for _,g in ipairs(manifest.Groups)do
  if not only(g,groupFields,13) or not id(g.Id) or seen[g.Id] or not roles[g.Role] then return nil,"InvalidSourceGroup" end
  seen[g.Id]=true
  if g.Role=="ProtectedServerSource" or g.Role=="ExteriorImmutableSource" then
   -- Never expose IDs to this client-local culling/clone plan.
   if g.ClientVisualOnly~=false or g.PaidId~=nil or g.DecorSocketId~=nil or g.DecorId~=nil then return nil,"ProtectedSourceCannotBeCulledOrCharged" end
   untouched+=1
  else
   if g.ClientVisualOnly~=true or g.IndependentPhysicalAuthority~=true or floorOf[g.RoomId]~=g.FloorId or not floors[g.FloorId] or not sha(g.NearSHA256) or not int(g.NearTriangles,1,20000) then return nil,"UnverifiedDecorativeVisualSource" end
   if g.FarSHA256~=nil or g.FarTriangles~=nil then if not sha(g.FarSHA256) or not int(g.FarTriangles,1,g.NearTriangles) then return nil,"UnverifiedFarTier" end end
   if g.Role=="PaidVisual" then
    local row=domain.Rows[g.PaidId]
    if not row or not contains(row.Rooms,g.RoomId) or g.DecorSocketId~=nil or g.DecorId~=nil then return nil,"HistoricalPayerMismatch" end
   elseif g.Role=="OwnedDecorationVisual" then
    if g.PaidId~=nil or C.DecorationSockets[g.DecorSocketId]~=g.RoomId or not C.Decorations[g.DecorId] then return nil,"InvalidHistoricalDecorSocket" end
   elseif g.PaidId~=nil or g.DecorSocketId~=nil or g.DecorId~=nil then return nil,"NeutralSourceCannotGrantOrCharge" end
   local row=copy(g);if g.PaidId then row.TankId=domain.Rows[g.PaidId].TankId end
   perFloor[g.FloorId][#perFloor[g.FloorId]+1]=row
  end
 end
 for _,list in pairs(perFloor)do table.sort(list,function(a,b)return a.Id<b.Id end)end
 return freeze({SourceSHA256=manifest.SourceSHA256,LayoutSHA256=manifest.LayoutSHA256,ManifestSHA256=manifest.ManifestSHA256,ByFloor=perFloor,ProtectedUntouchedCount=untouched,NativeActivationAllowed=false}),nil
end
local ctxFields={OwnerUserId=true,ViewerUserId=true,ViewerKind=true,PlotId=true,PlotGeneration=true,RouteRevision=true,SourceSHA256=true,LayoutSHA256=true,ProfileRevision=true,LayoutRevision=true,CurrentFloorId=true,ActualCurrentFloorVerified=true,AuthorizedRooms=true,Mobile=true,TrustedLiftTarget=true,VerifiedVisibleAdjacentFloor=true}
local targetFields={Token=true,LeaseKey=true,Origin=true,Target=true,TravelMode=true,Phase=true,ServerAuthorizedTarget=true}
local adjacentFields={LeaseKey=true,FloorId=true,VisibleWindowGeometryVerified=true}
local function sourceContext(compiled,c,p)
 if not only(c,ctxFields,16) or not int(c.OwnerUserId,1,9007199254740991) or not int(c.ViewerUserId,1,9007199254740991) or c.OwnerUserId~=p.OwnerUserId or (c.ViewerKind~="Owner" and c.ViewerKind~="Public") or (c.ViewerKind=="Owner" and c.ViewerUserId~=c.OwnerUserId) or not floors[c.CurrentFloorId] or c.ActualCurrentFloorVerified~=true or c.SourceSHA256~=compiled.SourceSHA256 or c.LayoutSHA256~=compiled.LayoutSHA256 or c.ProfileRevision~=p.Revision or not int(c.LayoutRevision,0,1e12) or type(c.Mobile)~="boolean" or not plain(c.AuthorizedRooms) then return nil,"InvalidTrustedPresentationContext" end
 local lk=leaseKey(c);if not lk then return nil,"InvalidTrustedPresentationLease" end
 local n=0;local bits={}
 for room,yes in pairs(c.AuthorizedRooms)do n+=1;if n>6 or not floorOf[room] or yes~=true then return nil,"InvalidAuthorizedRoomProjection" end;bits[#bits+1]=room end;table.sort(bits)
 local target=c.TrustedLiftTarget
 if target~=nil then
  if not only(target,targetFields,7) or target.LeaseKey~=lk or not int(target.Token,1,1e12) or target.Origin~=c.CurrentFloorId or not floors[target.Target] or target.Target==target.Origin or target.TravelMode~="StackPhysical" or (target.Phase~="Traveling" and target.Phase~="WaitingDocked") or target.ServerAuthorizedTarget~=true then return nil,"InvalidTrustedLiftTarget" end
  local possible=false;for room in pairs(c.AuthorizedRooms)do if floorOf[room]==target.Target then possible=true;break end end
  if not possible then return nil,"TargetFloorNotAuthorized" end
 end
 local adjacent=c.VerifiedVisibleAdjacentFloor
 if adjacent~=nil then
  if not only(adjacent,adjacentFields,3) or adjacent.LeaseKey~=lk or not floors[adjacent.FloorId] or math.abs(floors[adjacent.FloorId]-floors[c.CurrentFloorId])~=1 or adjacent.VisibleWindowGeometryVerified~=true then return nil,"UnverifiedAdjacentWindow" end
 end
 return {LeaseKey=lk,RoomKey=table.concat(bits,","),Target=target,Adjacent=adjacent},nil
end
local function allowed(g,c,p,owned)
 if c.AuthorizedRooms[g.RoomId]~=true then return false end
 local a=p.Aquarium;local k=a.Construction
 if c.ViewerKind=="Public" and (k.PublicRooms[g.RoomId]~=true or (g.TankId and k.PublicTanks[g.TankId]~=true))then return false end
 if g.Role=="PaidVisual"then return owned[g.PaidId]==true end
 if g.Role=="OwnedDecorationVisual"then local d=a.Decorations[g.DecorSocketId];return d~=nil and d.DecorId==g.DecorId end
 return g.Role=="NeutralBaselineVisual"
end
local function visualOwnershipStamp(p)
 local a=p.Aquarium;if not plain(a) or not plain(a.Construction) or not plain(a.Decorations) then return nil end
 local k=a.Construction
 if type(k.PurchasedBits)~="string" or #k.PurchasedBits~=221 or (k.PriorEditionPurchasedBits~=nil and (type(k.PriorEditionPurchasedBits)~="string" or #k.PriorEditionPurchasedBits~=221)) then return nil end
 local rows={}
 for _,q in ipairs({{k.PublicRooms,6,"R"},{k.PublicTanks,10,"T"},{a.Decorations,24,"D"}})do
  if not plain(q[1]) then return nil end;local n=0
  for id,v in pairs(q[1])do
   n+=1;if n>q[2] or type(id)~="string"then return nil end
   if q[3]=="D"then if not plain(v)or type(v.DecorId)~="string"then return nil end;rows[#rows+1]=q[3]..id.."="..v.DecorId
   elseif v==true then rows[#rows+1]=q[3]..id else return nil end
  end
 end
 table.sort(rows)
 return k.PurchasedBits.."|"..(k.PriorEditionPurchasedBits or "-").."|"..table.concat(rows,",")
end
function M.new(compiled,domain)return setmetatable({Compiled=compiled,Domain=domain,LastKey=nil,LastProfile=nil,LastPlan=nil,Work={PlanBuilds=0,SourceRowsScanned=0}},State)end
function State:Preview(profile,context)
 if not plain(profile) then self:Retire();return nil,"InvalidCanonicalProfile" end
 local c,err=sourceContext(self.Compiled,context,profile);if not c then self:Retire();return nil,err end
 local stamp=visualOwnershipStamp(profile);if not stamp then self:Retire();return nil,"InvalidCanonicalProfile" end
 local target=c.Target;local adj=c.Adjacent
 -- All values originate in trusted in-memory lease/profile authority. One
 -- state object per viewer; never use a client hash, never keep unbounded
 -- user or floor caches. A changed immutable profile object always rechecks.
 local key=table.concat({c.LeaseKey,tostring(context.OwnerUserId),tostring(context.ViewerUserId),context.ViewerKind,tostring(context.ProfileRevision),tostring(context.LayoutRevision),context.CurrentFloorId,c.RoomKey,tostring(context.Mobile),target and tostring(target.Token) or "-",target and target.Target or "-",target and target.Phase or "-",adj and adj.FloorId or "-",stamp},"|")
 if self.LastKey==key and self.LastProfile==profile then return self.LastPlan,nil end
 local ok,valid=pcall(P.Validate,profile,profile.OwnerUserId,self.Domain);if not ok or not valid or not profile.Aquarium.Construction then self:Retire();return nil,"InvalidCanonicalProfile" end
 local owned=self.Domain:EffectiveOwned(profile);if not owned then self:Retire();return nil,"InvalidHistoricalOwnership" end
 local near,far={},{};local nearTriangles,farTriangles=0,0
 self.Work.PlanBuilds+=1
 for _,g in ipairs(self.Compiled.ByFloor[context.CurrentFloorId])do
  self.Work.SourceRowsScanned+=1;if allowed(g,context,profile,owned)then near[#near+1]={Id=g.Id,SourceSHA256=g.NearSHA256};nearTriangles+=g.NearTriangles end
 end
 -- Warming a destination is metadata only; Lift server owns separately
 -- proven critical source/return pins. Never instantiate the target floor.
 -- One optional *actually visible* adjacent window can use verified far
 -- assets only. No previous-floor/full-building eager cache.
 if adj and not target then
  local budget=if context.Mobile then 60000 else 120000
  for _,g in ipairs(self.Compiled.ByFloor[adj.FloorId])do
   self.Work.SourceRowsScanned+=1
   if g.FarSHA256 and g.FarTriangles<=budget-farTriangles and allowed(g,context,profile,owned)then far[#far+1]={Id=g.Id,SourceSHA256=g.FarSHA256};farTriangles+=g.FarTriangles end
  end
 end
 local plan=freeze({SourceOnly=true,NativeActivationAllowed=false,LeaseKey=c.LeaseKey,CurrentNearFloor=context.CurrentFloorId,CurrentNearGroups=near,NearTriangles=nearTriangles,AdjacentFarFloor=if adj and not target then adj.FloorId else nil,AdjacentFarGroups=far,FarTriangles=farTriangles,
  TargetWarmMetadata=if target then {FloorId=target.Target,Token=target.Token,LeaseKey=c.LeaseKey,OnlyCriticalSourceFromLift=true} else nil,ProtectedServerSourceUntouched=true,AllOtherClientDecorDormant=true})
 self.LastKey=key;self.LastProfile=profile;self.LastPlan=plan
 return plan,nil
end
function State:Retire()self.LastKey=nil;self.LastProfile=nil;self.LastPlan=nil end
local tourContextFields={OwnerUserId=true,PlotId=true,PlotGeneration=true,RouteRevision=true,ProfileRevision=true,SourceSHA256=true,LayoutSHA256=true,ActualLeaseVerified=true}
function M.PublicTourAvailability(compiled,domain,profile,scope)
 -- Server-only candidate availability, not a client-provided public map.
 -- Every native visitor station additionally needs exact actual installed
 -- route/branch/tank/specimen/lift-return proof from the trusted driver.
 if not plain(profile) or not only(scope,tourContextFields,8) or scope.OwnerUserId~=profile.OwnerUserId or scope.ProfileRevision~=profile.Revision or scope.SourceSHA256~=compiled.SourceSHA256 or scope.LayoutSHA256~=compiled.LayoutSHA256 or scope.ActualLeaseVerified~=true then return nil,"InvalidTrustedTourContext" end
 local lk=leaseKey(scope);if not lk then return nil,"InvalidTrustedPresentationLease" end
 local ok,valid=pcall(P.Validate,profile,profile.OwnerUserId,domain)
 if not ok or not valid or not profile.Aquarium.Construction then return nil,"InvalidCanonicalProfile" end
 local a=profile.Aquarium;local construction=a.Construction
 local publicRooms=copy(construction.PublicRooms);local publicTanks={}
 for id in pairs(construction.PublicTanks)do
  local tank=a.Tanks[id];local catalog=C.Tanks[id]
  if tank and catalog and publicRooms[catalog.RoomId] then
   local occupancy=C.Occupancy.Plan(id,tank,profile.Specimens,C)
   if not occupancy then return nil,"InvalidPublicTankOccupancy" end
   if occupancy.FishCount>0 then publicTanks[id]={RoomId=catalog.RoomId,FloorId=floorOf[catalog.RoomId],FishCount=occupancy.FishCount} end
  end
 end
 return freeze({OwnerUserId=scope.OwnerUserId,PlotId=scope.PlotId,PlotGeneration=scope.PlotGeneration,RouteRevision=scope.RouteRevision,ProfileRevision=scope.ProfileRevision,SourceSHA256=scope.SourceSHA256,LayoutSHA256=scope.LayoutSHA256,LeaseKey=lk,PublicRooms=publicRooms,CandidatePublicTanks=publicTanks,RequiresActualRouteAndDockProof=true,NativeActivationAllowed=false}),nil
end
function M.BindNative()return nil,"NativeFloorPresentationCommissioningRequired"end
return table.freeze(M)
