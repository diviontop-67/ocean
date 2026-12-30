--!nonstrict
-- Optional local-only translucent placement ghost. Never creates a live tank,
-- moves owned models, or sends a server request. Default off, no global binding.
-- The commissioned adapter must supply a safe local preview parent, an exact
-- local floor transform, and a verified template resolver for owned models.
local G={};G.__index=G
local COLORS={Unchecked=Color3.fromRGB(223,193,95),Pending=Color3.fromRGB(223,193,95),Valid=Color3.fromRGB(82,208,150),Invalid=Color3.fromRGB(240,89,100)}
local function int(v,lo,hi)return type(v)=="number"and v==v and v>=lo and v<=hi and v==math.floor(v)end
local function validId(v)return type(v)=="string"and #v>=1 and #v<=100 and v:match("^[%w_:%-%.]+$")~=nil end
local function put(o,k,v)if o[k]~=v then o[k]=v end end
local function visualPart(part)
 part.Anchored=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false;part.CastShadow=false;part.Massless=true
 part.LocalTransparencyModifier=math.max(.52,part.LocalTransparencyModifier)
end
-- Preview clones must be inert visible geometry, not merely non-colliding
-- assemblies. A trusted source model can still contain active constraints,
-- external joint references, seats, spawn points, lighting or future classes.
-- Exact class allowlist, not BasePart inheritance alone: Seat, VehicleSeat,
-- SpawnLocation and any future functional BasePart subtype remain excluded.
local visualClasses={Model=true,Folder=true,Part=true,MeshPart=true,WedgePart=true,CornerWedgePart=true,
 UnionOperation=true,NegateOperation=true,PartOperation=true,TrussPart=true,SpecialMesh=true,BlockMesh=true,CylinderMesh=true,
 Decal=true,Texture=true,SurfaceAppearance=true,Attachment=true,Bone=true}
local function admitted(o)return visualClasses[o.ClassName]==true end
local function inspect(model)
 if typeof(model)~="Instance"or not model:IsA("Model")or not admitted(model)then return nil end
 local descendants=model:GetDescendants()
 if #descendants>768 then return nil end
 local parts={}
 for _,o in ipairs(descendants)do
  if not admitted(o)then return nil end
  if o:IsA("BasePart")then table.insert(parts,o);if #parts>256 then return nil end end
 end
 if #parts<1 then return nil end
 return parts
end
local function valid(state)
 return type(state)=="table"and type(state.FloorId)=="string"and state.FloorId:match("^F0[1-5]$")~=nil
 and validId(state.ObjectId)and validId(state.AssetId)and int(state.X,-200,200)and int(state.Z,-200,200)
 and state.X%4==0 and state.Z%4==0 and int(state.Yaw,0,3)
 and state.UnitsPerStud==2 and int(state.FootprintHalfX,2,120)and int(state.FootprintHalfZ,2,120)
 and type(state.ReservationOnly)=="boolean" and type(state.FootprintOnly)=="boolean" and state.ReservationOnly==state.FootprintOnly
 and COLORS[state.State]~=nil
end
function G.new(deps)
 deps=deps or {}
 return setmetatable({Deps=deps,Enabled=deps.Enabled==true,Closed=false,Root=nil,Model=nil,Highlight=nil,Foot=nil,Key=nil,PoseKey=nil,StateColor=nil,Mode=nil},G)
end
function G:clear()
 if self.Root then self.Root:Destroy()end
 self.Root=nil;self.Model=nil;self.Highlight=nil;self.Foot=nil;self.Key=nil;self.PoseKey=nil;self.StateColor=nil;self.Mode=nil
end
function G:Destroy()
 self:clear();self.Closed=true;self.Enabled=false;self.Deps={}
end
function G:makeFoot(state,root)
 local p=Instance.new("Part")
 p.Name="NonAuthoritativePlacementFootprint"
 -- Half-width/depth in half-stud units -> full width/depth in studs.
 p.Size=Vector3.new(state.FootprintHalfX*2/state.UnitsPerStud,.065,state.FootprintHalfZ*2/state.UnitsPerStud)
 p.Transparency=.56;p.Material=Enum.Material.SmoothPlastic;p.Color=COLORS[state.State]
 visualPart(p);p.LocalTransparencyModifier=0;p.Parent=root;self.Foot=p
 self.Mode=if state.ReservationOnly then"FutureReservationFootprint"else"OwnedFootprintFallback"
 return p
end
function G:makeOwned(state,root)
 -- No call when reservation-only. Return value must be a verified local
 -- trusted source object, not a client-provided asset URI or arbitrary script.
 if state.ReservationOnly or type(self.Deps.ResolveOwnedTemplate)~="function"then return nil end
 local ok,out=pcall(self.Deps.ResolveOwnedTemplate,state.FloorId,state.ObjectId,state.AssetId)
 if not ok or type(out)~="table"or out.SourceVerified~=true or out.ObjectId~=state.ObjectId or out.AssetId~=state.AssetId
 or typeof(out.Model)~="Instance"then return nil end
 -- Inspect before cloning and again on the detached actual clone. No unknown
 -- classes, active physics, seat, light or joint can enter the preview parent.
 local validSource,sourceParts=pcall(inspect,out.Model)
 if not validSource or not sourceParts then return nil end
 local cloned,clone=pcall(function()return out.Model:Clone()end)
 if not cloned or typeof(clone)~="Instance"then return nil end
 local validClone,parts=pcall(inspect,clone)
 if clone==out.Model or clone.Parent~=nil then return nil end
 if not validClone or not parts then clone:Destroy();return nil end
 local configured=pcall(function()
  clone.Name="NonAuthoritativeOwnedPlacementGhost"
  for _,o in ipairs(parts)do visualPart(o)end
 end)
 if not configured then clone:Destroy();return nil end
 clone.Parent=root;self.Model=clone;self.Mode="OwnedVisualGhost";return clone
end
function G:SetGhost(state)
 if self.Closed or not self.Enabled then return false,"PreviewDisabled"end
 if state==nil then self:clear();return true end
 if not valid(state)or typeof(self.Deps.Parent)~="Instance"or type(self.Deps.LocalFloorTransform)~="function"then self:clear();return false,"InvalidGhost"end
 local ok,cf=pcall(self.Deps.LocalFloorTransform,state.FloorId,state.X,state.Z,state.Yaw,state.UnitsPerStud)
 if not ok or typeof(cf)~="CFrame"then self:clear();return false,"FloorTransformUnavailable"end
 -- Exact source selection and dimensions are cache identity. Never clone
 -- another full tank merely because the player moved one snapped cell.
 local key=table.concat({state.FloorId,state.ObjectId,state.AssetId,tostring(state.ReservationOnly),state.FootprintHalfX,state.FootprintHalfZ},"|")
 if key~=self.Key then
  self:clear()
  local root=Instance.new("Folder");root.Name="LocalAquariumDesignPreview";self.Root=root;self.Key=key
  local adorned
  if not state.ReservationOnly then adorned=self:makeOwned(state,root)end
  if not adorned then adorned=self:makeFoot(state,root)end
  local highlight=Instance.new("Highlight");highlight.Name="PlacementValidity";highlight.DepthMode=Enum.HighlightDepthMode.Occluded
  highlight.Adornee=adorned;highlight.FillTransparency=.80;highlight.OutlineTransparency=.18;highlight.Parent=root;self.Highlight=highlight
  root.Parent=self.Deps.Parent
 end
 local poseKey=table.concat({state.FloorId,state.X,state.Z,state.Yaw},"|")
 if poseKey~=self.PoseKey or cf~=self.LastTransform then
  self.PoseKey=poseKey;self.LastTransform=cf
  if self.Model then self.Model:PivotTo(cf)elseif self.Foot then self.Foot.CFrame=cf*CFrame.new(0,.045,0)end
 end
 if self.StateColor~=state.State then
  self.StateColor=state.State;local col=COLORS[state.State]
  put(self.Highlight,"FillColor",col);put(self.Highlight,"OutlineColor",col)
  if self.Foot then put(self.Foot,"Color",col)end
 end
 return true,self.Mode
end
return G
