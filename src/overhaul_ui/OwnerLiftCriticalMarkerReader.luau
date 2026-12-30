--!nonstrict
-- Source-only client observation seam for the existing streaming policy.
-- Trust only the already-authenticated current local binding issued after
-- native commissioning by the server. No client readiness grants authority,
-- no RemoteEvent registration, no marker creation, and no door/physics code.
local M={NativeActivationAllowed=false}
local MAX_MARKERS,MAX_DEPTH,MAX_CHILDREN=32,8,128
local function finite(x)return type(x)=='number'and x==x and math.abs(x)<math.huge end
local function int(x)return finite(x)and x>=0 and x<2^53 and x%1==0 end
local function id(x)return type(x)=='string'and #x>0 and #x<=128 and not string.find(x,'|',1,true)end
local function sha(x)return type(x)=='string'and #x==64 and string.match(x,'^[a-f0-9]+$')~=nil end
local function asset(x)return type(x)=='string'and #x<=96 and string.match(x,'^rbxassetid://[1-9]%d*$')~=nil end
local function validFloor(x)return type(x)=='string'and string.match(x,'^F0[1-5]$')~=nil end
local function key(s)return table.concat({s.PlotId,tostring(s.PlotGeneration),tostring(s.RouteRevision),s.SourceSHA256,s.LayoutSHA256},'|')end
local function call(o,f,...)local fn=o and o[f];if type(fn)~='function'then return false,nil end;return pcall(fn,o,...)end
local function read(fn,...)if type(fn)~='function'then return false,nil end;return pcall(fn,...)end
local function attr(o,n)local ok,v=call(o,'GetAttribute',n);return if ok then v else nil end
local function within(o,root)local ok,v=call(o,'IsDescendantOf',root);return ok and v==true end
local function boundedArray(a,cap)
 if type(a)~='table'or #a==0 or #a>cap then return false end;local n=0;for k,v in pairs(a)do if not int(k)or k<1 or k>#a or not id(v)then return false end;n+=1 end;return n==#a
end
local function vec(v,positive)return type(v)=='table'and finite(v.X)and finite(v.Y)and finite(v.Z)and (not positive or math.min(v.X,v.Y,v.Z)>0)end
local function near(a,b,tol)
 return typeof(a)=='Vector3'and vec(b,false)and finite(a.X)and finite(a.Y)and finite(a.Z)and math.abs(a.X-b.X)<=tol and math.abs(a.Y-b.Y)<=tol and math.abs(a.Z-b.Z)<=tol
end
local function basisOK(s)
 if type(s)~='table'or not vec(s.Right,false)or not vec(s.Up,false)or not vec(s.Look,false)then return false end
 local r,u,l=s.Right,s.Up,s.Look
 local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
 return math.abs(dot(r,r)-1)<.003 and math.abs(dot(u,u)-1)<.003 and math.abs(dot(l,l)-1)<.003 and math.abs(dot(r,u))<.003 and math.abs(dot(r,l))<.003 and math.abs(dot(u,l))<.003
end
local function specValid(s)
 if type(s)~='table'or not boundedArray(s.Path,MAX_DEPTH)or (s.ClassName~='Part'and s.ClassName~='MeshPart'and s.ClassName~='WedgePart')or not id(s.SourceGroupId)or not id(s.Role)or not vec(s.ExpectedWorldPosition,false)or not vec(s.ExpectedSize,true)or not basisOK(s.ExpectedBasis)or type(s.ExpectedCanCollide)~='boolean'or type(s.ExpectedAnchored)~='boolean'or s.ExpectedAnchored~=true then return false end
 return if s.ClassName=='MeshPart'then asset(s.ExpectedMeshId)and vec(s.ExpectedLoadedMeshSize,true)else s.ExpectedMeshId==nil and s.ExpectedLoadedMeshSize==nil
end
local function snapshotOK(s,o,wire,token,floor,zone)
 if type(s)~='table'or s.ExactNativeSourceBindingVerified~=true or not id(s.PlotId)or not int(s.PlotGeneration)or s.PlotGeneration<1 or not int(s.RouteRevision)or not int(s.OwnerUserId)or s.OwnerUserId<1 or not sha(s.SourceSHA256)or not sha(s.LayoutSHA256)or not sha(s.GeometryReceiptSHA256)or not int(s.Token)or s.Token~=token or s.Token<1 or s.FloorId~=floor or s.ZoneId~=zone or not validFloor(floor)or not id(zone)or key(s)~=wire or s.LeaseKey~=wire or type(s.Markers)~='table'or not int(s.BindingRevision)or not id(s.RootName)then return false end
 local root=s.Root;local ok,v=call(root,'IsA','Model');if not ok or v~=true or root.Name~=s.RootName or not within(root,o.WorldRoot)then return false end
 if attr(root,'TT_OwnerUserId')~=s.OwnerUserId or attr(root,'TT_PlotId')~=s.PlotId or attr(root,'TT_PlotGeneration')~=s.PlotGeneration or attr(root,'TT_RouteRevision')~=s.RouteRevision or attr(root,'TT_SourceSHA256')~=s.SourceSHA256 or attr(root,'TT_LayoutSHA256')~=s.LayoutSHA256 or attr(root,'TT_FloorId')~=floor or attr(root,'TT_ZoneId')~=zone or attr(root,'TT_GeometryReceiptSHA256')~=s.GeometryReceiptSHA256 then return false end
 local n=0;for marker,m in pairs(s.Markers)do if not id(marker)or not specValid(m)then return false end;n+=1;if n>MAX_MARKERS then return false end end;return n>0
end
local function copyVec(v)return {X=v.X,Y=v.Y,Z=v.Z}end
local function copyMarkers(m)
 local out={};for id,s in pairs(m)do
  out[id]={Path=table.clone(s.Path),ClassName=s.ClassName,SourceGroupId=s.SourceGroupId,Role=s.Role,ExpectedWorldPosition=copyVec(s.ExpectedWorldPosition),ExpectedSize=copyVec(s.ExpectedSize),ExpectedBasis={Right=copyVec(s.ExpectedBasis.Right),Up=copyVec(s.ExpectedBasis.Up),Look=copyVec(s.ExpectedBasis.Look)},ExpectedCanCollide=s.ExpectedCanCollide,ExpectedAnchored=s.ExpectedAnchored,ExpectedMeshId=s.ExpectedMeshId,ExpectedLoadedMeshSize=if s.ExpectedLoadedMeshSize then copyVec(s.ExpectedLoadedMeshSize)else nil}
 end;return out
end
local function equalVec(a,b)return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
local function sameSpec(a,b)
 if not specValid(b)or a.ClassName~=b.ClassName or a.SourceGroupId~=b.SourceGroupId or a.Role~=b.Role or a.ExpectedCanCollide~=b.ExpectedCanCollide or a.ExpectedAnchored~=b.ExpectedAnchored or a.ExpectedMeshId~=b.ExpectedMeshId or #a.Path~=#b.Path then return false end
 for i,x in ipairs(a.Path)do if x~=b.Path[i]then return false end end
 if not equalVec(a.ExpectedWorldPosition,b.ExpectedWorldPosition)or not equalVec(a.ExpectedSize,b.ExpectedSize)or not equalVec(a.ExpectedBasis.Right,b.ExpectedBasis.Right)or not equalVec(a.ExpectedBasis.Up,b.ExpectedBasis.Up)or not equalVec(a.ExpectedBasis.Look,b.ExpectedBasis.Look)then return false end
 return (a.ExpectedLoadedMeshSize==nil and b.ExpectedLoadedMeshSize==nil)or(a.ExpectedLoadedMeshSize~=nil and b.ExpectedLoadedMeshSize~=nil and equalVec(a.ExpectedLoadedMeshSize,b.ExpectedLoadedMeshSize))
end
local function sameScope(a,b)
 return type(b)=='table'and a.LeaseKey==b.LeaseKey and a.Token==b.Token and a.FloorId==b.FloorId and a.ZoneId==b.ZoneId and a.BindingRevision==b.BindingRevision and a.Root==b.Root and a.GeometryReceiptSHA256==b.GeometryReceiptSHA256 and b.ExactNativeSourceBindingVerified==true and b.RootName==a.RootName and b.OwnerUserId==a.OwnerUserId and a.PlotId==b.PlotId and a.PlotGeneration==b.PlotGeneration and a.RouteRevision==b.RouteRevision and a.SourceSHA256==b.SourceSHA256 and a.LayoutSHA256==b.LayoutSHA256 and key(b)==a.LeaseKey
end
function M.new(o)
 if type(o)~='table'or type(o.ReadTrustedActiveBinding)~='function'or o.WorldRoot==nil then return nil,'missing-trusted-source-marker-reader'end
 local probe=nil;local stats={ProbeCount=0,ParentChildScans=0,MarkerChecks=0}
 local function clear()probe=nil end
 local function leaseMatches(wire,token,floor,zone)
  clear();if type(wire)~='string'or #wire>512 then return false end
  local ok,s=read(o.ReadTrustedActiveBinding);if not ok or not snapshotOK(s,o,wire,token,floor,zone)then return false end
  probe={Token=token,LeaseKey=wire,FloorId=floor,ZoneId=zone,Root=s.Root,RootName=s.RootName,BindingRevision=s.BindingRevision,GeometryReceiptSHA256=s.GeometryReceiptSHA256,OwnerUserId=s.OwnerUserId,Markers=copyMarkers(s.Markers),PlotId=s.PlotId,PlotGeneration=s.PlotGeneration,RouteRevision=s.RouteRevision,SourceSHA256=s.SourceSHA256,LayoutSHA256=s.LayoutSHA256};stats.ProbeCount+=1;return true
 end
 -- The policy observes the actual streamed parts only within its .2s probe.
 -- Streaming or renaming can invalidate topology even between two markers;
 -- Roblox currently exposes no verified synchronous child-topology version.
 -- Recheck *current direct-child uniqueness* at each bounded path segment.
 -- This is intentionally not a descendant sweep or a cached assertion.
 local function uniqueChild(parent,name)
  local ok,c=call(parent,'GetChildren');if not ok or type(c)~='table'or #c>MAX_CHILDREN then return nil end
  stats.ParentChildScans+=1;local found=nil
  for _,x in ipairs(c)do if x.Name==name then if found or x.Parent~=parent then return nil end;found=x end end
  return found
 end
 local function observe(marker,wire,floor,zone)
  stats.MarkerChecks+=1;local p=probe;if not p or p.LeaseKey~=wire or p.FloorId~=floor or p.ZoneId~=zone or not id(marker)then return false end
  local ok,current=read(o.ReadTrustedActiveBinding);if not ok or not sameScope(p,current)or p.Root.Name~=p.RootName or not within(p.Root,o.WorldRoot)or attr(p.Root,'TT_OwnerUserId')~=p.OwnerUserId or attr(p.Root,'TT_PlotId')~=p.PlotId or attr(p.Root,'TT_PlotGeneration')~=p.PlotGeneration or attr(p.Root,'TT_RouteRevision')~=p.RouteRevision or attr(p.Root,'TT_SourceSHA256')~=p.SourceSHA256 or attr(p.Root,'TT_LayoutSHA256')~=p.LayoutSHA256 or attr(p.Root,'TT_GeometryReceiptSHA256')~=p.GeometryReceiptSHA256 or attr(p.Root,'TT_FloorId')~=floor or attr(p.Root,'TT_ZoneId')~=zone then clear();return false end
  local spec=p.Markers[marker];if not spec or type(current.Markers)~='table'or not sameSpec(spec,current.Markers[marker])then clear();return false end;local parent=p.Root
  for _,name in ipairs(spec.Path)do local node=uniqueChild(parent,name);if not node or node.Parent~=parent or node.Name~=name then return false end;parent=node end
  local node=parent;if not within(node,p.Root)or node.ClassName~=spec.ClassName or attr(node,'TT_CriticalMarkerId')~=marker or attr(node,'TT_SourceGroupId')~=spec.SourceGroupId or attr(node,'TT_SourceMarkerRole')~=spec.Role then return false end
  local okp,cf,size,anchored,canCollide=pcall(function()return node.CFrame,node.Size,node.Anchored,node.CanCollide end)
  if not okp or typeof(cf)~='CFrame'or anchored~=spec.ExpectedAnchored or canCollide~=spec.ExpectedCanCollide or not near(cf.Position,spec.ExpectedWorldPosition,.065)or not near(size,spec.ExpectedSize,.045)or not near(cf.RightVector,spec.ExpectedBasis.Right,.002)or not near(cf.UpVector,spec.ExpectedBasis.Up,.002)or not near(cf.LookVector,spec.ExpectedBasis.Look,.002)then return false end
  if spec.ClassName=='MeshPart'then local q,mesh,meshSize=pcall(function()return node.MeshId,node.MeshSize end);if not q or mesh~=spec.ExpectedMeshId or not near(meshSize,spec.ExpectedLoadedMeshSize,.045)or math.min(meshSize.X,meshSize.Y,meshSize.Z)<=0 then return false end end
  return true -- only client evidence of expected streamed geometry, never authority to open doors.
 end
 return {LeaseMatches=leaseMatches,ObserveCriticalMarker=observe,Retire=clear,ReadStats=function()return table.clone(stats)end,NativeActivationAllowed=false}
end
function M.BindNative()return nil,'actual-commissioned-trusted-stream-binding-required'end
return table.freeze(M)
