--!strict
--[[
StationCatalog - stable station IDs/types and estimated anchor offsets in ship
root-local space (forward -Z, starboard +X, up +Y). Runtime places invisible
anchored=false markers welded to ShipRoot; final ship art only needs to keep the
same station IDs.

LayoutKey maps each station onto its authoritative mount in ShipLayout
(Station_<LayoutKey> attachment / computed layout position).
]]

local StationCatalog = {
	Helm = {
		Id = "Helm",
		LayoutKey = "Helm",
		Type = "Helm",
		DisplayName = "Ship's Wheel",
		Position = Vector3.new(0, 0, 18),
		MaxUseDistance = 12,
		RequiresActiveVoyage = false,
		CooldownSeconds = 0.15,
	},
	ForeSailTrim = {
		Id = "ForeSailTrim",
		LayoutKey = "ForeSailTrim",
		Type = "SailTrim",
		DisplayName = "Fore Sail Trim",
		Position = Vector3.new(0, 3, -9),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.35,
	},
	MainSailTrim = {
		Id = "MainSailTrim",
		LayoutKey = "MainSailTrim",
		Type = "SailTrim",
		DisplayName = "Main Sail Trim",
		Position = Vector3.new(0, 3, -2),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.35,
	},
	AnchorWindlass = {
		Id = "AnchorWindlass",
		LayoutKey = "AnchorWindlass",
		Type = "Anchor",
		DisplayName = "Anchor Windlass",
		Position = Vector3.new(0, 2, -22),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.6,
	},
	BilgePump = {
		Id = "BilgePump",
		LayoutKey = "BilgePump",
		Type = "BilgePump",
		DisplayName = "Bilge Pump",
		Position = Vector3.new(-5, 1, 4),
		MaxUseDistance = 11,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.3,
	},
	RepairPointPort = {
		Id = "RepairPointPort",
		LayoutKey = "RepairPointPort",
		Type = "Repair",
		DisplayName = "Port Repair Point",
		Position = Vector3.new(-10, 2, 2),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.4,
	},
	RepairPointStarboard = {
		Id = "RepairPointStarboard",
		LayoutKey = "RepairPointStarboard",
		Type = "Repair",
		DisplayName = "Starboard Repair Point",
		Position = Vector3.new(10, 2, 2),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.4,
	},
	HarpoonPort = {
		Id = "HarpoonPort",
		LayoutKey = "HarpoonPort",
		Type = "Harpoon",
		DisplayName = "Port Harpoon Launcher",
		Position = Vector3.new(-11, 4, -4),
		MaxUseDistance = 13,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.7,
	},
	HarpoonStarboard = {
		Id = "HarpoonStarboard",
		LayoutKey = "HarpoonStarboard",
		Type = "Harpoon",
		DisplayName = "Starboard Harpoon Launcher",
		Position = Vector3.new(11, 4, -4),
		MaxUseDistance = 13,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.7,
	},
	FishingRail = {
		Id = "FishingRail",
		LayoutKey = "FishingRail",
		Type = "Fishing",
		DisplayName = "Fishing Rail",
		Position = Vector3.new(11, 2, 9),
		MaxUseDistance = 14,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.5,
	},
	GalleyCooker = {
		Id = "GalleyCooker",
		LayoutKey = "GalleyCooker",
		Type = "Cooker",
		DisplayName = "Galley Cooker",
		Position = Vector3.new(-6, 1, 7),
		MaxUseDistance = 12,
		RequiresActiveVoyage = true,
		CooldownSeconds = 0.4,
	},
	NavigationTable = {
		Id = "NavigationTable",
		LayoutKey = "NavigationTable",
		Type = "Navigation",
		DisplayName = "Navigation Table",
		Position = Vector3.new(5, 2, -10),
		MaxUseDistance = 12,
		RequiresActiveVoyage = false,
		CooldownSeconds = 0.3,
	},
	CargoHatch = {
		Id = "CargoHatch",
		LayoutKey = "CargoHatch",
		Type = "Cargo",
		DisplayName = "Cargo Hatch",
		Position = Vector3.new(0, 2, 8),
		MaxUseDistance = 12,
		RequiresActiveVoyage = false,
		CooldownSeconds = 0.3,
	},
}

local Order = table.freeze({
	"Helm",
	"ForeSailTrim",
	"MainSailTrim",
	"AnchorWindlass",
	"BilgePump",
	"RepairPointPort",
	"RepairPointStarboard",
	"HarpoonPort",
	"HarpoonStarboard",
	"FishingRail",
	"GalleyCooker",
	"NavigationTable",
	"CargoHatch",
})

local LayoutKeys = {}
for _, id in ipairs(Order) do
	local spec = StationCatalog[id]
	LayoutKeys[id] = if spec ~= nil then spec.LayoutKey else id
end

return table.freeze({
	Stations = table.freeze(StationCatalog),
	Order = Order,
	LayoutKeys = table.freeze(LayoutKeys),
})
