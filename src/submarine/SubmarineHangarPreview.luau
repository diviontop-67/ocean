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
 if type(gear)~="table"or gear.FixedLoadout~=true or type(gear.Loadouts)~="table"or type(gear.Inventory)~="table"or type(gear.FixedLoadouts)~="table"then return nil,"GearUnavailable"end
 local fixed=gear.FixedLoadouts[frameId];local expected=type(fixed)=="table"and fixed["Slot"..slot]
 if type(expected)~="string"or not Modules.Get(expected)then return nil,"FixedTypeUnavailable"end
 local load=gear.Loadouts[frameId]
 if type(load)~="table"then
  -- Deliberately show only the server-declared fixed included model for
  -- an unowned frame. The local cosmetic record has no ItemId or level.
  local def=type(gear.Catalog)=="table"and gear.Catalog[expected]
  if type(def)~="table"or def.Purchasable~=false then return nil,"FixedTypeUnavailable"end
  return {WeaponId=expected,Included=true}
 end
 local id=load["Slot"..slot]
 if type(id)~="string"or load.Slot1==load.Slot2 then return nil,"InvalidOwnedItem"end
 local item=gear.Inventory[id]
 if type(item)~="table"or item.ItemId~=id or item.WeaponId~=expected or item.Assigned~=true or item.Archived==true then return nil,"MissingOwnedItem"end
 if item.EquippedFrameId~=frameId or item.EquippedSlot~=slot then return nil,"StaleOwnedItem"end
 return {ItemId=id,WeaponId=expected,Level=item.Level,Included=false}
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
 record.ItemId=item.ItemId;record.WeaponId=item.WeaponId;record.Level=item.Level;record.Included=item.Included==true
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
-- No hardpoint selection affordance: both slots are fixed. Keep an inert
-- compatibility method for callers that still clear a previous selection.
function Preview:SelectSlot(_slot)return false end
-- Exact verified art is mounted from either actual owner assignment or
-- the accepted fixed included-type map; this is a passive local preview.
function Preview.Attach(frameClone,frameId,ownerGear,getModuleTemplate,_selectedSlot)
 if not frameClone or not frameClone:IsA("Model")then return nil,"MissingFrameModel"end
 local valid,why,data=Fleet.ValidateTemplate(frameClone,frameId)
 if not valid then return nil,why end
 local self=setmetatable({FrameClone=frameClone,FrameId=frameId,FrameData=data,Slots={}},Preview)
 for i=1,2 do self.Slots[i]=self:_mount(i,ownerGear,getModuleTemplate)end
 return self
end
function Preview:Destroy()
 if self.Destroyed then return end;self.Destroyed=true
 for _,r in pairs(self.Slots)do
  if r.Model and r.Model.Parent then r.Model:Destroy()end
  if r.Cap and r.Cap.Parent then r.Cap.Transparency=r.CapTransparency end
 end
end
return Preview
