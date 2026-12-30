--!nonstrict
-- Pure owner-facing interior design presentation, never purchase or placement
-- authority. Coordinates are LOCAL half-stud units, supplied by an adapter.
-- The actual OwnerAquariumModularFloorPolicy validates every request server-side.
local M={NativeActivationAllowed=false,MaxMoves=8}
local FLOOR={F01=true,F02=true,F03=true,F04=true,F05=true}
local REASONS={
 MalformedMoveBatch="Choose up to eight changes.",
 InvalidMoveRow="Choose a valid item.",
 UnverifiedLayoutContext="This floor is no longer available.",
 StaleOwnerProfile="Aquarium changed. Refresh the design.",
 StaleLayoutRevision="Layout changed. Refresh the design.",
 WrongOwnerFloor="Choose an item on this floor.",
 InvalidSnappedPlacement="Choose a grid location.",
 ImmutableSourceOrUnknownAsset="This exhibit is fixed.",
 ImmutableCanonicalTank="This exhibit is fixed.",
 TankNotOwnedOrIncompatible="Choose an owned, compatible tank.",
 OccupiedTankCannotMove="Move the fish out of this tank first.",
 DecorationNotOwnedOrIncompatible="Choose an owned, compatible decoration.",
 NoLayoutChange="Move or rotate an item first.",
 OutsideCompatibleBuildZone="Choose a spot inside the build area.",
 ProtectedCirculation="Keep the visitor path clear.",
 PlacementOverlap="That space is occupied.",
 ReturnRouteDisconnected="Keep a clear route back to the lift.",
 TankApproachDisconnected="Leave room in front of the tank.",
 LayoutMigrationRequired="Refresh the aquarium layout.",
 ExistingConstructionMigrationRequired="Refresh the aquarium layout.",
 NativeModularLayoutDisabled="Preview only. Saving is not available.",
 TooManyChanges="Apply or cancel the eight staged changes first.",
 PreviewUnavailable="Placement could not be checked. Try again.",
 InvalidSnapshot="Refresh the aquarium layout.",
 NoSelection="Choose an item first.",
 FutureReservationOnly="Reserve a future tank space. It is not built.",
 PlacementPending="Checking placement…",
 ChooseLocation="Choose a spot on the floor.",
 PreviewValid="Placement fits. Preview only.",
 ReadyToApply="Placement fits.",
 Saving="Applying changes…",
 LayoutUpdated="Layout updated.",
 Cancelled="Choose an item to begin.",
}
function M.reasonText(reason)
 return REASONS[reason] or "Placement is not available."
end
function M.needsRefresh(reason)
 return reason=="StaleOwnerProfile" or reason=="StaleLayoutRevision" or reason=="LayoutMigrationRequired" or reason=="ExistingConstructionMigrationRequired" or reason=="UnverifiedLayoutContext"
end
local function plain(v)return type(v)=="table" and getmetatable(v)==nil end
local function finite(v)return type(v)=="number" and v==v and v~=math.huge and v~=-math.huge end
local function integer(v,lo,hi)return finite(v) and v>=lo and v<=hi and math.floor(v)==v end
local function id(v)return type(v)=="string" and #v>=1 and #v<=100 and v:match("^[%w_:%-%.]+$")~=nil end
local function displayName(v)
 if type(v)~="string" or #v<1 or #v>72 or v:find("[%z\1-\31\127]") or not v:match("%S") then return false end
 local count=utf8.len(v)
 return count~=nil and count<=48
end
local function exact(t,fields,limit)
 if not plain(t)then return false end
 local n=0
 for k in pairs(t)do n+=1;if not fields[k] or n>limit then return false end end
 return true
end
local function sequence(t,limit)
 if not plain(t)then return nil end
 local n=0
 for k in pairs(t)do n+=1;if n>limit or not integer(k,1,limit)then return nil end end
 for i=1,n do if t[i]==nil then return nil end end
 return n
end
local function copy(p)
 return {ObjectId=p.ObjectId,AssetId=p.AssetId,X=p.X,Z=p.Z,Yaw=p.Yaw}
end
local function optionKey(objectId,assetId)return objectId.."\0"..assetId end
local function same(a,b)
 return a~=nil and b~=nil and a.ObjectId==b.ObjectId and a.AssetId==b.AssetId and a.X==b.X and a.Z==b.Z and a.Yaw==b.Yaw
end
local optionFields={ObjectId=true,AssetId=true,Name=true,Kind=true,FootprintHalfX=true,FootprintHalfZ=true,Movable=true,BlockReason=true,ReservationOnly=true}
local posFields={ObjectId=true,AssetId=true,X=true,Z=true,Yaw=true}
local snapshotFields={FloorId=true,LayoutRevision=true,ProfileRevision=true,GridStepUnits=true,UnitsPerStud=true,CoordinateLimitUnits=true,Options=true,Positions=true,SourceOnly=true,NativeActivationAllowed=true}
-- Sanitized local DTO only: never accept full profile or internal policy Preview.
-- Current authority: two half-stud units per stud and four units per snapped cell.
-- Limits are request-domain constraints, not assumptions about any room's shape.
function M.snapshot(raw)
 if not exact(raw,snapshotFields,10) or not FLOOR[raw.FloorId]
 or not integer(raw.LayoutRevision,0,1e12) or not integer(raw.ProfileRevision,0,1e12)
 or raw.GridStepUnits~=4 or (raw.UnitsPerStud~=nil and raw.UnitsPerStud~=2)
 or (raw.CoordinateLimitUnits~=nil and raw.CoordinateLimitUnits~=200)
 or (raw.SourceOnly~=nil and type(raw.SourceOnly)~="boolean")
 or (raw.NativeActivationAllowed~=nil and type(raw.NativeActivationAllowed)~="boolean") then return nil end
 if not sequence(raw.Options,96) or not sequence(raw.Positions,34) then return nil end
 local snap={FloorId=raw.FloorId,LayoutRevision=raw.LayoutRevision,ProfileRevision=raw.ProfileRevision,
  GridStepUnits=raw.GridStepUnits,UnitsPerStud=2,CoordinateLimitUnits=200,
  Options={},OptionsByKey={},Positions={},PositionsById={},
  SourceOnly=raw.SourceOnly~=false,NativeActivationAllowed=raw.NativeActivationAllowed==true and raw.SourceOnly==false}
 for _,o in ipairs(raw.Options)do
  if not exact(o,optionFields,9)or not id(o.ObjectId)or not id(o.AssetId)or not displayName(o.Name)
  or (o.Kind~="Tank"and o.Kind~="Decoration")
  or not integer(o.FootprintHalfX,2,120)or not integer(o.FootprintHalfZ,2,120)
  or (o.Movable~=nil and type(o.Movable)~="boolean")
  or (o.ReservationOnly~=nil and type(o.ReservationOnly)~="boolean")
  or (o.ReservationOnly==true and o.Kind~="Tank")
  or (o.BlockReason~=nil and(type(o.BlockReason)~="string"or REASONS[o.BlockReason]==nil))then return nil end
  local key=optionKey(o.ObjectId,o.AssetId)
  if snap.OptionsByKey[key] then return nil end
  local item={ObjectId=o.ObjectId,AssetId=o.AssetId,Name=o.Name,Kind=o.Kind,
   FootprintHalfX=o.FootprintHalfX,FootprintHalfZ=o.FootprintHalfZ,
   Movable=o.Movable~=false and o.BlockReason==nil,BlockReason=o.BlockReason,ReservationOnly=o.ReservationOnly==true}
  table.insert(snap.Options,item);snap.OptionsByKey[key]=item
 end
 local reservationIds={}
 for _,o in ipairs(snap.Options)do
  if o.ReservationOnly then
   if reservationIds[o.ObjectId] and reservationIds[o.ObjectId]~=o.AssetId then return nil end
   reservationIds[o.ObjectId]=o.AssetId
  end
 end
 for _,o in ipairs(snap.Options)do if reservationIds[o.ObjectId] and (not o.ReservationOnly or reservationIds[o.ObjectId]~=o.AssetId) then return nil end end
 table.sort(snap.Options,function(a,b)
  if a.Kind~=b.Kind then return a.Kind=="Tank"end
  if a.Name~=b.Name then return a.Name<b.Name end
  if a.ObjectId~=b.ObjectId then return a.ObjectId<b.ObjectId end
  return a.AssetId<b.AssetId
 end)
 for _,p in ipairs(raw.Positions)do
  if not exact(p,posFields,5)or not id(p.ObjectId)or not id(p.AssetId)
  or not integer(p.X,-200,200)or not integer(p.Z,-200,200)or p.X%4~=0 or p.Z%4~=0
  or not integer(p.Yaw,0,3)or snap.PositionsById[p.ObjectId]
  or not snap.OptionsByKey[optionKey(p.ObjectId,p.AssetId)]then return nil end
  local row=copy(p);snap.PositionsById[row.ObjectId]=row;table.insert(snap.Positions,row)
 end
 table.sort(snap.Positions,function(a,b)return a.ObjectId<b.ObjectId end)
 return snap
end
function M.option(snapshot,objectId,assetId)
 if not snapshot or not id(objectId)or not id(assetId)then return nil end
 return snapshot.OptionsByKey[optionKey(objectId,assetId)]
end
function M.snap(value,snapshot)
 if not snapshot or not finite(value)or math.abs(value)>snapshot.CoordinateLimitUnits then return nil end
 local step=snapshot.GridStepUnits
 local q=math.floor(value/step+.5)*step
 if not integer(q,-snapshot.CoordinateLimitUnits,snapshot.CoordinateLimitUnits)then return nil end
 return q
end
function M.placement(option,x,z,yaw,snapshot)
 if not option or not snapshot or not integer(yaw,0,3)then return nil end
 local xx,zz=M.snap(x,snapshot),M.snap(z,snapshot)
 if xx==nil or zz==nil then return nil end
 return {ObjectId=option.ObjectId,AssetId=option.AssetId,X=xx,Z=zz,Yaw=yaw}
end
function M.newDraft()
 return {MovesByObject={},Active=nil}
end
function M.count(draft)
 local n=0;for _ in pairs(draft.MovesByObject)do n+=1 end;return n
end
function M.stage(draft,snapshot,p)
 if not exact(p,posFields,5) or not snapshot then return false,"InvalidMoveRow"end
 if not integer(p.X,-snapshot.CoordinateLimitUnits,snapshot.CoordinateLimitUnits)or not integer(p.Z,-snapshot.CoordinateLimitUnits,snapshot.CoordinateLimitUnits)
 or p.X%snapshot.GridStepUnits~=0 or p.Z%snapshot.GridStepUnits~=0 or not integer(p.Yaw,0,3)then return false,"InvalidSnappedPlacement"end
 local option=M.option(snapshot,p.ObjectId,p.AssetId)
 if not option then return false,"TankNotOwnedOrIncompatible" end
 if not option.Movable then return false,option.BlockReason or "ImmutableCanonicalTank"end
 local old=draft.MovesByObject[p.ObjectId]
 if same(p,snapshot.PositionsById[p.ObjectId])then
  draft.MovesByObject[p.ObjectId]=nil
  draft.Active=copy(p)
  return true,old~=nil
 end
 if old==nil and M.count(draft)>=M.MaxMoves then return false,"TooManyChanges"end
 if same(p,old)then draft.Active=copy(p);return true,false end
 draft.MovesByObject[p.ObjectId]=copy(p);draft.Active=copy(p)
 return true,true
end
function M.select(draft,snapshot,option)
 if not option then return false,"NoSelection"end
 if not option.Movable then return false,option.BlockReason or "ImmutableCanonicalTank"end
 local previous=draft.MovesByObject[option.ObjectId]or snapshot.PositionsById[option.ObjectId]
 draft.Active=nil
 if previous then
  local p={ObjectId=option.ObjectId,AssetId=option.AssetId,X=previous.X,Z=previous.Z,Yaw=previous.Yaw}
  return M.stage(draft,snapshot,p)
 end
 return true,false
end
function M.request(snapshot,draft)
 if not snapshot then return nil end
 local moves={}
 for _,m in pairs(draft.MovesByObject)do table.insert(moves,copy(m))end
 if #moves<1 or #moves>M.MaxMoves then return nil end
 table.sort(moves,function(a,b)return a.ObjectId<b.ObjectId end)
 return {ExpectedLayoutRevision=snapshot.LayoutRevision,ExpectedProfileRevision=snapshot.ProfileRevision,Moves=moves}
end
function M.requestKey(request)
 if request==nil then return ""end
 local fields={tostring(request.ExpectedLayoutRevision),tostring(request.ExpectedProfileRevision)}
 for _,p in ipairs(request.Moves)do
  table.insert(fields,table.concat({p.ObjectId,p.AssetId,p.X,p.Z,p.Yaw},","))
 end
 return table.concat(fields,"|")
end
function M.samePosition(a,b)return same(a,b)end
function M.sameRequests(a,b)
 if not a or not b or a.ExpectedLayoutRevision~=b.ExpectedLayoutRevision or a.ExpectedProfileRevision~=b.ExpectedProfileRevision
 or not sequence(a.Moves,M.MaxMoves) or not sequence(b.Moves,M.MaxMoves)or #a.Moves~=#b.Moves then return false end
 for i,m in ipairs(a.Moves)do
  local o=b.Moves[i]
  if not exact(o,posFields,5)or not same(m,o)then return false end
 end
 return true
end
local replyFields={Ok=true,Reason=true,FloorId=true,PriorLayoutRevision=true,ExpectedProfileRevision=true,Moves=true,SourceOnly=true,NativeActivationAllowed=true,ReservationOnlyObjectIds=true}
-- Adapter response must be an exact sanitized echo of the request. The
-- adapter, not a network packet or the UI, owns local asynchronous correlation.
function M.previewReply(snapshot,request,raw)
 if not exact(raw,replyFields,9) or type(raw.Ok)~="boolean"or raw.FloorId~=snapshot.FloorId
 or raw.PriorLayoutRevision~=request.ExpectedLayoutRevision or raw.ExpectedProfileRevision~=request.ExpectedProfileRevision
 or not M.sameRequests(request,{ExpectedLayoutRevision=raw.PriorLayoutRevision,ExpectedProfileRevision=raw.ExpectedProfileRevision,Moves=raw.Moves})
 or (raw.SourceOnly~=nil and type(raw.SourceOnly)~="boolean")
 or (raw.NativeActivationAllowed~=nil and type(raw.NativeActivationAllowed)~="boolean")
 or (raw.Ok and raw.Reason~=nil) then return nil end
 if not raw.Ok then
  return {Ok=false,Reason=if type(raw.Reason)=="string"and REASONS[raw.Reason]then raw.Reason else "PreviewUnavailable"}
 end
 local expected={}
 local expectedCount=0
 for _,move in ipairs(request.Moves)do
  local option=M.option(snapshot,move.ObjectId,move.AssetId)
  if not option then return nil end
  if option.ReservationOnly then expected[move.ObjectId]=true;expectedCount+=1 end
 end
 local reservations=raw.ReservationOnlyObjectIds or {}
 if sequence(reservations,M.MaxMoves)~=expectedCount then return nil end
 local seen={}
 for _,objectId in ipairs(reservations)do
  if not expected[objectId] or seen[objectId]then return nil end
  seen[objectId]=true
 end
 return {Ok=true,Reason=nil,NativeActivationAllowed=raw.NativeActivationAllowed==true and raw.SourceOnly==false}
end
return table.freeze(M)
