--!nonstrict
-- Read-only common server/client interpretation of real authored plot markers.
-- The server computes its own context from the admitted owner's physical HRP;
-- never accepts a client-supplied proximity or projected visit identifier.
local Merchant=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("AquariumShared"):WaitForChild("MerchantCatalog"))else require("../aquarium/MerchantCatalog")
local Context={}
Context.MerchantRange=12
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local function point(p)return typeof(p)=="Vector3"and finite(p.X)and finite(p.Y)and finite(p.Z)end
local function distance(pos,part)
	if not part or not part:IsA("BasePart")then return math.huge end
	-- Read the live Instance property once in this resolution. No cached
	-- position survives a call or crosses a world/plot-generation boundary.
	local here=part.Position
	return if point(here)then (pos-here).Magnitude else math.huge
end
-- Resolve only the actual server-created marker of the specified vendor.
-- Caller cannot substitute another coordinate; contractor checks exact
-- owner/plot generation and may never use another aquarium's merchant.
function Context.MerchantMarker(world,id,ownerUid,plotId,generation)
	if not world or not Merchant.IsMerchant(id)then return nil end
	local marker
	if Merchant.RequiresOwnPlot(id)then
		local plots=world:FindFirstChild("Plots")
		local plot=plots and type(plotId)=="string"and plots:FindFirstChild(plotId)
		if not plot or plot:GetAttribute("PlotId")~=plotId or plot:GetAttribute("OwnerUserId")~=ownerUid or plot:GetAttribute("PlotGeneration")~=generation then return nil end
		local markers=plot:FindFirstChild("Markers");marker=markers and markers:FindFirstChild(id)
	else
		local merchants=world:FindFirstChild("Merchants")
		local vendor=merchants and merchants:FindFirstChild(id)
		if not vendor or vendor:GetAttribute("MerchantId")~=id then return nil end
		marker=vendor:FindFirstChild("Interact")
	end
	if not marker or not marker:IsA("BasePart")or marker:GetAttribute("MerchantId")~=id or not point(marker.Position)then return nil end
	return marker
end
-- The server's verified marker is necessary but not sufficient if its
-- actual avatar has since been removed/replaced. Never open an invisible
-- or unrelated NPC just because a stale readiness attribute survived.
function Context.MerchantAvatarReady(marker,id)
	if not marker or marker:GetAttribute("MerchantVisualReady")~=true then return false end
	local parent=marker.Parent
	if Merchant.RequiresOwnPlot(id)then parent=parent and parent.Parent end
	local model=parent and parent:FindFirstChild("MerchantAvatar_"..id)
	if not model or not model:IsA("Model")or model:GetAttribute("TT_GenuineMerchant")~=true or model:GetAttribute("MerchantId")~=id then return false end
	local root=model:FindFirstChild("HumanoidRootPart");local head=model:FindFirstChild("Head")
	local hum=model:FindFirstChildOfClass("Humanoid")
	return root~=nil and root:IsA("BasePart")and root.Anchored and not root.CanCollide
		and head~=nil and head:IsA("BasePart")and hum~=nil and finite(hum.Health)and hum.Health>0 and hum.RigType.Name=="R15"
end
function Context.Resolve(world,config,pos,ownerUid,ownedPlotId,generation,requireVisual)
	local out={NearRegister=false,NearBuild=false,NearForge=false,NearDock=false}
	if not world or not point(pos)then return out end
	out.NearDock=distance(pos,world:FindFirstChild("BoardingPoint"))<=18
	out.NearForge=distance(pos,world:FindFirstChild("ServicesPoint"))<=18
	local island=config.Island
	out.NearHarbor=island~=nil and pos.Y>=2 and pos.Y<=20
		and math.abs(pos.X-island.Center.X)<=island.HalfExtents.X+8 and math.abs(pos.Z-island.Center.Z)<=island.HalfExtents.Z+8
	if pos.Y<2 or pos.Y>18 then return out end
	local nearest,unavailable=math.huge,math.huge
	local function consider(id)
		local marker=Context.MerchantMarker(world,id,ownerUid,ownedPlotId,generation)
		local d=distance(pos,marker)
		if d<=Context.MerchantRange then
			if requireVisual==true and not Context.MerchantAvatarReady(marker,id) then
				if d<unavailable then unavailable=d;out.NearMerchantUnavailableId=id end
			elseif d<nearest then nearest=d;out.NearMerchantId=id end
		end
	end
	for _,id in ipairs(Merchant.Ids)do if not Merchant.RequiresOwnPlot(id)then consider(id)end end
	local plots=world:FindFirstChild("Plots")
	if not plots then return out end
	for _,p in ipairs(plots:GetChildren())do
		local id=p:GetAttribute("PlotId");local slot=config.GetPlot(id)
		if slot and math.abs(pos.X-slot.Position.X)<=36 and math.abs(pos.Z-slot.Position.Z)<=41 then
			out.ViewedPlotId=id
			if id~=ownedPlotId or p:GetAttribute("OwnerUserId")~=ownerUid or p:GetAttribute("PlotGeneration")~=generation then return out end
			out.OwnPlot=true
			consider("AquariumContractor")
   if p:GetAttribute("TT_GranularConstruction")==true and p:GetAttribute("TT_ConstructionInstalled")~=true then return out end
			local markers=p:FindFirstChild("Markers")
			out.NearRegister=markers~=nil and distance(pos,markers:FindFirstChild("Register"))<=12
			out.NearBuild=markers~=nil and distance(pos,markers:FindFirstChild("BuildTerminal"))<=14
			local rooms=p:FindFirstChild("Rooms");local socketDistance,tankDistance,expansionDistance=9,11,12
			if rooms then for _,room in ipairs(rooms:GetChildren())do
				local unlocked=room:GetAttribute("Unlocked")
				if unlocked==false then
					local pad=room:FindFirstChild("ExpansionPad")
					if pad and pad:GetAttribute("IsExpansionPad")==true and pad:GetAttribute("Locked")==true then
						local roomId=pad:GetAttribute("RoomId")
						if type(roomId)=="string"and roomId==room:GetAttribute("RoomId")then
							local d=distance(pos,pad)
							if d<expansionDistance then out.NearExpansionRoomId=roomId;expansionDistance=d end
						end
					end
				elseif unlocked==true then
					local optional=room:FindFirstChild("OptionalTankPad_TankStarterC")
					local snap=optional and optional:FindFirstChild("SnapPad")
					if snap and distance(pos,snap)<=12 then out.NearExpansionTankId="TankStarterC"end
					local rm=room:FindFirstChild("Markers")
					if rm then for _,marker in ipairs(rm:GetChildren())do
						local socket=marker:GetAttribute("SocketId")
						if type(socket)=="string"then
							local d=distance(pos,marker)
							if d<socketDistance then out.NearSocketId=socket;socketDistance=d end
						end
					end end
					for _,tank in ipairs(room:GetChildren())do
						local tid=tank:GetAttribute("TankId")
						if type(tid)=="string"then
							local d=distance(pos,tank:FindFirstChild("Interact"))
							if d<tankDistance then out.NearTankId=tid;tankDistance=d end
						end
					end
				end
			end end
			return out
		end
	end
	return out
end
function Context.Authorize(ctx,action,payload,owner)
	local required=Merchant.RequiredMerchant(action)
	if required then
		-- Near marker alone is only a prompt. The server must derive ActiveMerchantId
		-- from its ephemeral successful interaction and current proximity.
		return ctx.ActiveMerchantId==required and ctx.NearMerchantId==required
			and (not Merchant.RequiresOwnPlot(required)or ctx.OwnPlot==true)
	end
	if action=="SkipTutorial"or action=="ClaimQuest"or action=="ClaimDailyReward"or action=="UpdatePreferences"or action=="RemapControl"or action=="ResetControls"then return true end
	if not ctx.OwnPlot then return false end
	if action=="CollectIncome"then return ctx.NearRegister==true or (owner and owner.GranularConstruction==true and ctx.ActiveMerchantId=="AquariumContractor"and ctx.NearMerchantId=="AquariumContractor")end
	-- Former direct purchase gates are not valid routes. If a future catalog
	-- accidentally loses a required mapping, these actions still fail closed.
	if action=="BuyAccreditation"or action=="BuyConstructionPiece"or action=="BuyRoom"or action=="BuyTank"or action=="RemoveTank"or action=="BuyDecoration"or action=="RotateDecoration"or action=="RemoveDecoration"
		or action=="BuyFrame"or action=="SelectFrame"or action=="LevelFrame"or action=="PromoteFrame"or action=="BuyModule"
		or action=="EquipModule"or action=="RemoveModule"or action=="BuyWeapon"or action=="EquipWeapon"or action=="RemoveWeapon"or action=="UpgradeWeapon"then return false end
	if action=="Exhibit"then return ctx.NearTankId~=nil and payload.TankId==ctx.NearTankId end
	if action=="Store"or action=="Feature"or action=="UseTreat"then
		local specimen=owner and owner.Specimens and owner.Specimens[payload.SpecimenId]
		-- Stored specimens cannot be treated/featured as though displayed.
		return specimen~=nil and ctx.NearTankId~=nil and specimen.TankId==ctx.NearTankId
	end
	-- Current owner-only, non-spatial actions are the only fallback. A new
	-- catalog action must declare its own spatial/vendor requirement first.
	return action=="Sell" or action=="FavouriteSpecimen" or action=="BuyTreat" or action=="RenameAquarium" or action=="ResolveCrash"
end
return Context
