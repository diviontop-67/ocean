--!nonstrict
-- SERVER-only, inert source integration. Trusted server-owned readers only.
local M={NativeActivationAllowed=false}
local E=table.freeze({OwnerSourceSHA256="522ef9d48e11d0ed820aad983e219045658522b574ed14c6b74b243bf7784215",InteriorSourceSHA256="3b92dc055b603beb9c628703e441f2177852f844cef3d54345f897ec573f0e99",FixedArchitectureSHA256="0cdc80bab1fd15a0866b559900465653a8b5964093acc7afed0929afdcca2ea6",LayoutSHA256="48300d7101a0b4c16cdae45bd6f058b6f0443e32def18a7de3b6e31452adef6d",PhysicalLayoutSHA256="7f9b5019961a83db9c3bd6ec474331dcaa855ca82c93772741e350b5ba9d2603",PublicIslandSHA256="b1ef743a3a4107dddd6668ffa9cac6ab6e58e03602aff10ed543e588ffc2756a",EntranceSourceSHA256="874d2252246a4010f49207ea0e4d227e984e98d344ff567fa408c5467fbf0868",PhysicalLiftSourceSHA256="f476fc0ebbb6349d1c21a9d41d957e2d8b4858739c3c0ca2fa43237f9cef895e",GraphSHA256="31cb1cdb7ceac9599512187687db909dc91adfbc8e0727fc817208f34b2346af",RouteProofSHA256="11ff509abf71684c7f9e18e8df3e700169a83f9093493a8fe06decd4945923b7",LiftProofSHA256="615d09651cfeb2154fe72e46b929142e36408ebc21f61530e5ecb6facc0eb61c",EntryProofSHA256="0520aab700cc1685c4de439c9fa03ea60a28cab0a37c3f2d5cac936f1950689f",RemoteSpaceCandidateSHA256="3dd078c06e2aad42a25add6b88c73690ba0b2a2ebbb7856f8f15fb2044072d51"})
M.Expected=E
local F={F01=true,F02=true,F03=true,F04=true,F05=true}
local R={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local function finite(x)return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function int(x)return finite(x)and x>=0 and x%1==0 and x<2^53 end
local function id(x)return type(x)=="string"and #x>0 and #x<=128 and not string.find(x,"|",1,true)end
local function copy(x)
 if type(x)~="table"then return x end
 local t={};for k,v in pairs(x)do t[k]=copy(v)end;return t
end
local function same(a,b)return type(a)=="table"and type(b)=="table"and finite(a.X)and finite(a.Y)and finite(a.Z)and a.X==b.X and a.Y==b.Y and a.Z==b.Z end
local function call(o,n,...)local f=o and o[n];if type(f)~="function"then return false,nil end;return pcall(f,o,...)end
local function yes(o,n,...)local ok,v=call(o,n,...);return ok and v==true end
local function lease(c)
 if type(c)~="table"or not id(c.PlotId)or not int(c.PlotGeneration)or c.PlotGeneration<1 or not int(c.RouteRevision)or c.SourceSHA256~=E.OwnerSourceSHA256 or c.LayoutSHA256~=E.LayoutSHA256 then return nil end
 return table.concat({c.PlotId,tostring(c.PlotGeneration),tostring(c.RouteRevision),c.SourceSHA256,c.LayoutSHA256},"|")
end
local function arr(x,max,required)
 if type(x)~="table"or #x>max or required and #x==0 then return false end
 local n=0;local seen={};for k,v in pairs(x)do if not int(k)or k<1 or k>#x or not id(v)or seen[v]then return false end;n+=1;seen[v]=true end;return n==#x
end
function M.SourcePlotCandidate(plotId)
 local i=type(plotId)=="string"and tonumber(string.match(plotId,"^Plot0([1-6])$"));if not i then return nil end
 return {PlotId=plotId,ExteriorOrigin={X=({-113.5,2.5,118.5})[(i-1)%3+1],Y=3.34,Z=if i<=3 then 82 else -82},ExteriorYaw=if i<=3 then 180 else 0,RemoteOrigin={X=({2048,4096,6144})[math.floor((i-1)/2)+1],Y=64,Z=if (i-1)%2==0 then -1024 else 1024},RemoteYaw=0,ContractorLocalStand={X=-16.7,Y=0,Z=48.75},ContractorLocalInteract={X=-16.7,Y=3,Z=48.75},SourceOnly=true,NativeActivationAllowed=false}
end
local function exactGraph(g)
 return type(g)=="table"and g.ExactActualFinalPopulatedSourceSHA256==E.InteriorSourceSHA256 and g.ExactPhysicalSharedLayoutSHA256==E.PhysicalLayoutSHA256 and g.CombinedAuthorityLayoutSHA256==E.LayoutSHA256 and g.ActualParentGraphPhysicalProofSHA256==E.RouteProofSHA256 and g.ExactActualPhysicalLiftProofSHA256==E.LiftProofSHA256 and g.ExactActualExteriorPairedRefugeProofSHA256==E.EntryProofSHA256 and g.NativeActivationAllowed==false and g.ExactParentSourceEdgeCount==48 and g.ExactSplitEdgeCount==83
end
local S={};S.__index=S
function M.new(o)
 if type(o)~="table"or type(o.GraphData)~="table"or o.GraphData.NativeReleaseAllowed~=false or o.GraphData.GraphJSONSHA256~=E.GraphSHA256 or type(o.GraphData.CopySourceGraph)~="function"or type(o.AquariumService)~="table"or type(o.SourceReader)~="table"or type(o.FloorPresentationPolicy)~="table"or type(o.FloorPresentationPolicy.PublicTourAvailability)~="function"or type(o.PresentationCompiled)~="table"or o.PresentationCompiled.ManifestSHA256~="af8dae53c3fc1fb60635ffe98f1c82b3851c64e1855dc33c4ddc2c62be2d14a8" or o.PresentationCompiled.SourceSHA256~=E.OwnerSourceSHA256 or o.PresentationCompiled.LayoutSHA256~=E.LayoutSHA256 or type(o.Domain)~="table"or type(o.Domain.Keys)~="table"or #o.Domain.Keys~=884 or type(o.Domain.TankKeys)~="table"or #o.Domain.TankKeys~=10 then return nil,"unverified-source-dependencies"end
 local ok,g=pcall(o.GraphData.CopySourceGraph);if not ok or not exactGraph(g)then return nil,"wrong-physical-graph"end
 return setmetatable({Aquarium=o.AquariumService,Reader=o.SourceReader,AvailabilityPolicy=o.FloorPresentationPolicy,Compiled=o.PresentationCompiled,Domain=o.Domain,Graph=g,Cache={},Work={ProfileCopies=0,AvailabilityBuilds=0,ActualSourceReads=0}},S)
end
local function admission(self,plotId)
 local candidate=M.SourcePlotCandidate(plotId);if not candidate then return nil end
 local ok,slot=call(self.Aquarium.Plots,"GetPlot",plotId)
 if not ok or type(slot)~="table"or slot.Ready~=true or not int(slot.UserId)or slot.UserId<1 or not int(slot.Generation)or slot.Generation<1 then return nil end
 local k,a=call(self.Aquarium,"GetAdmission",slot.UserId)
 if not k or type(a)~="table"or a.Ready~=true or a.UserId~=slot.UserId or a.Generation~=slot.Generation or a.PlotId~=plotId or not yes(self.Aquarium.Store,"HasActiveLease",slot.UserId)then return nil end
 return a,candidate
end
local function snapOK(s,a,c)
 if type(s)~="table"or s.ExactInstalledSourceLeaseVerified~=true or s.OwnerUserId~=a.UserId or s.PlotId~=a.PlotId or s.PlotGeneration~=a.Generation or not int(s.RouteRevision)or s.SourceSHA256~=E.OwnerSourceSHA256 or s.LayoutSHA256~=E.LayoutSHA256 or s.WorldOriginVerified~=true or not same(s.RemoteOrigin,c.RemoteOrigin)or not same(s.ExteriorOrigin,c.ExteriorOrigin)or s.RemoteYaw~=0 or s.ExteriorYaw~=c.ExteriorYaw or type(s.Floors)~="table"then return false end
 -- Native zones belong to each plot, not to the immutable local graph.
 -- Distinct zone identities may not alias two physically separate floors.
 local zones={}
 for f in pairs(F)do local p=s.Floors[f];if p~=nil then if type(p)~="table"or not id(p.ZoneId)or zones[p.ZoneId]then return false end;zones[p.ZoneId]=true end end
 for _,k in ipairs({"InteriorSourceSHA256","FixedArchitectureSHA256","PhysicalLayoutSHA256","PublicIslandSHA256","EntranceSourceSHA256","PhysicalLiftSourceSHA256","RouteProofSHA256","LiftProofSHA256","EntryProofSHA256","RemoteSpaceCandidateSHA256"})do if s[k]~=E[k]then return false end end
 return true
end
local function sameAdmission(self,a)local b=admission(self,a.PlotId);return b and b.Generation==a.Generation and b.UserId==a.UserId end
local function worldOK(w,a)return type(w)=="table"and w.OwnerUserId==a.UserId and w.Generation==a.Generation and w.PlotId==a.PlotId and int(w.Revision)end
-- Use existing real leased narrow revision projection, then full profile
-- only when exact current owner/source/route/profile revision changes.
-- Cache is NOT physical cab/route safety or a permission guarantee.
function S:ReadCurrentAvailability(plotId)
 if not id(plotId)then return nil,"invalid-plot"end
 local a,candidate=admission(self,plotId);if not a then self.Cache[plotId]=nil;return nil,"missing-owner-admission"end
 self.Work.ActualSourceReads+=1;local ok,s=call(self.Reader,"ReadActualPlotSource",plotId)
 if not ok or not snapOK(s,a,candidate)then self.Cache[plotId]=nil;return nil,"actual-source-lease-mismatch"end
 local k,w=call(self.Aquarium,"GetConstructionWorldState",plotId)
 if not k or not worldOK(w,a)or not sameAdmission(self,a)then self.Cache[plotId]=nil;return nil,"stale-construction-state"end
 local scope={OwnerUserId=a.UserId,PlotId=a.PlotId,PlotGeneration=a.Generation,RouteRevision=s.RouteRevision,ProfileRevision=w.Revision,SourceSHA256=E.OwnerSourceSHA256,LayoutSHA256=E.LayoutSHA256,ActualLeaseVerified=true}
 local key=lease(scope).."|"..a.UserId.."|"..w.Revision;local prior=self.Cache[plotId]
 if prior and prior.Key==key then
  self.Work.ActualSourceReads+=1;local fresh,latest=call(self.Reader,"ReadActualPlotSource",plotId);local wok,current=call(self.Aquarium,"GetConstructionWorldState",plotId)
  if not fresh or not snapOK(latest,a,candidate)or latest.RouteRevision~=scope.RouteRevision or not wok or not worldOK(current,a)or current.Revision~=scope.ProfileRevision or not sameAdmission(self,a)then self.Cache[plotId]=nil;return nil,"cached-authority-replaced"end
  return {Scope=scope,Availability=copy(prior.Availability),ActualSource=copy(latest)},nil
 end
 self.Work.ProfileCopies+=1;local got,p=call(self.Aquarium.Store,"Get",a.UserId)
 if not got or type(p)~="table"or p.OwnerUserId~=a.UserId or p.Revision~=w.Revision or not sameAdmission(self,a)then self.Cache[plotId]=nil;return nil,"stale-leased-profile"end
 self.Work.AvailabilityBuilds+=1;local vOK,v=pcall(self.AvailabilityPolicy.PublicTourAvailability,self.Compiled,self.Domain,p,scope)
 if not vOK or type(v)~="table"or v.NativeActivationAllowed~=false or v.RequiresActualRouteAndDockProof~=true or v.LeaseKey~=lease(scope)or v.OwnerUserId~=scope.OwnerUserId or v.PlotId~=scope.PlotId or v.PlotGeneration~=scope.PlotGeneration or v.RouteRevision~=scope.RouteRevision or v.ProfileRevision~=scope.ProfileRevision or v.SourceSHA256~=scope.SourceSHA256 or v.LayoutSHA256~=scope.LayoutSHA256 or type(v.PublicRooms)~="table"or type(v.CandidatePublicTanks)~="table"then self.Cache[plotId]=nil;return nil,"unverified-public-availability"end
 self.Work.ActualSourceReads+=1;local sOK,latest=call(self.Reader,"ReadActualPlotSource",plotId);local wOK,world=call(self.Aquarium,"GetConstructionWorldState",plotId)
 if not sOK or not snapOK(latest,a,candidate)or latest.RouteRevision~=scope.RouteRevision or not wOK or not worldOK(world,a)or world.Revision~=scope.ProfileRevision or not sameAdmission(self,a)then self.Cache[plotId]=nil;return nil,"authority-replaced"end
 self.Cache[plotId]={Key=key,Availability=copy(v)};return {Scope=scope,Availability=copy(v),ActualSource=copy(latest)},nil
end
function S:RetirePlot(plotId)if id(plotId)then self.Cache[plotId]=nil end end
local function stillCurrent(self,scope)
 local a,c=admission(self,scope.PlotId);if not a or a.UserId~=scope.OwnerUserId or a.Generation~=scope.PlotGeneration then return false end
 self.Work.ActualSourceReads+=1;local ok,s=call(self.Reader,"ReadActualPlotSource",scope.PlotId);local wOK,w=call(self.Aquarium,"GetConstructionWorldState",scope.PlotId)
 return ok and snapOK(s,a,c)and s.RouteRevision==scope.RouteRevision and wOK and worldOK(w,a)and w.Revision==scope.ProfileRevision and sameAdmission(self,a)
end
local function floorProjection(raw,p,s,av)
 if type(p)~="table"or not id(p.ZoneId)or type(p.VerifiedPublicRooms)~="table"or type(p.VerifiedPublicEdgeIds)~="table"or type(p.VerifiedAnchorIds)~="table"then return nil end
 local active=false
 for room,on in pairs(p.VerifiedPublicRooms)do if on~=true or R[room]~=raw.FloorId or av.PublicRooms[room]~=true then return nil end;active=true end
 local z={ZoneId=p.ZoneId,DeckY=s.RemoteOrigin.Y+raw.RelativeDeckY,Accessible=active and p.ActualFloorInstalledVerified==true,PublicOpen=active and p.ActualPublicRouteVerified==true,PhysicalRouteVerified=p.ActualProtectedRouteReady==true,ArrivalAnchorId=raw.ArrivalAnchorId,FrontArrivalAnchorId=raw.FrontArrivalAnchorId,ScenicAnchorId=p.PublicScenicAnchorId,PhysicalLiftDockProofId=if p.ActualLiftDockSourceReady==true then raw.PhysicalLiftDockProofId else nil,Anchors={},Edges={}}
 if z.ScenicAnchorId~=nil and not raw.Anchors[z.ScenicAnchorId]then return nil end
 for aid,on in pairs(p.VerifiedAnchorIds)do
  local a=raw.Anchors[aid];if on~=true or not a then return nil end
  z.Anchors[aid]={ProofId=a.ProofId,Position={X=s.RemoteOrigin.X+a.Position.X,Y=s.RemoteOrigin.Y+a.Position.Y,Z=s.RemoteOrigin.Z+a.Position.Z},SupportVerified=true}
 end
 for eid,on in pairs(p.VerifiedPublicEdgeIds)do local e=raw.Edges[eid];if on~=true or not e or not z.Anchors[e.From]or not z.Anchors[e.To]then return nil end;z.Edges[eid]=copy(e)end
 return z
end
function S:BuildVisitorContext(plotId,actor)
 if not id(actor)then return nil,"invalid-actor"end
 local row,why=self:ReadCurrentAvailability(plotId);if not row then return nil,why end
 local scope,s,av=row.Scope,row.ActualSource,row.Availability
 local ok,a=call(self.Reader,"ReadActualVisitorAdmission",plotId,actor)
 if not ok or type(a)~="table"or a.ActorId~=actor or a.ActualActorAdmissionVerified~=true or a.ActualPublicAdmissionVerified~=true or a.LeaseKey~=lease(scope)or a.StartOutside~=true or not id(a.ExteriorZoneId)or not id(a.ExteriorAnchorId)or not arr(a.VisitFloorIds,5,true)then return nil,"unverified-visitor-admission"end
 local c={ActorId=actor,OwnerUserId=scope.OwnerUserId,PlotId=scope.PlotId,PlotGeneration=scope.PlotGeneration,RouteRevision=scope.RouteRevision,ProfileRevision=scope.ProfileRevision,SourceSHA256=scope.SourceSHA256,LayoutSHA256=scope.LayoutSHA256,PhysicalRouteProofSHA256=E.RouteProofSHA256,TrustedActualRouteGraph=true,ActualAvailabilityLeaseVerified=true,PublicAdmissionVerified=a.ActualPublicAdmissionVerified==true,ExactActorAdmissionVerified=true,StartOutside=true,StartAnchorId=a.ExteriorAnchorId,ExteriorAnchorId=a.ExteriorAnchorId,ExteriorZoneId=a.ExteriorZoneId,ExteriorPairedEntryVerified=a.ActualEntryPairReady==true and s.ActualEntryPairReady==true,EntryPairProofId=self.Graph.EntryPairProofId,PhysicalLiftCommissioned=s.ActualPhysicalLiftCommissioned==true,PhysicalLiftRouteProofId=self.Graph.PhysicalLiftRouteProofId,VisitFloorIds=copy(a.VisitFloorIds),Floors={},Exhibits={}}
 for f,raw in pairs(self.Graph.Floors)do local z=floorProjection(raw,s.Floors[f],s,av);if not z then return nil,"unverified-actual-floor-route"end;c.Floors[f]=z end
 for tid,t in pairs(av.CandidatePublicTanks)do
  if type(t)~="table"then return nil,"bad-public-tank-candidate"end
  local p=type(s.InstalledPublicExhibitViews)=="table"and s.InstalledPublicExhibitViews[tid];local z=c.Floors[t.FloorId]
  if type(p)=="table"and z and z.PublicOpen and R[t.RoomId]==t.FloorId and av.PublicRooms[t.RoomId]==true and int(t.FishCount)and t.FishCount>0 and p.ExactCurrentInstalledTankVerified==true and p.ActualLegitimateFishPresent==true and p.ActualPublicBranchVerified==true and p.FloorId==t.FloorId and p.RoomId==t.RoomId and z.Anchors[p.AnchorId]and id(p.ViewProofId)then c.Exhibits[tid]={FloorId=t.FloorId,AnchorId=p.AnchorId,ProofId=p.ViewProofId,Available=true,EffectiveOwnedOrPublic=true,PhysicalViewVerified=true}end
 end
 if not stillCurrent(self,scope)then return nil,"owner-or-route-reassigned"end
 return c,nil
end
-- Trusted physical driver still owns motion/pins/doors. This only projects
-- its already verified authorized cohort and actual destination source.
function S:BuildLiftBoardedContext(plotId,actor,target)
 if not id(actor)or not F[target]then return nil,"invalid-lift-request"end
 local row,why=self:ReadCurrentAvailability(plotId);if not row then return nil,why end
 local s,scope=row.ActualSource,row.Scope;local ok,c=call(self.Reader,"ReadActualLiftAdmission",plotId,actor,target)
 if not ok or type(c)~="table"or c.ActorId~=actor or c.LeaseKey~=lease(scope)or c.TargetFloorId~=target or c.ExactActualBoardingVerified~=true or c.AllPassengersAuthorized~=true or c.CurrentDockVerified~=true or c.ReturnRefugeVerified~=true or c.DestinationPermitted~=true or c.ReturnPinIntact~=true or s.ActualPhysicalLiftCommissioned~=true or not F[c.CurrentFloorId]or c.CurrentFloorId==target or not arr(c.ActorIds,4,true)then return nil,"unverified-lift-admission"end
 local found=false;for _,v in ipairs(c.ActorIds)do if v==actor then found=true end end;if not found then return nil,"actor-not-boarded"end
 local dest,origin=s.Floors[target],s.Floors[c.CurrentFloorId];local raw,oraw=self.Graph.Floors[target],self.Graph.Floors[c.CurrentFloorId]
 if type(dest)~="table"or type(origin)~="table"or not id(dest.ZoneId)or not id(origin.ZoneId)or origin.ZoneId==dest.ZoneId or dest.ActualFloorInstalledVerified~=true or origin.ActualFloorInstalledVerified~=true or dest.ActualLiftDockSourceReady~=true or origin.ActualLiftDockSourceReady~=true or not arr(dest.ExactCriticalMarkerIds,32,true)or not arr(dest.ExactCriticalAssetIds,32,false)or (#dest.ExactCriticalAssetIds==0 and dest.NoCriticalAssetsVerified~=true)then return nil,"unverified-destination-refuge-markers"end
 local p=raw.Anchors[raw.ArrivalAnchorId].Position;local y=s.RemoteOrigin.Y+raw.RelativeDeckY
 if not stillCurrent(self,scope)then return nil,"owner-or-route-reassigned"end
 return {PlotId=scope.PlotId,PlotGeneration=scope.PlotGeneration,RouteRevision=scope.RouteRevision,SourceSHA256=scope.SourceSHA256,LayoutSHA256=scope.LayoutSHA256,ActorIds=copy(c.ActorIds),CurrentFloor=c.CurrentFloorId,DestinationFloor=target,OriginZoneId=origin.ZoneId,DestinationZoneId=dest.ZoneId,OriginDockY=s.RemoteOrigin.Y+oraw.RelativeDeckY,MotionStopY=y,DestinationDockY=y,ProtectedArrivalVerified=true,TravelMode="StackPhysical",BoardingVerified=true,AllPassengersAuthorized=true,CurrentDockVerified=true,ReturnRefugeVerified=true,DestinationPermitted=true,CriticalMarkerIds=copy(dest.ExactCriticalMarkerIds),CriticalAssetIds=copy(dest.ExactCriticalAssetIds),NoCriticalAssets=dest.NoCriticalAssetsVerified==true,DestinationPosition={X=s.RemoteOrigin.X+p.X,Y=y,Z=s.RemoteOrigin.Z+p.Z}},nil
end
-- Same-place paired exterior/remote F01 only. Coordinates from approved
-- source transforms, never client-selected world points/place IDs.
function S:BuildLobbyTransitionContext(plotId,actor,direction)
 if not id(actor)or (direction~="Enter"and direction~="Exit")then return nil,"invalid-paired-request"end
 local row,why=self:ReadCurrentAvailability(plotId);if not row then return nil,why end
 local s,scope=row.ActualSource,row.Scope;local ok,p=call(self.Reader,"ReadActualPairedLobbyAdmission",plotId,actor,direction)
 if not ok or type(p)~="table"or p.ActorId~=actor or p.LeaseKey~=lease(scope)or p.Direction~=direction or p.ActualSourceRefugeVerified~=true or p.ActualPairedDestinationProtected~=true or p.DestinationPermitted~=true or p.SamePlaceVerified~=true or s.ActualEntryPairReady~=true or not id(p.ExteriorZoneId)or not id(s.Floors.F01 and s.Floors.F01.ZoneId)or p.ExteriorZoneId==s.Floors.F01.ZoneId or not arr(p.ExactCriticalMarkerIds,32,true)or not arr(p.ExactCriticalAssetIds,32,false)or (#p.ExactCriticalAssetIds==0 and p.NoCriticalAssetsVerified~=true)then return nil,"unverified-paired-refuge"end
 local dest,orig,f1=s.Floors.F01.ZoneId,p.ExteriorZoneId,self.Graph.Floors.F01;local front=f1.Anchors[f1.FrontArrivalAnchorId].Position;local pos0={X=s.RemoteOrigin.X+front.X,Y=s.RemoteOrigin.Y+front.Y,Z=s.RemoteOrigin.Z+front.Z}
 if direction=="Exit"then dest,orig=orig,dest;local sign=if s.ExteriorYaw==180 then -1 else 1;pos0={X=s.ExteriorOrigin.X-10*sign,Y=s.ExteriorOrigin.Y+.2,Z=s.ExteriorOrigin.Z+30*sign}end
 if not stillCurrent(self,scope)then return nil,"owner-or-route-reassigned"end
 return {PlotId=scope.PlotId,PlotGeneration=scope.PlotGeneration,RouteRevision=scope.RouteRevision,SourceSHA256=scope.SourceSHA256,LayoutSHA256=scope.LayoutSHA256,OriginZoneId=orig,DestinationZoneId=dest,Direction=direction,SourceRefugeVerified=true,PairedDestinationProtected=true,DestinationPermitted=true,SamePlaceVerified=true,CriticalMarkerIds=copy(p.ExactCriticalMarkerIds),CriticalAssetIds=copy(p.ExactCriticalAssetIds),NoCriticalAssets=p.NoCriticalAssetsVerified==true,DestinationPosition=pos0},nil
end
-- Read-only conversion of the actual server coordinator's active ride to
-- Data's current-floor presentation context. No client target authority.
function M.ProjectLiftVisualTarget(scope,ride,actor)
 local key=lease(scope);if not key then return nil end
 if type(scope)~="table"or type(ride)~="table"or not id(actor)or type(ride.Lease)~="table"or type(ride.Actors)~="table"or not int(ride.Token)or ride.Token<1 or (ride.Phase~="Traveling"and ride.Phase~="WaitingDocked")or not F[ride.Origin]or not F[ride.Target]or ride.Origin==ride.Target or ride.LeaseKey~=key or ride.Lease.PlotId~=scope.PlotId or ride.Lease.PlotGeneration~=scope.PlotGeneration or ride.Lease.RouteRevision~=scope.RouteRevision or ride.Lease.SourceSHA256~=scope.SourceSHA256 or ride.Lease.LayoutSHA256~=scope.LayoutSHA256 then return nil end
 local found=false;for _,v in ipairs(ride.Actors)do if v==actor then found=true end end;if not found then return nil end
 return {Token=ride.Token,LeaseKey=ride.LeaseKey,Origin=ride.Origin,Target=ride.Target,TravelMode="StackPhysical",Phase=ride.Phase,ServerAuthorizedTarget=true}
end
function S:BuildFloorPresentationContext(plotId,viewerUserId)
 if not int(viewerUserId)or viewerUserId<1 then return nil,"invalid-viewer"end
 local row,why=self:ReadCurrentAvailability(plotId);if not row then return nil,why end
 local scope,s,av=row.Scope,row.ActualSource,row.Availability;local ok,p=call(self.Reader,"ReadActualViewerFloor",plotId,viewerUserId)
 if not ok or type(p)~="table"or p.ViewerUserId~=viewerUserId or p.LeaseKey~=lease(scope)or p.ActualCurrentFloorVerified~=true or not F[p.CurrentFloorId]or (p.ViewerKind~="Owner"and p.ViewerKind~="Public")or not int(p.LayoutRevision)or type(p.Mobile)~="boolean"or type(p.AuthorizedRooms)~="table"then return nil,"unverified-current-viewer-floor"end
 local f=s.Floors[p.CurrentFloorId];if type(f)~="table"or f.ZoneId~=p.ActualZoneId or f.ActualFloorInstalledVerified~=true then return nil,"viewer-zone-mismatch"end
 if p.ViewerKind=="Owner"and (viewerUserId~=scope.OwnerUserId or p.ActualOwnerRoomAccessVerified~=true)then return nil,"unverified-owner-view"end
 local rooms={};for room,on in pairs(p.AuthorizedRooms)do if on~=true or not R[room]or (p.ViewerKind=="Public"and av.PublicRooms[room]~=true)then return nil,"unverified-room-permission"end;rooms[room]=true end
 local out={OwnerUserId=scope.OwnerUserId,ViewerUserId=viewerUserId,ViewerKind=p.ViewerKind,PlotId=scope.PlotId,PlotGeneration=scope.PlotGeneration,RouteRevision=scope.RouteRevision,SourceSHA256=scope.SourceSHA256,LayoutSHA256=scope.LayoutSHA256,ProfileRevision=scope.ProfileRevision,LayoutRevision=p.LayoutRevision,CurrentFloorId=p.CurrentFloorId,ActualCurrentFloorVerified=true,AuthorizedRooms=rooms,Mobile=p.Mobile}
 if p.ActualRide~=nil then local target=M.ProjectLiftVisualTarget(scope,p.ActualRide,tostring(viewerUserId));if not target or target.Origin~=p.CurrentFloorId then return nil,"unverified-viewer-ride"end;out.TrustedLiftTarget=target end
 if p.VerifiedAdjacentWindowFloorId~=nil then local adj=p.VerifiedAdjacentWindowFloorId;if not F[adj]or math.abs((tonumber(string.sub(adj,2))or -99)-(tonumber(string.sub(p.CurrentFloorId,2))or -99))~=1 or p.ActualAdjacentWindowGeometryVerified~=true then return nil,"unverified-adjacent-window"end;out.VerifiedVisibleAdjacentFloor={LeaseKey=lease(scope),FloorId=adj,VisibleWindowGeometryVerified=true}end
 if not stillCurrent(self,scope)then return nil,"owner-or-route-reassigned"end
 return out,nil
end
function M.BindNative()return nil,"native-new-layout-template-receipts-and-physical-driver-required"end
return table.freeze(M)
