--!nonstrict
-- Inert server-only owner design seam. The server transport must pass its
-- actual Player, never a client-selected identity, plot, floor or station.
-- No bootstrap, RemoteEvent, persistence write, money or native activation.
local offlineRequire:any=require -- isolated Lune source harness
local Canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumCanonicalDependencies"))else offlineRequire("./OwnerAquariumCanonicalDependencies")
local Projection=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumDesignServerProjection"))else offlineRequire("./OwnerAquariumDesignServerProjection")
local Policy=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumModularFloorPolicy"))else offlineRequire("./OwnerAquariumModularFloorPolicy")
local C=Canonical.Catalog
local M={NativeActivationAllowed=false,SourceOnly=true}
local S={};S.__index=S
local FLOOR={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local F={F01=true,F02=true,F03=true,F04=true,F05=true}
local function plain(t)return type(t)=="table"and getmetatable(t)==nil end
local function int(v,lo,hi)return type(v)=="number"and v>=lo and v<=hi and v==math.floor(v)end
local function id(s)return type(s)=="string"and #s>=1 and #s<=100 and string.match(s,"^[%w_:%-%.]+$")~=nil end
local function finite(v)return type(v)=="number"and v==v and math.abs(v)<math.huge end
local function only(t,fields,n)
 if not plain(t)then return false end
 local count=0;for k in pairs(t)do count+=1;if count>n or not fields[k]then return false end end;return true
end
-- The injected authority seams are server-owned, synchronous in-memory
-- observations. An unexpected yielded read is not an authority snapshot.
local function sync(f,...)
 local thread=coroutine.create(f)
 local ok,a,b=coroutine.resume(thread,...)
 if coroutine.status(thread)~="dead"then pcall(coroutine.close,thread);return false,nil end
 return ok,a,b
end
local function call(t,k,...)
 local ok,m=pcall(function()return t and t[k]end);if not ok or type(m)~="function"then return false,nil end
 return sync(m,t,...)
end
local function roomFor(id0)
 local t=C.Tanks[id0];return if t then t.RoomId else C.DecorationSockets[id0]
end
local function actualPlayer(players,player)
 local ok,v=sync(function()
  if player==nil or not player:IsA("Player")or player.Parent~=players then return nil end
  local uid=player.UserId
  if not int(uid,1,9007199254740991)or players:GetPlayerByUserId(uid)~=player then return nil end
  return uid
 end)
 return if ok then v else nil
end
local function ownPlot(self,player)
 local uid=actualPlayer(self.Players,player);if not uid then return nil end
 local ok,a=call(self.Service,"GetAdmission",uid)
 if not ok or not plain(a)or a.Ready~=true or a.UserId~=uid or not int(a.Generation,1,1e12)or not (type(a.PlotId)=="string"and string.match(a.PlotId,"^Plot0[1-6]$"))then return nil end
 local owns,yes=call(self.Service.Plots,"Owns",uid,a.PlotId,a.Generation)
 local leased,active=call(self.Service.Store,"HasActiveLease",uid)
 if not owns or yes~=true or not leased or active~=true then return nil end
 return a
end
local function sameAdmission(a,b)
 return b~=nil and a.PlotId==b.PlotId and a.Generation==b.Generation and a.UserId==b.UserId
end
local function trustedContext(self,player,a)
 local ok,c=call(self.Integration,"BuildFloorPresentationContext",a.PlotId,a.UserId)
 if not ok or not plain(c)or c.OwnerUserId~=a.UserId or c.ViewerUserId~=a.UserId or c.ViewerKind~="Owner"or c.PlotId~=a.PlotId or c.PlotGeneration~=a.Generation or c.SourceSHA256~=self.Compiled.Spec.SourceSHA256 or c.LayoutSHA256~=self.Compiled.Spec.LayoutSHA256 or c.ActualCurrentFloorVerified~=true or c.TrustedLiftTarget~=nil or F[c.CurrentFloorId]~=true or not int(c.ProfileRevision,0,1e12)or not int(c.LayoutRevision,0,1e12)or not int(c.RouteRevision,0,1e12)or not plain(c.AuthorizedRooms)then return nil end
 local rooms={};local n=0
 for room,isAuthorized in pairs(c.AuthorizedRooms)do
  n+=1;if n>6 or not FLOOR[room]or isAuthorized~=true then return nil end
  if FLOOR[room]==c.CurrentFloorId then rooms[room]=true end
 end
 if next(rooms)==nil then return nil end
 -- Actual design authority is stronger than visibility. A future trusted
 -- native station reader proves current physical access, same owner lease,
 -- not an arbitrary merchant string, claimed client position or avatar floor.
 local bok,b=call(self.StationReader,"ReadOwnerDesignStation",player,a.PlotId,c.CurrentFloorId)
 if not bok or not plain(b)or b.ActualOwnerDesignStationVerified~=true or b.CurrentInteractionPermitted~=true or b.OwnerUserId~=a.UserId or b.PlotId~=a.PlotId or b.PlotGeneration~=a.Generation or b.RouteRevision~=c.RouteRevision or b.ProfileRevision~=c.ProfileRevision or b.LayoutRevision~=c.LayoutRevision or b.SourceSHA256~=c.SourceSHA256 or b.LayoutSHA256~=c.LayoutSHA256 or b.CurrentFloorId~=c.CurrentFloorId or not id(b.BuildLeaseId)or not id(b.ExactDesignStationId)then return nil end
 if not plain(b.AuthorizedBuildRooms)then return nil end
 local permitted={};local nbuild=0
 for room,on in pairs(b.AuthorizedBuildRooms)do
  nbuild+=1;if nbuild>2 or on~=true or rooms[room]~=true then return nil end
  permitted[room]=true
 end
 if next(permitted)==nil then return nil end
 local context={OwnerUserId=a.UserId,PlotId=a.PlotId,PlotGeneration=a.Generation,RouteRevision=c.RouteRevision,SourceSHA256=c.SourceSHA256,LayoutSHA256=c.LayoutSHA256,ProfileRevision=c.ProfileRevision,CurrentFloorId=c.CurrentFloorId}
 return {Context=context,Rooms=permitted,LayoutRevision=c.LayoutRevision,BuildLeaseId=b.BuildLeaseId,StationId=b.ExactDesignStationId}
end
local function sameContext(a,b)
 if not b or a.LayoutRevision~=b.LayoutRevision or a.BuildLeaseId~=b.BuildLeaseId or a.StationId~=b.StationId then return false end
 for k,v in pairs(a.Context)do if b.Context[k]~=v then return false end end
 for k,v in pairs(a.Rooms)do if b.Rooms[k]~=v then return false end end
 for k,v in pairs(b.Rooms)do if a.Rooms[k]~=v then return false end end
 return true
end
local recordFields={Version=true,OwnerUserId=true,CatalogVersion=true,LayoutSHA256=true,Revision=true,Positions=true}
local positionFields={AssetId=true,X=true,Z=true,Yaw=true}
local function readVerifiedLayout(self,ref)
 local c=ref.Context
 local ok,r=call(self.LayoutReader,"ReadVerifiedLayout",c.OwnerUserId,c.PlotId,c.PlotGeneration,c.LayoutSHA256)
 if not ok or not plain(r)or r.ReadVerified~=true or r.OwnerUserId~=c.OwnerUserId or r.PlotId~=c.PlotId or r.PlotGeneration~=c.PlotGeneration or r.LayoutSHA256~=c.LayoutSHA256 or r.Revision~=ref.LayoutRevision then return nil end
 local record=r.Record
 if record==nil then
  return if r.Revision==0 then {Revision=0,Record=nil}else nil
 end
 if not only(record,recordFields,6)or record.OwnerUserId~=c.OwnerUserId or record.LayoutSHA256~=c.LayoutSHA256 or record.Revision~=r.Revision or not plain(record.Positions)then return nil end
 -- Copy the bounded exact read payload; an in-place mutation at the provider
 -- must not retroactively change the prior snapshot used for projection.
 local stored={Version=record.Version,OwnerUserId=record.OwnerUserId,CatalogVersion=record.CatalogVersion,LayoutSHA256=record.LayoutSHA256,Revision=record.Revision,Positions={}}
 local n=0
 for objectId,pos in pairs(record.Positions)do
  n+=1
  if n>34 or not id(objectId)or not only(pos,positionFields,4)or not id(pos.AssetId)or not int(pos.X,-200,200)or not int(pos.Z,-200,200)or not int(pos.Yaw,0,3)then return nil end
  stored.Positions[objectId]={AssetId=pos.AssetId,X=pos.X,Z=pos.Z,Yaw=pos.Yaw}
 end
 return {Revision=r.Revision,Record=stored}
end
local function sameRecord(a,b)
 if not b or a.Revision~=b.Revision then return false end
 local x,y=a.Record,b.Record
 if x==nil or y==nil then return x==y end
 for _,k in ipairs({"Version","OwnerUserId","CatalogVersion","LayoutSHA256","Revision"})do if x[k]~=y[k]then return false end end
 local n=0;for id0,p in pairs(x.Positions)do n+=1;if n>34 or not plain(p)or not plain(y.Positions[id0])then return false end
  local q=y.Positions[id0];for _,k in ipairs({"AssetId","X","Z","Yaw"})do if p[k]~=q[k]then return false end end
 end
 local m=0;for k in pairs(y.Positions)do m+=1;if m>34 or x.Positions[k]==nil then return false end end
 return n==m
end
local function consume(self,a)
 local ok,now=sync(self.Clock)
 if not ok or not finite(now)then return false end
 local key=a.PlotId;local row=self.Budget[key]
 if not row or row.UserId~=a.UserId or row.Generation~=a.Generation then row={UserId=a.UserId,Generation=a.Generation,Tokens=4,At=now};self.Budget[key]=row end
 if now<row.At then return false end
 row.Tokens=math.min(4,row.Tokens+(now-row.At)*4);row.At=now
 if row.Tokens<1 then return false end
 row.Tokens-=1;return true
end
local function readProfile(self,ref)
 local c=ref.Context;local prior=self.ProfileCache[c.PlotId]
 if prior and prior.OwnerUserId==c.OwnerUserId and prior.Generation==c.PlotGeneration and prior.Revision==c.ProfileRevision then return prior.Profile end
 self.Work.ProfileCopies+=1
 local ok,p=call(self.Service.Store,"Get",c.OwnerUserId)
 if not ok or not plain(p)or p.OwnerUserId~=c.OwnerUserId or p.Revision~=c.ProfileRevision then self.ProfileCache[c.PlotId]=nil;return nil end
 self.ProfileCache[c.PlotId]={OwnerUserId=c.OwnerUserId,Generation=c.PlotGeneration,Revision=c.ProfileRevision,Profile=p}
 return p
end
local requestFields={ExpectedLayoutRevision=true,ExpectedProfileRevision=true,Moves=true}
local moveFields={ObjectId=true,AssetId=true,X=true,Z=true,Yaw=true}
local function validRequest(r)
 if not only(r,requestFields,3)or not int(r.ExpectedLayoutRevision,0,1e12)or not int(r.ExpectedProfileRevision,0,1e12)or not plain(r.Moves)then return false end
 local n=0;for k in pairs(r.Moves)do n+=1;if n>Policy.MaxMoves or not int(k,1,Policy.MaxMoves)then return false end end
 if n<1 then return false end
 for i=1,n do local m=r.Moves[i];if not only(m,moveFields,5)or not id(m.ObjectId)or not id(m.AssetId)or not int(m.X,-200,200)or not int(m.Z,-200,200)or not int(m.Yaw,0,3)then return false end end
 return true
end
function M.new(o)
 if not plain(o)or type(o.AquariumService)~="table"or type(o.AquariumService.Plots)~="table"or type(o.AquariumService.Store)~="table"or type(o.SourceIntegration)~="table"or type(o.SourceIntegration.BuildFloorPresentationContext)~="function"or type(o.DesignStationReader)~="table"or type(o.DesignStationReader.ReadOwnerDesignStation)~="function"or type(o.LayoutReader)~="table"or type(o.LayoutReader.ReadVerifiedLayout)~="function"or type(o.Domain)~="table"or type(o.Domain.Keys)~="table"or #o.Domain.Keys~=884 or type(o.Domain.TankKeys)~="table"or #o.Domain.TankKeys~=10 or type(o.Compiled)~="table"or type(o.Compiled.Spec)~="table"or o.Compiled.Spec.NativeCommissioned~=false or o.Players==nil or type(o.Clock)~="function"then return nil,"UnverifiedDesignDependencies"end
 return setmetatable({Service=o.AquariumService,Integration=o.SourceIntegration,StationReader=o.DesignStationReader,LayoutReader=o.LayoutReader,Players=o.Players,Domain=o.Domain,Compiled=o.Compiled,Clock=o.Clock,Budget={},ProfileCache={},Work={ProfileCopies=0,PreviewEvaluations=0,SnapshotEvaluations=0}},S),nil
end
local function currentWorld(self,ref)
 local c=ref.Context
 local ok,w=call(self.Service,"GetConstructionWorldState",c.PlotId)
 return ok and plain(w)and w.OwnerUserId==c.OwnerUserId and w.PlotId==c.PlotId and w.Generation==c.PlotGeneration and w.Revision==c.ProfileRevision
end
local function begin(self,player)
 local a=ownPlot(self,player);if not a then return nil,nil,nil,nil,"OwnerPlotUnavailable"end
 if not consume(self,a)then return nil,nil,nil,nil,"DesignRateLimited"end
 local ref=trustedContext(self,player,a);if not ref then return nil,nil,nil,nil,"UnverifiedOwnerDesignStation"end
 local layout=readVerifiedLayout(self,ref);if not layout then return nil,nil,nil,nil,"UnverifiedLayoutRead"end
 local p=readProfile(self,ref);if not p then return nil,nil,nil,nil,"StaleOwnerProfile"end
 if not currentWorld(self,ref)or not sameAdmission(a,ownPlot(self,player))then return nil,nil,nil,nil,"StaleOwnerAdmission"end
 return a,ref,layout,p,nil
end
local function finish(self,player,a,ref,layout)
 local initial=ownPlot(self,player)
 if not sameAdmission(a,initial)or not sameRecord(layout,readVerifiedLayout(self,ref))or not sameContext(ref,trustedContext(self,player,a))or not currentWorld(self,ref)then self.ProfileCache[a.PlotId]=nil;return false end
 local final=ownPlot(self,player)
 if not sameAdmission(a,final)then self.ProfileCache[a.PlotId]=nil;return false end
 return true
end
function S:Snapshot(player)
 local a,ref,layout,p,why=begin(self,player);if not a then return nil,why end
 self.Work.SnapshotEvaluations+=1
 local ok,s,err=pcall(Projection.Snapshot,self.Compiled,self.Domain,p,layout.Record,ref.Context)
 if not ok or not plain(s)then return nil,if ok then err else "DesignSnapshotUnavailable"end
 if not finish(self,player,a,ref,layout)then return nil,"StaleDesignContext"end
 local opts,positions={},{}
 for _,v in ipairs(s.Options)do if ref.Rooms[roomFor(v.ObjectId)]then opts[#opts+1]=v end end
 for _,v in ipairs(s.Positions)do if ref.Rooms[roomFor(v.ObjectId)]then positions[#positions+1]=v end end
 s.Options=opts;s.Positions=positions
 return s,nil
end
function S:Preview(player,request)
 if not validRequest(request)then return nil,"MalformedMoveBatch"end
 local a,ref,layout,p,why=begin(self,player);if not a then return nil,why end
 for _,m in ipairs(request.Moves)do if not ref.Rooms[roomFor(m.ObjectId)]then return nil,"UnverifiedBuildBranch"end end
 self.Work.PreviewEvaluations+=1
 local ok,reply,err=pcall(Projection.PreviewReply,self.Compiled,self.Domain,p,layout.Record,ref.Context,request)
 if not ok or not plain(reply)then return nil,if ok then err else "DesignPreviewUnavailable"end
 if not finish(self,player,a,ref,layout)then return nil,"StaleDesignContext"end
 return reply,nil
end
function S:Commit()return false,"NativeModularLayoutDisabled"end
function M.BindNative()return nil,"native-geometry-design-station-layout-store-and-atomic-commit-required"end
return table.freeze(M)
