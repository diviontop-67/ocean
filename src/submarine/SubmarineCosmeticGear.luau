--!nonstrict
-- Fitted decorative fictional game gear only. No gameplay effects, aim,
-- projectiles or client requests. Actual equipped identity is supplied by
-- Aquarium authority, and cosmetic origins are from verified art manifests.
local ModuleRig=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("SubmarineShared"):WaitForChild("SubmarineModuleRig"))else require("./SubmarineModuleRig")
local Pods=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("SubmarineShared"):WaitForChild("SubmarinePodPresentation"))else require("./SubmarinePodPresentation")
local Gear={}
Gear.__index=Gear
-- Unique within this server lifetime, even if the cosmetic adapter is
-- recreated. Replicate only an opaque clone token; owned inventory ItemId
-- remains private in the server-side binding record.
local serial=0
local bound=setmetatable({}, {__mode="k"})
local TOKEN="TT_ModuleBindingToken"
local CUE_KIND={BubbleRepeater="Bubble",SonicDisruptor="Sonic",TetherHarpoon="PaddedTether",ArcLance="Arc"}
local ORIGIN={
 BubbleRepeater=Vector3.new(0,.84,-1.17),
 SonicDisruptor=Vector3.new(0,.82,-.93),
 TetherHarpoon=Vector3.new(0,.83,-1.34),
 ArcLance=Vector3.new(0,.85,-1.28),
}
local function markerPose(p)
	if not p then return nil end
	if p:IsA("Attachment")then return if p.Parent and p.Parent:IsA("BasePart")then p.Parent.CFrame*p.CFrame else p.WorldCFrame elseif p:IsA("BasePart")then return p.CFrame end
	return nil
end
local function templateValid(t)
	if not t or not t:IsA("Model")then return false end
	local axis=t:GetAttribute("TT_SubAxis");local marker=markerPose(t:FindFirstChild("ModuleRoot",true))
	return marker~=nil and (axis=="AuthorPosX"or axis=="RuntimeNegZ")and t:FindFirstChildWhichIsA("MeshPart",true)~=nil
end
function Gear.ValidateTemplates(templates)
	for id in pairs(ORIGIN)do
		local t=ModuleRig.SelectTemplate(templates,id)
		if not templateValid(t)then return false,"MissingModuleTemplate:"..id end
		local valid,reason=ModuleRig.ValidateTemplate(t,id);if not valid then return false,id..":"..tostring(reason)end
	end
	return true
end
function Gear.new(templates,now)
	return setmetatable({Templates=templates,Now=now or function()return workspace:GetServerTimeNow()end},Gear)
end
local function setCap(root,slot,occupied)
	local visual=root.Parent:FindFirstChild("AuthoredVisual")
	local cap=visual and visual:FindFirstChild(if slot==1 then "Hardpoint_L_ProtectiveCap"else "Hardpoint_R_ProtectiveCap",true)
	if cap and cap:IsA("BasePart")then
		if occupied then
			if cap:GetAttribute("TT_ModuleCapRestTransparency")==nil then cap:SetAttribute("TT_ModuleCapRestTransparency",cap.Transparency)end
			cap.Transparency=1
		else local rest=cap:GetAttribute("TT_ModuleCapRestTransparency");if type(rest)=="number"then cap.Transparency=rest end end
	end
end
function Gear:_clear(root,slot)
	setCap(root,slot,false)
	local model=root.Parent:FindFirstChild("TT_EquippedCosmetic"..slot);if model then bound[model]=nil;model:Destroy()end
	local origin=root:FindFirstChild("TT_ControlEffectOrigin"..slot);if origin then origin:Destroy()end
end
function Gear:Refresh(root,slot,item)
	if not root or(slot~=1 and slot~=2)then return false end
	if item and (type(item.ItemId)~="string"or item.ItemId=="")then return false end
	local existing=root.Parent:FindFirstChild("TT_EquippedCosmetic"..slot)
	local info=existing and bound[existing]
	local priorOrigin=root:FindFirstChild("TT_ControlEffectOrigin"..slot)
	if item and info and info.ItemId==item.ItemId and existing:GetAttribute("TT_ModuleType")==item.WeaponId
		and existing:GetAttribute(TOKEN)==info.Token and existing:GetAttribute("TT_ModuleRigReady")==true
		and priorOrigin and priorOrigin:IsA("Attachment")and priorOrigin:GetAttribute(TOKEN)==info.Token then
		existing:SetAttribute("TT_ModuleLevel",item.Level);return true
	end
	self:_clear(root,slot)
	if not item then return true end
	local id=item.WeaponId
	local mount=root:FindFirstChild(if slot==1 then "Hardpoint_L"else "Hardpoint_R")
	if not ORIGIN[id]or not mount or not mount:IsA("Attachment")then return false end
	local function mountTemplate(template,artRevision)
		local data=template and ModuleRig.Get(id,artRevision)
		local offset=if artRevision then data and data.EffectOrigin else ORIGIN[id]
		if not offset or not templateValid(template)then return false end
		local clone=template:Clone();if not clone then return false end;clone.Name="TT_EquippedCosmetic"..slot
		local ref=clone:FindFirstChild("ModuleRoot",true);local marker=markerPose(ref)
		local axis=template:GetAttribute("TT_SubAxis")
		local goal=root.CFrame*mount.CFrame
		local delta=if axis=="AuthorPosX"then goal*CFrame.Angles(0,math.pi*.5,0)*marker:Inverse()else goal*marker:Inverse()
		-- Clone is still unparented. These decorative art parts receive a new
		-- verified native visual rig; remove importer-local joints before the
		-- exact single rigid transform so no joint can propagate it twice.
		local placed={}
		for _,node in ipairs(clone:GetDescendants())do
			if node:IsA("JointInstance")or node:IsA("WeldConstraint")then node:Destroy()
			elseif node:IsA("BasePart")then placed[node]=delta*node.CFrame end
		end
		for node,pose in pairs(placed)do node.CFrame=pose end
		for _,node in ipairs(clone:GetDescendants())do
			if node:IsA("BasePart")then
				node.Anchored=false;node.Massless=true;node.CanCollide=false;node.CanTouch=false;node.CanQuery=false
				if node==ref then node.Transparency=1 end
			end
		end
		clone:SetAttribute("TT_ModuleType",id);clone:SetAttribute("TT_ModuleLevel",item.Level)
		serial+=1;local token="ModuleBinding_"..tostring(serial)
		clone:SetAttribute(TOKEN,token)
		clone:SetAttribute("TT_DecorativeOnly",true);clone.Parent=root.Parent
		local valid,moving=ModuleRig.Bind(root,clone,id,goal)
		if not valid then clone:Destroy();return false end
		for _,node in ipairs(clone:GetDescendants())do if node:IsA("BasePart")and not moving[node]then
			local w=Instance.new("WeldConstraint");w.Name="TT_ModuleArtWeld";w.Part0=root;w.Part1=node;w.Parent=node
		end end
		local origin=Instance.new("Attachment");origin.Name="TT_ControlEffectOrigin"..slot
		-- Exact authored marker, never an inferred gameplay contact point.
		origin.CFrame=mount.CFrame*CFrame.new(offset);origin:SetAttribute(TOKEN,token);origin.Parent=root
		bound[clone]={ItemId=item.ItemId,Token=token,MountedAt=self.Now()}
		setCap(root,slot,true)
		return true
	end
	local template,artRevision=ModuleRig.SelectTemplate(self.Templates,id)
	if mountTemplate(template,artRevision)then return true end
	-- A clone can fail a second geometry check (for example a missing
	-- streamed marker). Preserve the valid old cosmetic model, never a
	-- partially admitted new model. No inventory or action changes.
	if artRevision then return mountTemplate(ModuleRig.SelectTemplate(self.Templates,id,true),nil)end
	return false
end
-- Cosmetic cue derives solely from accepted server control presentation.
function Gear.SetControlVisual(root,control)
	if not root or type(control)~="table"then return end
	local latest={}
	for _,fx in ipairs(control.Effects or {})do
		local slot=fx.Slot;local model=(slot==1 or slot==2)and root.Parent:FindFirstChild("TT_EquippedCosmetic"..slot)
		local prior=model and model:GetAttribute("TT_ModuleCueStart");local binding=model and bound[model]
		if model and binding and CUE_KIND[model:GetAttribute("TT_ModuleType")]==fx.Kind and type(fx.Id)=="string"
			and type(fx.StartsAt)=="number"and fx.StartsAt==fx.StartsAt and math.abs(fx.StartsAt)<1e12 and fx.StartsAt>=binding.MountedAt
			and type(fx.EndsAt)=="number"and fx.EndsAt>=fx.StartsAt and math.abs(fx.EndsAt)<1e12
			and (type(prior)~="number"or fx.StartsAt>=prior)then
			if not latest[fx.Slot]or fx.StartsAt>=latest[fx.Slot].StartsAt then latest[fx.Slot]=fx end
		end
	end
	for slot,fx in pairs(latest)do
		local model=root.Parent:FindFirstChild("TT_EquippedCosmetic"..slot)
		if model and CUE_KIND[model:GetAttribute("TT_ModuleType")]==fx.Kind and model:GetAttribute("TT_ModuleCueId")~=fx.Id then
			model:SetAttribute("TT_ModuleCueStart",fx.StartsAt);model:SetAttribute("TT_ModuleCueEnd",fx.EndsAt)
			model:SetAttribute("TT_ModuleCueId",fx.Id)
		end
	end
end
function Gear.SetPods(root,profile)
	return Pods.Publish(root,profile)
end
return Gear
