--!nonstrict
-- Actual private-owned loadout art for the local Garage ViewportFrame.
-- No gameplay, ownership grant, weapon operation or server mutation.
-- Uses the same verified native artist manifest/axis contract as the
-- in-world visual adapter, including exact imported leaf names.
local function sibling(name)
 return if script and script.Parent then require(script.Parent:WaitForChild(name))else require("./"..name)
end
local Fleet=sibling("SubmarineVisualRig")
local Modules=sibling("SubmarineModuleRig")
local RB=if script then nil else require("@lune/roblox")
local CF=if script then CFrame else RB.CFrame
local V3=if script then Vector3 else RB.Vector3
local C3=if script then Color3 else RB.Color3
local I=if script then Instance else RB.Instance
local E=if script then Enum else RB.Enum
local Preview={};Preview.__index=Preview
function Preview.SelectTemplate(folder,id)return Fleet.SelectTemplate(folder,id)end
local function markerPose(m)
 if not m then return nil end
 if m:IsA("BasePart")then return m.CFrame end
 if m:IsA("Attachment")then
  local p=m.Parent
  if p and p:IsA("BasePart")then return p.CFrame*m.CFrame end
  local ok,pose=pcall(function()return m.WorldCFrame end)
  return if ok then pose else nil
 end
 return nil
end
-- The normalized canonical runtime -Z forward frame, expressed at the
-- current local preview clone pose. Convert exactly once; UI may freely
-- recenter/orbit afterward. Missing origin/axis never guessed from bounds.
local function canonicalWorld(frameClone)
 local axis=frameClone:GetAttribute("TT_SubAxis")
 local marker=frameClone:FindFirstChild("SubRoot",true)
 local pose=markerPose(marker)
 if not pose then return nil end
 if axis=="AuthorPosX"then return pose*CF.Angles(0,-math.pi*.5,0)
 elseif axis=="RuntimeNegZ"then return pose end
 return nil
end
local function slotName(i)return if i==1 then "Hardpoint_L"else "Hardpoint_R"end
local function itemFor(gear,frameId,slot)
 if type(gear)~="table"or type(gear.Loadouts)~="table"or type(gear.Inventory)~="table"then return nil,"GearUnavailable"end
 local load=gear.Loadouts[frameId]
 if type(load)~="table"then return nil,"NoOwnedLoadout"end
 local id=load["Slot"..slot]
 if id==nil then return nil,"EmptyHardpoint"end
 if type(id)~="string"then return nil,"InvalidOwnedItem"end
 local item=gear.Inventory[id]
 if type(item)~="table"or type(item.WeaponId)~="string"or not Modules.Get(item.WeaponId)then return nil,"MissingOwnedItem"end
 -- Public preview never synthesizes proposed or stale equipment identity.
 -- Durable owner DTO supplies equipped frame/slot when present.
 if item.EquippedFrameId~=nil and item.EquippedFrameId~=frameId then return nil,"StaleOwnedItem"end
 if item.EquippedSlot~=nil and item.EquippedSlot~=slot then return nil,"StaleOwnedItem"end
 return {ItemId=id,WeaponId=item.WeaponId,Level=item.Level}
end
local function sanitizeAndPlace(clone,delta,ref)
 local placed={}
 for _,node in ipairs(clone:GetDescendants())do
  if node:IsA("Script")or node:IsA("LocalScript")or node:IsA("ModuleScript")or node:IsA("JointInstance")or node:IsA("WeldConstraint")then node:Destroy()
  elseif node:IsA("BasePart")then
   placed[node]=delta*node.CFrame
   node.Anchored=true;node.CanCollide=false;node.CanTouch=false;node.CanQuery=false;node.CastShadow=false
   if node==ref then node.Transparency=1 end
  end
 end
 for part,pose in pairs(placed)do part.CFrame=pose end
end
function Preview:_goal(slot)
 local basis=canonicalWorld(self.FrameClone)
 local node=self.FrameData.Nodes[slotName(slot)]
 if not basis or not node then return nil end
 return basis*node.IdleRoot
end
function Preview:_mount(slot,gear,getTemplate)
 local record={Slot=slot,Mounted=false}
 local item,reason=itemFor(gear,self.FrameId,slot)
 if not item then record.Reason=reason;return record end
 record.ItemId=item.ItemId;record.WeaponId=item.WeaponId;record.Level=item.Level
 if type(getTemplate)~="function"then record.Reason="ModuleResolverUnavailable";return record end
 local ok,template=pcall(getTemplate,item.WeaponId)
 if not ok or not template or not template:IsA("Model")then record.Reason="ModuleTemplateUnavailable";return record end
 local sourceValid,sourceReason=Modules.ValidateTemplate(template,item.WeaponId)
 if not sourceValid then record.Reason=tostring(sourceReason);return record end
 local goal=self:_goal(slot)
 if not goal then record.Reason="AuthoredHardpointUnavailable";return record end
 local clone=template:Clone();clone.Name="TT_HangarMountedModule_"..slot
 local rootMarker=clone:FindFirstChild("ModuleRoot",true);local marker=markerPose(rootMarker)
 local axis=clone:GetAttribute("TT_SubAxis")
 if not marker or(axis~="AuthorPosX"and axis~="RuntimeNegZ")then clone:Destroy();record.Reason="ModuleAxisMissing";return record end
 local delta=if axis=="AuthorPosX"then goal*CF.Angles(0,math.pi*.5,0)*marker:Inverse()else goal*marker:Inverse()
 sanitizeAndPlace(clone,delta,rootMarker)
 local valid,why=Modules.ValidateTemplate(clone,item.WeaponId,goal,CF.new())
 if not valid then clone:Destroy();record.Reason=tostring(why);return record end
 clone.Parent=self.FrameClone
 record.Mounted=true;record.Model=clone
 local cap=self.FrameClone:FindFirstChild(slotName(slot).."_ProtectiveCap",true)
 if cap and cap:IsA("BasePart")then record.Cap=cap;record.CapTransparency=cap.Transparency;cap.Transparency=1 end
 return record
end
function Preview:_showSelection(slot)
 if self.Destroyed then return false end
 if slot~=1 and slot~=2 then
  if self.Ring then for _,p in ipairs(self.Ring)do p.Transparency=1 end end
  self.Selected=nil;return false
 end
 local goal=self:_goal(slot)
 if not goal then return false end
 -- A small physical cyan ring in the ViewportFrame, not Highlight
 -- (which some viewport render paths ignore). The exact approved mount
 -- and actual cap dimensions set its placement and radius. No fake gear.
 local capName=slotName(slot).."_ProtectiveCap"
 local cap=self.FrameData.Meshes[capName]
 if not cap or not cap.Bounds or not cap.Bounds.size then return false end
 local size=cap.Bounds.size
 local radius=math.clamp(math.max(size[1],size[2],size[3])*.68+.08,.43,.92)
 if not self.Ring then
  self.Ring={};self.RingFolder=I.new("Folder");self.RingFolder.Name="TT_HangarSelectedHardpoint";self.RingFolder.Parent=self.FrameClone
  for i=1,10 do
   local p=I.new("Part");p.Name="MountOutline"..i;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
   p.Material=E.Material.Neon;p.Color=C3.fromRGB(126,220,219);p.Transparency=1;p.Parent=self.RingFolder;self.Ring[i]=p
  end
 end
 local n=#self.Ring
 for i,p in ipairs(self.Ring)do
  local a=(i-1)*2*math.pi/n;local b=i*2*math.pi/n
  local x=goal:PointToWorldSpace(V3.new(radius*math.cos(a),.075,radius*math.sin(a)))
  local y=goal:PointToWorldSpace(V3.new(radius*math.cos(b),.075,radius*math.sin(b)))
  p.CFrame=CF.lookAt((x+y)*.5,y);p.Size=V3.new(.045,.045,(x-y).Magnitude);p.Transparency=.16
 end
 self.Selected=slot
 return true
end
function Preview:SelectSlot(slot)return self:_showSelection(slot)end
-- Called by viewport after cloning actual model. Frame lookup must pass
-- strict real leaf/bounds/orientation checks; loadout must be actual
-- owner data. Locked frames show only the real base model and empty mount.
function Preview.Attach(frameClone,frameId,ownerGear,getModuleTemplate,selectedSlot)
 if not frameClone or not frameClone:IsA("Model")then return nil,"MissingFrameModel"end
 local valid,why,data=Fleet.ValidateTemplate(frameClone,frameId)
 if not valid then return nil,why end
 local self=setmetatable({FrameClone=frameClone,FrameId=frameId,FrameData=data,Slots={}},Preview)
 for i=1,2 do self.Slots[i]=self:_mount(i,ownerGear,getModuleTemplate)end
 self:SelectSlot(selectedSlot)
 return self
end
function Preview:Destroy()
 if self.Destroyed then return end;self.Destroyed=true
 for _,r in pairs(self.Slots)do
  if r.Model and r.Model.Parent then r.Model:Destroy()end
  if r.Cap and r.Cap.Parent then r.Cap.Transparency=r.CapTransparency end
 end
 if self.RingFolder and self.RingFolder.Parent then self.RingFolder:Destroy()end
 self.RingFolder=nil;self.Ring=nil
end
return Preview
