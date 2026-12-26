--!nonstrict
-- Read-only common server/client interpretation of real authored plot markers.
-- The server computes its own context from the admitted owner's physical HRP;
-- never accepts a client-supplied proximity or projected visit identifier.
local Context={}
local function distance(pos,part)
	return if part and part:IsA("BasePart")then (pos-part.Position).Magnitude else math.huge
end
function Context.Resolve(world,config,pos,ownerUid,ownedPlotId,generation)
	local out={NearRegister=false,NearBuild=false,NearForge=false,NearDock=false}
	if not world or typeof(pos)~="Vector3"then return out end
	out.NearDock=distance(pos,world:FindFirstChild("BoardingPoint"))<=18
	out.NearForge=math.min(distance(pos,world:FindFirstChild("ServicesPoint")),distance(pos,world:FindFirstChild("ResearchPoint")))<=18
	if pos.Y<2 or pos.Y>18 then return out end
	local plots=world:FindFirstChild("Plots")
	if not plots then return out end
	for _,p in ipairs(plots:GetChildren())do
		local id=p:GetAttribute("PlotId");local slot=config.GetPlot(id)
		if slot and math.abs(pos.X-slot.Position.X)<=36 and math.abs(pos.Z-slot.Position.Z)<=41 then
			out.ViewedPlotId=id
			if id~=ownedPlotId or p:GetAttribute("OwnerUserId")~=ownerUid or p:GetAttribute("PlotGeneration")~=generation then return out end
			out.OwnPlot=true
			local markers=p:FindFirstChild("Markers")
			out.NearRegister=markers~=nil and distance(pos,markers:FindFirstChild("Register"))<=12
			out.NearBuild=markers~=nil and distance(pos,markers:FindFirstChild("BuildTerminal"))<=14
			local rooms=p:FindFirstChild("Rooms");local socketDistance,tankDistance=9,11
			if rooms then for _,room in ipairs(rooms:GetChildren())do
				if room:GetAttribute("Unlocked")==true then
					local rm=room:FindFirstChild("Markers")
					if rm then for _,marker in ipairs(rm:GetChildren())do
						local socket=marker:GetAttribute("SocketId");local d=distance(pos,marker)
						if type(socket)=="string"and d<socketDistance then
							out.NearSocketId=socket;socketDistance=d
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
	if action=="BuyFrame"or action=="SelectFrame"or action=="LevelFrame"or action=="PromoteFrame"or action=="BuyModule"then
		return ctx.NearForge or ctx.NearDock
	end
	if not ctx.OwnPlot then return false end
	if action=="CollectIncome"then return ctx.NearRegister==true end
	if action=="BuyRoom"then return ctx.NearBuild==true end
	if action=="BuyDecoration"or action=="RotateDecoration"or action=="RemoveDecoration"then
		return ctx.NearBuild==true or(ctx.NearSocketId~=nil and payload.SocketId==ctx.NearSocketId)
	end
	if action=="Exhibit"then return ctx.NearTankId~=nil and payload.TankId==ctx.NearTankId end
	if action=="Store"or action=="Feature"or action=="UseTreat"then
		local specimen=owner and owner.Specimens and owner.Specimens[payload.SpecimenId]
		-- Stored specimens cannot be treated/featured as though displayed.
		return specimen~=nil and ctx.NearTankId~=nil and specimen.TankId==ctx.NearTankId
	end
	return true -- remaining own-plot non-spatial inventory/quest operations
end
return Context
