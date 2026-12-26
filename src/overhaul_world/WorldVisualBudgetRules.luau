--!nonstrict
-- Pure visibility/LOD policy. Physical objects/authority are never changed.
local Rules={}
function Rules.Class(key)
	if type(key)~="string" then return "Other" end
	if key:match("^AquariumRoom_") or key:match("^AquariumLocked_") then return "Room" end
	if key:match("^AquariumTank_") then return "Tank" end
	if key:match("^Decor_") then return "Decor" end
	if key:match("^HabitatFloor_") then return "Floor" end
	if key:match("^Habitat_") then
		if key:find("Arch",1,true) or key:find("Overhang",1,true) or key:find("Marker",1,true) then return "Landmark" end
		return "Habitat"
	end
	if key=="AquaForgeHangar" or key=="IslandResearchKiosk" or key=="IslandServiceKiosk" or key=="SaltglassGateArch" or key=="HarborBuoy_A" then return "Landmark" end
	if key=="IslandPalm_A" or key=="IslandShrub_A" or key=="IslandLamp_A" or key=="IslandBench_A" then return "Foliage" end
	return "Other"
end
function Rules.Decision(key,distance,mobile,hasLOD,previousState)
	local class=Rules.Class(key)
	local d=tonumber(distance) or math.huge;if d~=d then d=math.huge end
	local near,far,canHide,priority
	if class=="Room" then near,far,canHide,priority=mobile and 40 or 70,math.huge,false,10
	elseif class=="Tank" then near,far,canHide,priority=mobile and 31 or 49,mobile and 62 or 95,true,5
	elseif class=="Decor" then near,far,canHide,priority=mobile and 24 or 40,mobile and 48 or 78,true,2
	elseif class=="Landmark" then near,far,canHide,priority=mobile and 90 or 135,mobile and 190 or 300,false,9
	elseif class=="Habitat" then near,far,canHide,priority=mobile and 78 or 120,mobile and 155 or 240,true,4
	elseif class=="Floor" then near,far,canHide,priority=mobile and 110 or 170,math.huge,false,8
	elseif class=="Foliage" then near,far,canHide,priority=mobile and 58 or 86,mobile and 150 or 230,true,6
	else return "Detailed",1 end
	-- Small exhibit decorations without a cheap LOD should not draw high-detail
	-- replicas across every neighbouring owner plot. Inside the actual room
	-- (max room camera distance ~24), detailed authored visuals remain visible.
	if class=="Decor" and not hasLOD then far=near end
	-- Hysteresis avoids destroying and cloning assets every time a player
	-- rocks back and forth over a distance boundary. Initial policy is pure.
	local nearBand=math.min(6,near*.12);local farBand=math.min(8,far*.10)
	local nearLimit=near
	local farLimit=far
	if previousState=="Detailed" then nearLimit=near+nearBand
	elseif previousState=="LOD1" or previousState=="Hidden" then nearLimit=near-nearBand end
	if previousState=="Hidden" then farLimit=far-farBand
	elseif previousState=="Detailed" or previousState=="LOD1" then farLimit=far+farBand end
	if canHide and d>farLimit then return "Hidden",priority end
	if d>nearLimit and hasLOD then return "LOD1",priority end
	return "Detailed",priority
end
-- Finite authored map: structural silhouettes have their own reserved
-- low-detail pool, independent of optional foliage/interior replacements.
-- Otherwise exhausting an optional cap incorrectly upgrades distant rooms
-- to expensive detailed geometry on low-memory devices.
function Rules.Cap(mobile) return mobile and 24 or 48 end
function Rules.StructuralCap() return 64 end
function Rules.IsStructural(key)
	local class=Rules.Class(key)
	return class=="Room" or class=="Landmark" or class=="Floor"
end
function Rules.BudgetState(key,state,optionalUsed,structuralUsed,mobile)
	if state~="LOD1" then return state,optionalUsed,structuralUsed end
	if Rules.IsStructural(key) then
		if structuralUsed>=Rules.StructuralCap() then return "Detailed",optionalUsed,structuralUsed end
		return state,optionalUsed,structuralUsed+1
	end
	if optionalUsed>=Rules.Cap(mobile) then return "Hidden",optionalUsed,structuralUsed end
	return state,optionalUsed+1,structuralUsed
end
return Rules
