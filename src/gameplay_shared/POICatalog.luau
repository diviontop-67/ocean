--!strict
--[[
POICatalog - authored launch landmarks: Starting Tunnel, Broken Fleet and
Lantern House. Positions are initial compact-map coordinates; runtime markers
are tagged so level designers can move them without touching UI code.
]]

local POICatalog = {
	StartingTunnel = {
		Id = "StartingTunnel",
		DisplayName = "The Starting Tunnel",
		POIType = "StartingBase",
		Position = Vector3.new(-420, 4, 320),
		DiscoveryRadius = 220,
		ApproachRadius = 45,
		MapVisibility = "Always",
		DiscoveryKey = "StartingTunnel",
		AtlasXP = 10,
	},
	BrokenFleet = {
		Id = "BrokenFleet",
		DisplayName = "The Broken Fleet",
		POIType = "WreckField",
		Position = Vector3.new(150, 2, 110),
		DiscoveryRadius = 190,
		ApproachRadius = 60,
		MapVisibility = "AfterSighting",
		DiscoveryKey = "BrokenFleet",
		AtlasXP = 60,
	},
	LanternHouse = {
		Id = "LanternHouse",
		DisplayName = "The Lantern House",
		POIType = "Lighthouse",
		Position = Vector3.new(-140, 3, 190),
		DiscoveryRadius = 180,
		ApproachRadius = 55,
		MapVisibility = "AfterDiscovery",
		DiscoveryKey = "LanternHouse",
		AtlasXP = 60,
	},
}

local Order = { "StartingTunnel", "BrokenFleet", "LanternHouse" }

return table.freeze({
	Places = table.freeze(POICatalog),
	Order = table.freeze(Order),
	Get = function(id: string)
		return POICatalog[id]
	end,
})
