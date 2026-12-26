--!nonstrict
-- Server-only genuine R15 visitor avatar template creation. Original synthetic
-- descriptions; never fetch real player outfits or invent asset IDs.
-- One asynchronous bounded batch. Presentation clones locally; no economy.
local Factory={}
local running=setmetatable({}, {__mode="k"})
local OUTIFTS={
	{Key="Visitor_Casual_A",Name="Jamie",Kind="Casual Visitor",Skin={239,196,158},Shirt={59,149,152},Pants={43,66,82},Shoes={232,225,207},Height=.97,Width=.92,Body=.46,Proportion=.40,Accessory="Cap"},
	{Key="Visitor_Casual_B",Name="Robin",Kind="Casual Visitor",Skin={116,77,58},Shirt={231,163,90},Pants={50,83,110},Shoes={31,53,64},Height=1.05,Width=.96,Body=.62,Proportion=.35,Accessory="Sunhat"},
	{Key="Visitor_Explorer_A",Name="Ari",Kind="Young Explorer",Skin={205,152,105},Shirt={76,139,185},Pants={52,73,85},Shoes={232,226,207},Height=.92,Width=.90,Body=.38,Proportion=.30,Accessory="Backpack"},
	{Key="Visitor_Collector_A",Name="Morgan",Kind="Collector",Skin={167,112,77},Shirt={112,105,163},Pants={30,55,72},Shoes={206,194,172},Height=1.03,Width=.88,Body=.68,Proportion=.55,Accessory="Camera"},
	{Key="Visitor_AnimalLover_A",Name="Sam",Kind="Animal Lover",Skin={245,209,180},Shirt={160,129,90},Pants={84,124,93},Shoes={62,81,89},Height=.96,Width=1.02,Body=.35,Proportion=.24,Accessory="Sunhat"},
	{Key="Visitor_Explorer_B",Name="Noah",Kind="Young Explorer",Skin={94,59,48},Shirt={71,143,141},Pants={39,67,77},Shoes={226,209,164},Height=.95,Width=.88,Body=.52,Proportion=.46,Accessory="Vest"},
	{Key="Visitor_Collector_B",Name="Taylor",Kind="Collector",Skin={218,174,133},Shirt={195,124,98},Pants={57,59,92},Shoes={201,185,160},Height=1.08,Width=.96,Body=.56,Proportion=.46,Accessory="Camera"},
	{Key="Visitor_AnimalLover_B",Name="Drew",Kind="Animal Lover",Skin={131,91,70},Shirt={91,129,174},Pants={63,88,74},Shoes={240,224,191},Height=1.0,Width=1.04,Body=.40,Proportion=.38,Accessory="Backpack"}
}
Factory.Outfits=OUTIFTS
local REQUIRED={"HumanoidRootPart","Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"}
local function rgb(t) return Color3.fromRGB(t[1],t[2],t[3]) end

function Factory.IsGenuineRig(model)
	if not model or not model:IsA("Model") then return false end
	local h=model:FindFirstChildOfClass("Humanoid")
	if not h or h.RigType~=Enum.HumanoidRigType.R15 then return false end
	for _,name in ipairs(REQUIRED) do
		local p=model:FindFirstChild(name)
		if not p or not p:IsA("BasePart") then return false end
	end
	local joints=0; local meshBody=0
	for _,x in ipairs(model:GetDescendants()) do
		if x:IsA("Motor6D") or x:IsA("AnimationConstraint") then joints+=1 end
	end
	for _,name in ipairs(REQUIRED) do
		if name~="HumanoidRootPart" then local p=model:FindFirstChild(name);if p:IsA("MeshPart") or p:FindFirstChildOfClass("SpecialMesh") then meshBody+=1 end end
	end
	-- Reject fake block visitor models even if someone attached a Humanoid.
	return joints>=13 and meshBody>=12
end
local function verifyTemplate(model,outfit)
	if not Factory.IsGenuineRig(model) then return false end
	local root=model:FindFirstChild("HumanoidRootPart");local h=model:FindFirstChildOfClass("Humanoid")
	model.PrimaryPart=root;h.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None;h.AutoRotate=false
	h.BreakJointsOnDeath=false;h.WalkSpeed=0;h.JumpPower=0
	for _,x in ipairs(model:GetDescendants()) do
		if x:IsA("BasePart") then
			x.CanCollide=false;x.CanTouch=false;x.CanQuery=false;x.Massless=true
			x.Anchored=x==root;x.CastShadow=x~=root
		elseif x:IsA("Script") or x:IsA("LocalScript") or x:IsA("ModuleScript") then x:Destroy()
		elseif x:IsA("AnimationConstraint") then
			-- Supports both AvatarJointUpgrade rigs and legacy Motor6D rigs.
			pcall(function() x.IsKinematic=true end)
		end
	end
	local box,size=model:GetBoundingBox()
	local foot=math.clamp(root.Position.Y-(box.Position.Y-size.Y/2),1.3,4.5)
	model:SetAttribute("TT_VisitorGroundOffset",foot);model:SetAttribute("TT_GenuineR15Visitor",true)
	model:SetAttribute("DisplayName",outfit.Name);model:SetAttribute("VisitorType",outfit.Kind);model:SetAttribute("OutfitKey",outfit.Key)
	return true
end

local function outfitVisuals(model,outfit,templateFolder)
	local skin,shirt,pants,shoes=rgb(outfit.Skin),rgb(outfit.Shirt),rgb(outfit.Pants),rgb(outfit.Shoes)
	-- Body mesh regions provide original colored clothing silhouettes even when
	-- optional authored textures have not been verified/imported. No asset IDs.
	for _,name in ipairs(REQUIRED) do
		local p=model:FindFirstChild(name)
		if p and name~="HumanoidRootPart" then
			if name=="Head" or string.find(name,"Hand",1,true) or string.find(name,"LowerArm",1,true) then p.Color=skin
			elseif name=="UpperTorso" or string.find(name,"UpperArm",1,true) then p.Color=shirt
			elseif string.find(name,"Foot",1,true) then p.Color=shoes
			else p.Color=pants end
		end
	end
	local wardrobe=templateFolder:FindFirstChild("VisitorOutfits")
	local approved=wardrobe and wardrobe:FindFirstChild(outfit.Key)
	-- Wardrobe is explicitly approved authored local/imported assets, not arbitrary URLs.
	if approved and approved:GetAttribute("TT_VerifiedOutfit")==true then
		for _,source in ipairs(approved:GetChildren()) do
			if source:IsA("Shirt") and source.ShirtTemplate~="" then
				local old=model:FindFirstChildOfClass("Shirt");if old then old:Destroy() end;source:Clone().Parent=model
			elseif source:IsA("Pants") and source.PantsTemplate~="" then
				local old=model:FindFirstChildOfClass("Pants");if old then old:Destroy() end;source:Clone().Parent=model
			end
		end
	end
end
local function attachArt(model,outfit,templateFolder)
	local world=templateFolder:FindFirstChild("World")
	local source=world and world:FindFirstChild("VisitorAccessory_"..outfit.Accessory)
	if not source or not (source:IsA("Model") or source:IsA("MeshPart")) then return end
	local targetName,offset,referenceSize,yaw
	if outfit.Accessory=="Cap" or outfit.Accessory=="Sunhat" then targetName="Head";referenceSize=1.33;yaw=0
	elseif outfit.Accessory=="Backpack" then targetName="UpperTorso";referenceSize=1.07;yaw=math.pi
	elseif outfit.Accessory=="Camera" then targetName="RightHand";referenceSize=.63;yaw=0
	elseif outfit.Accessory=="Vest" then targetName="UpperTorso";referenceSize=1.2;yaw=0 else return end
	local target=model:FindFirstChild(targetName);if not target or not target:IsA("BasePart") then return end
	local m=Instance.new("Model");m.Name="Original_"..outfit.Accessory;source:Clone().Parent=m;m.Parent=model
	local ok=pcall(function()
		local _,size=m:GetBoundingBox()
		if size.X<=0 or size.Y<=0 or size.Z<=0 then error("InvalidAccessory") end
		local scale
		if targetName=="Head" then
			scale=target.Size.X/referenceSize*(outfit.Accessory=="Sunhat" and 1.10 or 1.0)
			offset=Vector3.new(0,target.Size.Y*.48,0)
		elseif outfit.Accessory=="Backpack" then
			scale=target.Size.X*.82/referenceSize;offset=Vector3.new(0,-target.Size.Y*.43,target.Size.Z*.55+.16)
		elseif outfit.Accessory=="Vest" then
			scale=target.Size.X*.98/referenceSize;offset=Vector3.new(0,-target.Size.Y*.48,-target.Size.Z*.53)
		else
			scale=.56;offset=Vector3.new(0,-target.Size.Y*.10,-.16)
		end
		m:ScaleTo(m:GetScale()*scale)
		local box,bsize=m:GetBoundingBox()
		local rel=m:GetPivot():ToObjectSpace(box).Position
		local center=offset+Vector3.new(0,bsize.Y*.5,0)
		m:PivotTo(target.CFrame*CFrame.new(center)*CFrame.Angles(0,yaw,0)*CFrame.new(-rel))
		for _,p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored=false;p.CanCollide=false;p.CanQuery=false;p.CanTouch=false;p.Massless=true
				local w=Instance.new("WeldConstraint");w.Part0=target;w.Part1=p;w.Parent=p
			elseif p:IsA("Script") or p:IsA("LocalScript") or p:IsA("ModuleScript") then p:Destroy() end
		end
	end)
	if not ok then m:Destroy() end
end
local function createRig(players,folder,templates,outfit)
	local desc=Instance.new("HumanoidDescription");desc.Name="SyntheticVisitorDescription"
	pcall(function() desc.UseAvatarSettings=false end)
	desc.HeightScale=outfit.Height;desc.WidthScale=outfit.Width;desc.DepthScale=.94;desc.HeadScale=1.0
	desc.BodyTypeScale=outfit.Body;desc.ProportionScale=outfit.Proportion
	desc.HeadColor=rgb(outfit.Skin);desc.LeftArmColor=rgb(outfit.Skin);desc.RightArmColor=rgb(outfit.Skin)
	desc.TorsoColor=rgb(outfit.Shirt);desc.LeftLegColor=rgb(outfit.Pants);desc.RightLegColor=rgb(outfit.Pants)
	local ok,m=pcall(function() return players:CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R15) end)
	desc:Destroy()
	if not ok or not m or not Factory.IsGenuineRig(m) then
		if ok and m then m:Destroy() end;return false
	end
	m.Name=outfit.Key
	outfitVisuals(m,outfit,templates);attachArt(m,outfit,templates)
	if not verifyTemplate(m,outfit) then m:Destroy();return false end
	m.Parent=folder;return true
end

function Factory.Start(templates,options)
	assert(templates,"Canonical v1.2 Templates folder required")
	local existing=templates:FindFirstChild("VisitorAvatars")
	if existing and not existing:IsA("Folder") then return nil,"VisitorAvatarsNameOccupied" end
	local folder=existing or Instance.new("Folder")
	if not existing then folder.Name="VisitorAvatars";folder.Parent=templates end
	if running[folder] then return folder end
	running[folder]=true;folder:SetAttribute("Ready",false)
	local players=(options and options.players) or game:GetService("Players")
	task.spawn(function()
		local ready=0
		for _,outfit in ipairs(OUTIFTS) do
			if not folder.Parent or not running[folder] then break end
			local pre=folder:FindFirstChild(outfit.Key)
			if pre and verifyTemplate(pre,outfit) then ready+=1
			else
				-- Never delete an unrelated owner model. A wrong-rig same-name entry
				-- remains reported invalid, not silently replaced or imitated.
				if not pre then
					local ok=createRig(players,folder,templates,outfit)
					if not ok then task.wait(.35);if running[folder] and folder.Parent then ok=createRig(players,folder,templates,outfit) end end
					if ok then ready+=1 end
				end
			end
			folder:SetAttribute("ReadyCount",ready);task.wait(.05)
		end
		if folder.Parent and running[folder] then
			folder:SetAttribute("Ready",ready>0);folder:SetAttribute("Degraded",ready<#OUTIFTS)
		end
		running[folder]=nil
	end)
	return folder
end

function Factory.Stop(folder)
	running[folder]=nil
	-- Parent owns template lifetime; do not destroy manually imported verified rigs.
end
return Factory
