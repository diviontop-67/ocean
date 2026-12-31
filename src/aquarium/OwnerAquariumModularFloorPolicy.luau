--!nonstrict
-- Source-only server policy for independently streamed, player-designed floors.
-- No remotes, stores, prices, grants, native placement, or startup registration.
-- A layout record stores only positions; canonical aquarium state remains authoritative.
local offlineRequire:any=require -- local Lune source harness only
local Canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumCanonicalDependencies"))else offlineRequire("./OwnerAquariumCanonicalDependencies")
local C=Canonical.Catalog
local P=Canonical.Profile
local M={NativeActivationAllowed=false,SchemaVersion=1,UnitsPerStud=2,GridStep=4,WalkRadius=6,MaxMoves=8}
local EXPECTED_EDITION="8f8c019e49eb1458316e1ca3eee775b2d0e85d8e33ed2e3ab22bce6f6c06a12b"
local FLOOR_OF={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local FLOOR_IDS={"F01","F02","F03","F04","F05"}
local function int(n,lo,hi)return type(n)=="number" and n>=lo and n<=hi and n==math.floor(n) end
local function identifier(s)return type(s)=="string" and #s>=1 and #s<=100 and s:match("^[%w_:%-%.]+$")~=nil end
local function digest(s)return type(s)=="string" and #s==64 and s:match("^[0-9a-f]+$")~=nil end
local function plain(t)return type(t)=="table" and getmetatable(t)==nil end
local function only(t,fields,max)
 if not plain(t) then return false end
 local n=0;for k in pairs(t) do n+=1;if n>max or not fields[k] then return false end end;return true
end
local function seq(t,max)
 if not plain(t) then return nil end
 local n=0;for k in pairs(t) do n+=1;if n>max or not int(k,1,max) then return nil end end
 for i=1,n do if t[i]==nil then return nil end end;return n
end
local function copy(t)
 if type(t)~="table" then return t end
 local r={};for k,v in pairs(t) do r[k]=copy(v) end;return r
end
local function freeze(t)
 for _,v in pairs(t) do if type(v)=="table" and not table.isfrozen(v) then freeze(v) end end
 return table.freeze(t)
end
local function count(t)local n=0;for _ in pairs(t) do n+=1 end;return n end
local function coordinate(n)return type(n)=="number" and n>=-200 and n<=200 end
local function rect(r)
 return seq(r,4)==4 and coordinate(r[1]) and coordinate(r[2]) and coordinate(r[3]) and coordinate(r[4]) and r[1]<r[3] and r[2]<r[4]
end
local function within(a,b)return a[1]>=b[1] and a[2]>=b[2] and a[3]<=b[3] and a[4]<=b[4] end
local function intersects(a,b)return a[1]<b[3] and a[3]>b[1] and a[2]<b[4] and a[4]>b[2] end
local function pointIn(x,z,r)return x>=r[1] and x<=r[3] and z>=r[2] and z<=r[4] end
local function expand(r,n)return {r[1]-n,r[2]-n,r[3]+n,r[4]+n} end
local function snap(n,step)return int(n,-200,200) and n%step==0 end
local function same(a,b)return a and b and a.AssetId==b.AssetId and a.X==b.X and a.Z==b.Z and a.Yaw==b.Yaw end
local positionFields={AssetId=true,X=true,Z=true,Yaw=true}
local function position(p)
 return only(p,positionFields,4) and identifier(p.AssetId) and snap(p.X,M.GridStep) and snap(p.Z,M.GridStep) and int(p.Yaw,0,3)
end
local function box(asset,p)
 local w,d=asset.Width/2,asset.Depth/2;if p.Yaw%2==1 then w,d=d,w end
 return {p.X-w,p.Z-d,p.X+w,p.Z+d}
end
local function faceApproach(r,p)
 -- +Z front at rotation zero, then +X, -Z, -X. Require a real
 -- reachable visitor walkway center outside the tank occupied envelope.
 local gap=M.WalkRadius;local length=gap+M.GridStep*2
 if p.Yaw==0 then return {r[1],r[4]+gap,r[3],r[4]+length}
 elseif p.Yaw==1 then return {r[3]+gap,r[2],r[3]+length,r[4]}
 elseif p.Yaw==2 then return {r[1],r[2]-length,r[3],r[2]-gap}
 else return {r[1]-length,r[2],r[1]-gap,r[4]} end
end
local function coveredByUnion(r,list)
 -- Exact orthogonal source polygons are decomposed into bounded rectangles;
 -- allow a valid footprint spanning adjoining rectangles, not a forced slot.
 local edges={r[1],r[3]}
 for _,z in ipairs(list) do
  if intersects(r,z) then edges[#edges+1]=math.max(r[1],z[1]);edges[#edges+1]=math.min(r[3],z[3]) end
 end
 table.sort(edges)
 for i=1,#edges-1 do
  local lo,hi=edges[i],edges[i+1]
  if hi-lo>1e-8 then
   local spans={}
   for _,z in ipairs(list) do if z[1]<=lo+1e-8 and z[3]>=hi-1e-8 and z[2]<r[4] and z[4]>r[2] then spans[#spans+1]={math.max(r[2],z[2]),math.min(r[4],z[4])} end end
   table.sort(spans,function(a,b)return a[1]<b[1] end)
   local top=r[2]
   for _,q in ipairs(spans) do if q[1]>top+1e-8 then break end;top=math.max(top,q[2]) end
   if top<r[4]-1e-8 then return false end
  end
 end
 return true
end
local function onFloor(room)return FLOOR_OF[room] end
local function objectRoom(objectId)
 local tank=C.Tanks[objectId];if tank then return tank.RoomId,"Tank" end
 local room=C.DecorationSockets[objectId];if room then return room,"Decoration" end
 return nil,nil
end
local function exactCanonical(domain)
 return type(domain)=="table" and domain.SourceSHA256==EXPECTED_EDITION and #domain.Keys==884 and #domain.TankKeys==10
end
local function validateProfile(domain,p)
 if not plain(p) or not int(p.OwnerUserId,1,9007199254740991) or not int(p.Revision,0,1e12) or p.SchemaVersion~=domain.SchemaVersion or not plain(p.Aquarium) or not plain(p.Aquarium.Construction) then return nil,"ExistingConstructionMigrationRequired" end
 if not plain(p.Aquarium.Tanks) or not plain(p.Aquarium.Decorations) or not plain(p.Specimens) then return nil,"InvalidAquariumProfile" end
 -- The trusted canonical reader retains prior-edition pending rights exactly.
 local ok,valid=pcall(P.Validate,p,p.OwnerUserId,domain)
 if not ok or not valid then return nil,"InvalidAquariumProfile" end
 local owned=domain:Decode(p.Aquarium.Construction.PurchasedBits)
 if not owned then return nil,"InvalidHistoricalBits" end
 return {Owned=owned,Effective=domain:EffectiveOwned(p,owned)},nil
end
local specFields={SourceSHA256=true,LayoutSHA256=true,EditionSHA256=true,Floors=true,Assets=true,Defaults=true,NativeCommissioned=true}
local floorFields={Bounds=true,Zones=true,Protected=true,NavAnchors=true,Blocked=true,FixedApexReserve=true}
local assetFields={Kind=true,LogicalId=true,DecorId=true,Width=true,Depth=true,SourceSHA256=true,Movable=true}
function M.Compile(spec,domain)
 if not exactCanonical(domain) or not only(spec,specFields,7) or not digest(spec.SourceSHA256) or not digest(spec.LayoutSHA256) or spec.EditionSHA256~=EXPECTED_EDITION or spec.NativeCommissioned~=false then return nil,"InvalidSourceOnlyLayout" end
 if not plain(spec.Floors) or count(spec.Floors)~=5 or not plain(spec.Assets) or count(spec.Assets)>96 or not plain(spec.Defaults) or count(spec.Defaults)>34 then return nil,"InvalidLayoutInventory" end
 for _,fid in ipairs(FLOOR_IDS) do
  local f=spec.Floors[fid]
  if not only(f,floorFields,6) or not rect(f.Bounds) or f.Bounds[3]-f.Bounds[1]>320 or f.Bounds[4]-f.Bounds[2]>320 or not plain(f.Zones) then return nil,"InvalidFloor" end
  local zones=0
  for room,rs in pairs(f.Zones) do
   zones+=1;if zones>2 or onFloor(room)~=fid or not seq(rs,64) or #rs<1 then return nil,"InvalidBranchZone" end
   for _,r in ipairs(rs) do
    if not rect(r) or not within(r,f.Bounds) then return nil,"InvalidBuildZone" end
    -- River and Brine cannot borrow another branch's paid visual placement.
    if (room=="RiverGallery" and r[3]>-16) or (room=="BrineGallery" and r[1]<16) then return nil,"CrossBranchBuildZone" end
   end
  end
  for room,expected in pairs(FLOOR_OF) do if expected==fid and f.Zones[room]==nil then return nil,"MissingBranchZone" end end
  if not seq(f.Protected,64) or #f.Protected<1 or not seq(f.NavAnchors,16) or #f.NavAnchors<2 then return nil,"MissingSafetyRoutes" end
  for _,r in ipairs(f.Protected) do if not rect(r) or not within(r,f.Bounds) then return nil,"InvalidProtectedRoute" end end
  if not seq(f.Blocked,16) then return nil,"MissingFixedPhysicalObstacles" end
  for _,r in ipairs(f.Blocked) do if not rect(r) or not within(r,f.Bounds) then return nil,"InvalidFixedObstacle" end end
  if fid=="F05" then
   if not rect(f.FixedApexReserve) or not within(f.FixedApexReserve,f.Bounds) then return nil,"InvalidApexReserve" end
  elseif f.FixedApexReserve~=nil then return nil,"UnexpectedApexReserve" end
  for _,a in ipairs(f.NavAnchors) do
   if seq(a,2)~=2 or not snap(a[1],M.GridStep) or not snap(a[2],M.GridStep) or not within({a[1]-M.WalkRadius,a[2]-M.WalkRadius,a[1]+M.WalkRadius,a[2]+M.WalkRadius},f.Bounds) then return nil,"InvalidNavAnchor" end
   local safe=false
   for _,r in ipairs(f.Protected) do if pointIn(a[1],a[2],r) then safe=true;break end end
   if not safe then return nil,"UnprotectedNavAnchor" end
  end
 end
 for id,a in pairs(spec.Assets) do
  if not identifier(id) or not only(a,assetFields,7) or not int(a.Width,4,240) or a.Width%2~=0 or not int(a.Depth,4,240) or a.Depth%2~=0 or not digest(a.SourceSHA256) or type(a.Movable)~="boolean" then return nil,"InvalidSourceAsset" end
  if a.Kind=="Tank" then
   if not C.Tanks[a.LogicalId] or a.DecorId~=nil then return nil,"UnknownCanonicalTankAsset" end
   if a.LogicalId=="TankApexA" and a.Movable~=false then return nil,"ImmutableApexSourceRequired" end
  elseif a.Kind=="Decoration" then if not C.Decorations[a.DecorId] or a.LogicalId~=nil then return nil,"UnknownOwnedDecorationAsset" end
  else return nil,"UnsupportedAssetRole" end
 end
 local compiled={Spec=freeze(copy(spec))}
 for objectId,p in pairs(compiled.Spec.Defaults) do
  local room,kind=objectRoom(objectId);if not room or not position(p) then return nil,"InvalidDefaultPlacement" end
  local a=compiled.Spec.Assets[p.AssetId]
  if not a or a.Kind~=kind or (kind=="Tank" and a.LogicalId~=objectId) then return nil,"InvalidDefaultPlacement" end
 end
 for id in pairs(C.Tanks) do if compiled.Spec.Defaults[id]==nil then return nil,"MissingCanonicalTank" end end
 -- Reserve each historical decoration socket. The default shape is the
 -- conservative largest envelope, so all four actual owned variants can
 -- be migrated without losing their old socket ownership.
 for id in pairs(C.DecorationSockets) do
  local p=compiled.Spec.Defaults[id]
  if not p then return nil,"MissingHistoricalDecorationSocket" end
  local base=compiled.Spec.Assets[p.AssetId]
  for decorId in pairs(C.Decorations) do
   local found=false
   for _,a in pairs(compiled.Spec.Assets) do if a.Kind=="Decoration" and a.DecorId==decorId and a.Width<=base.Width and a.Depth<=base.Depth then found=true;break end end
   if not found then return nil,"HistoricalDecorationVariantNotBound" end
  end
 end
 local good,why=M.CheckGeometry(compiled,compiled.Spec.Defaults)
 if not good then return nil,why end
 return table.freeze(compiled),nil
end
-- Deterministic bounded BFS on 2-stud centers, with 6-stud-wide conservative
-- walking envelope. Protected path rectangles are never placeable. Actual
-- glass/collision/refuge and sweep tests remain independently commissioned.
local function checkGeometry(compiled,positions,onlyFloor)
 local spec=compiled.Spec
 if not plain(positions) or count(positions)>34 then return false,"InvalidPositions" end
 local rows={};for _,fid in ipairs(FLOOR_IDS) do rows[fid]={} end
 for id,p in pairs(positions) do
  local room,kind=objectRoom(id);if not room or not position(p) then return false,"InvalidPlacement" end
  local asset=spec.Assets[p.AssetId]
  if not asset or asset.Kind~=kind or (kind=="Tank" and asset.LogicalId~=id) then return false,"IncompatibleAsset" end
  local fid=onFloor(room);local f=spec.Floors[fid];local r=box(asset,p)
  if kind=="Tank" then
   local default=spec.Defaults[id]
   local canonical=default and spec.Assets[default.AssetId]
   if canonical and not canonical.Movable and (p.AssetId~=default.AssetId or p.X~=default.X or p.Z~=default.Z or p.Yaw~=default.Yaw) then return false,"ImmutableCanonicalTank" end
  end
  local reserve=f.FixedApexReserve
  local inside=if id=="TankApexA" and reserve then within(r,reserve) else coveredByUnion(r,f.Zones[room])
  if not within(r,f.Bounds) or not inside then return false,"OutsideCompatibleBuildZone" end
  if reserve and id~="TankApexA" and intersects(r,reserve) then return false,"ProtectedApexSignature" end
  for _,obstacle in ipairs(f.Blocked) do if intersects(r,obstacle) then return false,"FixedPhysicalObstacle" end end
  for _,safe in ipairs(f.Protected) do if intersects(r,safe) then return false,"ProtectedCirculation" end end
  for _,prior in ipairs(rows[fid]) do if intersects(expand(r,2),prior.Box) then return false,"PlacementOverlap" end end
  rows[fid][#rows[fid]+1]={Id=id,Box=r,Approach=if kind=="Tank" then faceApproach(r,p) else nil}
 end
 for id in pairs(C.Tanks) do if positions[id]==nil then return false,"MissingCanonicalTank" end end
 local visits,verified=0,0
 for _,fid in ipairs(FLOOR_IDS) do
  if onlyFloor~=nil and fid~=onlyFloor then continue end
  verified+=1
  local f=spec.Floors[fid];local b=f.Bounds;local step=M.GridStep;local radius=M.WalkRadius
  local obstacles={};for _,r in ipairs(rows[fid]) do obstacles[#obstacles+1]=expand(r.Box,radius) end;for _,r in ipairs(f.Blocked) do obstacles[#obstacles+1]=expand(r,radius) end
  local x0=math.ceil((b[1]+radius)/step)*step;local x1=math.floor((b[3]-radius)/step)*step
  local z0=math.ceil((b[2]+radius)/step)*step;local z1=math.floor((b[4]-radius)/step)*step
  local width=math.floor((x1-x0)/step)+1;local height=math.floor((z1-z0)/step)+1
  if width<1 or height<1 or width*height>6400 then return false,"NavigationBudget" end
  local function index(x,z)
   if x<x0 or x>x1 or z<z0 or z>z1 then return nil end
   return math.floor((z-z0)/step)*width+math.floor((x-x0)/step)+1
  end
  local function traversable(x,z)
   for _,r in ipairs(obstacles) do if x>r[1] and x<r[3] and z>r[2] and z<r[4] then return false end end
   return true
  end
  local first=f.NavAnchors[1];local start=index(first[1],first[2])
  if not start or not traversable(first[1],first[2]) then return false,"ArrivalBlocked" end
  local seen={[start]=true};local queue={start};local head=1
  local neighbors={{-step,0},{step,0},{0,-step},{0,step}}
  while head<=#queue do
   local k=queue[head];head+=1;visits+=1
   local x=x0+((k-1)%width)*step;local z=z0+math.floor((k-1)/width)*step
   for _,d in ipairs(neighbors) do
    local nx,nz=x+d[1],z+d[2];local nk=index(nx,nz)
    if nk and not seen[nk] and traversable(nx,nz) then
     -- Sweep each axis-aligned edge, not just endpoint samples. Avoid
     -- crossing a narrow inflated rectangle between two valid grid nodes.
     local blocked=false
     for _,r in ipairs(obstacles) do
      if nx==x then
       if x>r[1] and x<r[3] and math.min(z,nz)<r[4] and math.max(z,nz)>r[2] then blocked=true;break end
      elseif z>r[2] and z<r[4] and math.min(x,nx)<r[3] and math.max(x,nx)>r[1] then
       blocked=true;break
      end
     end
     if not blocked then seen[nk]=true;queue[#queue+1]=nk end
    end
   end
  end
  for _,a in ipairs(f.NavAnchors) do if not seen[index(a[1],a[2])] then return false,"ReturnRouteDisconnected" end end
  for _,r in ipairs(rows[fid]) do if r.Approach then
   local a=r.Approach;local found=false
   for x=math.max(x0,math.ceil(a[1]/step)*step),math.min(x1,math.floor(a[3]/step)*step),step do
    for z=math.max(z0,math.ceil(a[2]/step)*step),math.min(z1,math.floor(a[4]/step)*step),step do if seen[index(x,z)] then found=true;break end end
    if found then break end
   end
   if not found then return false,"TankApproachDisconnected" end
  end end
 end
 return true,{VisitedGridCells=visits,VerifiedBFSFloorCount=verified,NativePathfindingVerified=false}
end
function M.CheckGeometry(compiled,positions)return checkGeometry(compiled,positions,nil) end
local recordFields={Version=true,OwnerUserId=true,CatalogVersion=true,LayoutSHA256=true,Revision=true,Positions=true}
local function readVerified(compiled,domain,profile,record,ownership,onlyFloor)
 local spec=compiled.Spec
 local stored={}
 if record~=nil then
  if not only(record,recordFields,6) or record.Version~=M.SchemaVersion or record.OwnerUserId~=profile.OwnerUserId or record.CatalogVersion~=domain.CatalogVersion or not int(record.Revision,0,1e12) or not plain(record.Positions) or count(record.Positions)>34 then return nil,"InvalidLayoutRecord" end
  if record.LayoutSHA256~=spec.LayoutSHA256 then return nil,"LayoutMigrationRequired" end
  for id,p in pairs(record.Positions) do
   local room,kind=objectRoom(id)
   if not room or not position(p) or not spec.Assets[p.AssetId] then return nil,"InvalidStoredPlacement" end
   local asset=spec.Assets[p.AssetId]
   if asset.Kind~=kind or (kind=="Tank" and asset.LogicalId~=id) then return nil,"InvalidStoredPlacement" end
   stored[id]=copy(p)
  end
 end
 local positions=copy(spec.Defaults)
 -- The complete blueprint reserves all historically entitled logical tank
 -- and decoration identities (even locked). ActiveOwnedCandidates contains
 -- only currently-owned things. A changed legacy socket variant keeps its
 -- position only if the new exact conservative source asset actually fits.
 for id,p in pairs(stored) do
  positions[id]=copy(p)
 end
 for id,owned in pairs(profile.Aquarium.Decorations) do
  local p=positions[id];if not p then return nil,"HistoricalDecorationPlacementMissing" end
  local a=spec.Assets[p.AssetId]
  if not a or a.Kind~="Decoration" then return nil,"InvalidStoredDecoration" end
  if a.DecorId~=owned.DecorId then
   local candidate=nil
   for key,v in pairs(spec.Assets) do
    if v.Kind=="Decoration" and v.DecorId==owned.DecorId and (not candidate or key<candidate) then candidate=key end
   end
   if not candidate then return nil,"DecorationVariantMigrationRequired" end
   p=copy(p);p.AssetId=candidate;positions[id]=p
  end
 end
 local ok,geometry=checkGeometry(compiled,positions,onlyFloor);if not ok then return nil,geometry end
 local active={}
 for id,p in pairs(positions) do
  local _,kind=objectRoom(id)
  if kind=="Tank" and profile.Aquarium.Tanks[id]~=nil then active[id]=copy(p)
  elseif kind=="Decoration" and profile.Aquarium.Decorations[id]~=nil then active[id]=copy(p) end
 end
 return {Record={Version=M.SchemaVersion,OwnerUserId=profile.OwnerUserId,CatalogVersion=domain.CatalogVersion,LayoutSHA256=spec.LayoutSHA256,Revision=if record then record.Revision else 0,Positions=stored},
  BlueprintPositions=positions,ActiveOwnedCandidates=active,HistoricalPurchasedCount=count(ownership.Owned),HistoricalEffectiveCount=count(ownership.Effective),Geometry=geometry,SourceOnly=true,NativeActivationAllowed=false},nil
end
function M.Read(compiled,domain,profile,record)
 local ownership,why=validateProfile(domain,profile);if not ownership then return nil,why end
 return readVerified(compiled,domain,profile,record,ownership)
end
local requestFields={ExpectedLayoutRevision=true,ExpectedProfileRevision=true,Moves=true}
local moveFields={ObjectId=true,AssetId=true,X=true,Z=true,Yaw=true}
local contextFields={OwnerUserId=true,PlotId=true,PlotGeneration=true,RouteRevision=true,SourceSHA256=true,LayoutSHA256=true,ProfileRevision=true,CurrentFloorId=true}
function M.PreviewMoves(compiled,domain,profile,record,context,request)
 local spec=compiled.Spec
 if not only(context,contextFields,8) or not identifier(context.PlotId) or not int(context.PlotGeneration,1,1e12) or not int(context.RouteRevision,0,1e12) or not spec.Floors[context.CurrentFloorId] or context.SourceSHA256~=spec.SourceSHA256 or context.LayoutSHA256~=spec.LayoutSHA256 then return nil,"UnverifiedLayoutContext" end
 if not only(request,requestFields,3) or not seq(request.Moves,M.MaxMoves) or #request.Moves<1 then return nil,"MalformedMoveBatch" end
 if not plain(profile) or profile.OwnerUserId~=context.OwnerUserId or context.ProfileRevision~=profile.Revision or request.ExpectedProfileRevision~=profile.Revision then return nil,"StaleOwnerProfile" end
 local ownership,invalid=validateProfile(domain,profile);if not ownership then return nil,invalid end
 local view,why=readVerified(compiled,domain,profile,record,ownership);if not view then return nil,why end
 if request.ExpectedLayoutRevision~=view.Record.Revision or not int(view.Record.Revision,0,1e12-1) then return nil,"StaleLayoutRevision" end
 local newRecord=copy(view.Record);local unique={};local reservationOnly={};local changed=false
 for _,m in ipairs(request.Moves) do
  if not only(m,moveFields,5) or not identifier(m.ObjectId) or unique[m.ObjectId] then return nil,"InvalidMoveRow" end
  unique[m.ObjectId]=true
  local room,kind=objectRoom(m.ObjectId)
  if not room or onFloor(room)~=context.CurrentFloorId then return nil,"WrongOwnerFloor" end
  local p={AssetId=m.AssetId,X=m.X,Z=m.Z,Yaw=m.Yaw}
  if not position(p) then return nil,"InvalidSnappedPlacement" end
  local a=spec.Assets[p.AssetId]
  if not a or not a.Movable or a.Kind~=kind then return nil,"ImmutableSourceOrUnknownAsset" end
  if kind=="Tank" then
   local defaultAsset=spec.Assets[spec.Defaults[m.ObjectId].AssetId]
   if not defaultAsset.Movable then return nil,"ImmutableCanonicalTank" end
   local t=profile.Aquarium.Tanks[m.ObjectId]
   if a.LogicalId~=m.ObjectId then return nil,"TankNotOwnedOrIncompatible" end
   if not t then
    -- A locked witness is blueprint-only; same canonical default source
    -- identity, no shape/asset grant, no future-branch purchases implied.
    if p.AssetId~=spec.Defaults[m.ObjectId].AssetId or (room~="StarterHall" and profile.Aquarium.Rooms[room]~=true) then return nil,"TankNotOwnedOrIncompatible" end
    reservationOnly[#reservationOnly+1]=m.ObjectId
   else
    local occupancy=C.Occupancy.Plan(m.ObjectId,t,profile.Specimens,C)
    if not occupancy or #occupancy.Ids>0 then return nil,"OccupiedTankCannotMove" end
   end
  else
   local owned=profile.Aquarium.Decorations[m.ObjectId]
   if not owned or owned.DecorId~=a.DecorId or profile.Aquarium.Rooms[room]~=true then return nil,"DecorationNotOwnedOrIncompatible" end
  end
  if not same(view.BlueprintPositions[m.ObjectId],p) then changed=true;newRecord.Positions[m.ObjectId]=p end
 end
 if not changed then return nil,"NoLayoutChange" end
 newRecord.Revision+=1
 -- Prior read verified all five floors. Same trusted profile and layout
 -- revision, only current floor moves were admitted. Re-run the full
 -- footprint/overlap checks and only that floor's BFS; never reallocate
 -- the other four unchanged graphs for one design click.
 local nextView,err=readVerified(compiled,domain,profile,newRecord,ownership,context.CurrentFloorId)
 if not nextView then return nil,err end
 -- No native write here. A future trusted server adapter must recheck actual
 -- in-memory lease and commissioned source, then perform atomic CAS against
 -- prior layout/profile revisions. Never trust client readiness or move authority.
 return {SourceOnly=true,NativeActivationAllowed=false,PriorLayoutRevision=view.Record.Revision,ExpectedProfileRevision=profile.Revision,
  OwnerUserId=context.OwnerUserId,PlotId=context.PlotId,PlotGeneration=context.PlotGeneration,RouteRevision=context.RouteRevision,
  SourceSHA256=context.SourceSHA256,LayoutSHA256=context.LayoutSHA256,ReservationOnlyObjectIds=reservationOnly,AllOtherFloorsReusedPriorExactValidation=true,PriorVerifiedBFSGridSamples=view.Geometry.VisitedGridCells,Preview=nextView},nil
end
function M.Commit()return false,"NativeModularLayoutDisabled" end
return table.freeze(M)
