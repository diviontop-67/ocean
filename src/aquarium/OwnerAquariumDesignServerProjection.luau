--!nonstrict
-- Thin source-only server adapter for the player's modular builder UI.
-- No RemoteEvent wiring, store writes, purchases, arbitrary assets or native
-- admission. Context comes from actual trusted owner/current-floor lease.
local offlineRequire:any=require -- local Lune source harness only
local Canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumCanonicalDependencies"))else offlineRequire("./OwnerAquariumCanonicalDependencies")
local C=Canonical.Catalog
local Policy=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumModularFloorPolicy"))else offlineRequire("./OwnerAquariumModularFloorPolicy")
local M={NativeActivationAllowed=false}
local floors={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local validFloor={F01=true,F02=true,F03=true,F04=true,F05=true}
local function plain(t)return type(t)=="table" and getmetatable(t)==nil end
local function int(v,a,b)return type(v)=="number" and v>=a and v<=b and v==math.floor(v)end
local function id(v)return type(v)=="string" and #v>=1 and #v<=100 and v:match("^[%w_:%-%.]+$")~=nil end
local function only(t,fields,max)if not plain(t)then return false end;local n=0;for k in pairs(t)do n+=1;if n>max or not fields[k]then return false end end;return true end
local contextFields={OwnerUserId=true,PlotId=true,PlotGeneration=true,RouteRevision=true,SourceSHA256=true,LayoutSHA256=true,ProfileRevision=true,CurrentFloorId=true}
local function validContext(compiled,profile,c)
 return plain(profile) and only(c,contextFields,8) and c.OwnerUserId==profile.OwnerUserId and c.ProfileRevision==profile.Revision and id(c.PlotId) and int(c.PlotGeneration,1,1e12) and int(c.RouteRevision,0,1e12) and c.SourceSHA256==compiled.Spec.SourceSHA256 and c.LayoutSHA256==compiled.Spec.LayoutSHA256 and validFloor[c.CurrentFloorId]==true
end
local function obj(id)
 if C.Tanks[id]then return C.Tanks[id].RoomId,"Tank"end
 if C.DecorationSockets[id]then return C.DecorationSockets[id],"Decoration"end
 return nil,nil
end
local function label(objectId,kind,a)
 if kind=="Tank"then local t=C.Tanks[objectId];return t.Name or t.DisplayName or objectId:gsub("^Tank","Tank ")end
 return C.Decorations[a.DecorId].Name
end
function M.Snapshot(compiled,domain,profile,record,context)
 if not validContext(compiled,profile,context)then return nil,"UnverifiedLayoutContext"end
 local view,err=Policy.Read(compiled,domain,profile,record);if not view then return nil,err end
 local snap={FloorId=context.CurrentFloorId,LayoutRevision=view.Record.Revision,ProfileRevision=profile.Revision,GridStepUnits=Policy.GridStep,UnitsPerStud=Policy.UnitsPerStud,CoordinateLimitUnits=200,Options={},Positions={},SourceOnly=true,NativeActivationAllowed=false}
 for id,pos in pairs(view.BlueprintPositions)do
  local room,kind=obj(id)
  if floors[room]~=context.CurrentFloorId then continue end
  local owned=view.ActiveOwnedCandidates[id]~=nil
  local reserved=kind=="Tank" and not owned and (room=="StarterHall" or profile.Aquarium.Rooms[room]==true)
  if not owned and not reserved then continue end
  local occupied=false
  if kind=="Tank" and owned then
   local plan=C.Occupancy.Plan(id,profile.Aquarium.Tanks[id],profile.Specimens,C)
   occupied=not plan or #plan.Ids>0
  end
  local defaultId=compiled.Spec.Defaults[id].AssetId
  for aid,a in pairs(compiled.Spec.Assets)do
   local compatible=(kind=="Tank" and a.Kind=="Tank" and a.LogicalId==id and (not reserved or aid==defaultId)) or (kind=="Decoration" and a.Kind=="Decoration" and a.DecorId==profile.Aquarium.Decorations[id].DecorId)
   if compatible then
    local movable=a.Movable and (kind~="Tank" or compiled.Spec.Assets[defaultId].Movable) and not occupied
    local why=if movable then nil elseif occupied then "OccupiedTankCannotMove" else "ImmutableCanonicalTank"
    snap.Options[#snap.Options+1]={ObjectId=id,AssetId=aid,Name=label(id,kind,a),Kind=kind,FootprintHalfX=a.Width/2,FootprintHalfZ=a.Depth/2,Movable=movable,BlockReason=why,ReservationOnly=reserved}
   end
  end
  snap.Positions[#snap.Positions+1]={ObjectId=id,AssetId=pos.AssetId,X=pos.X,Z=pos.Z,Yaw=pos.Yaw}
 end
 if #snap.Options>96 or #snap.Positions>34 then return nil,"BuilderOptionsExceeded"end
 table.sort(snap.Options,function(a,b)return (a.ObjectId.."|"..a.AssetId)<(b.ObjectId.."|"..b.AssetId)end)
 table.sort(snap.Positions,function(a,b)return a.ObjectId<b.ObjectId end)
 return snap,nil
end
local reqFields={ExpectedLayoutRevision=true,ExpectedProfileRevision=true,Moves=true}
local moveFields={ObjectId=true,AssetId=true,X=true,Z=true,Yaw=true}
local function safeEcho(request)
 if not only(request,reqFields,3) or not int(request.ExpectedLayoutRevision,0,1e12) or not int(request.ExpectedProfileRevision,0,1e12) or not plain(request.Moves)then return nil end
 local n=0;for k in pairs(request.Moves)do n+=1;if n>Policy.MaxMoves or not int(k,1,Policy.MaxMoves)then return nil end end;if n<1 then return nil end
 local result={}
 for i=1,n do local m=request.Moves[i]
  if not only(m,moveFields,5) or not id(m.ObjectId) or not id(m.AssetId) or not int(m.X,-200,200) or not int(m.Z,-200,200) or not int(m.Yaw,0,3)then return nil end
  result[i]={ObjectId=m.ObjectId,AssetId=m.AssetId,X=m.X,Z=m.Z,Yaw=m.Yaw}
 end
 return result
end
function M.PreviewReply(compiled,domain,profile,record,context,request)
 if not validContext(compiled,profile,context)then return nil,"UnverifiedLayoutContext"end
 local echo=safeEcho(request);if not echo then return nil,"MalformedMoveBatch"end
 local result,reason=Policy.PreviewMoves(compiled,domain,profile,record,context,request)
 local reply={Ok=result~=nil,Reason=reason,FloorId=context.CurrentFloorId,PriorLayoutRevision=request.ExpectedLayoutRevision,ExpectedProfileRevision=request.ExpectedProfileRevision,Moves=echo,SourceOnly=true,NativeActivationAllowed=false}
 if result then
  local list={};for i,v in ipairs(result.ReservationOnlyObjectIds)do list[i]=v end
  reply.ReservationOnlyObjectIds=list
 end
 -- Not the internal record, ownership bits, price, receipt counts or profile.
 return reply,nil
end
function M.Commit()return false,"NativeModularLayoutDisabled"end
return table.freeze(M)
