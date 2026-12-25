--!strict
--[[
ShipLayout - authoritative ship-local mount positions for the 56x18 brigantine
stations (Station_*) and props (Prop_*), plus the server-derived helm-panel
access rules. Pure data + pure helpers (safe to require from Lune tests, the
server and ReplicatedStorage.GameplayShared).

Ship local axes: forward = -Z, starboard = +X, up = +Y.
Coordinates below are authored for a 56 long / 18 beam hull and offset in Y
from DeckY (placeholder default DeckY = 3.0, matching
ShipAssemblySetup.DEFAULT_DIMS). computeLayout(dims) scales X by Beam/18 and Z
by Length/56 (same clamps the legacy station markers used) and applies
dims.DeckY.

Helm panel access is never trusted from the client: a player seated at
HelmSeat may invoke only allowlisted station actions on the active ship while
the voyage allows helm control. Launchers (harpoons) are excluded unless the
monster weapon window is ready. Non-helm requests still require physical
proximity.
]]

local ShipLayout = {}

local BASE_LENGTH = 56
local BASE_BEAM = 18
local BASE_HEIGHT = 40
local DEFAULT_DECK_Y = 3.0

ShipLayout.DEFAULT_DIMS = table.freeze({
	Length = BASE_LENGTH,
	Beam = BASE_BEAM,
	Height = BASE_HEIGHT,
	DeckY = DEFAULT_DECK_Y,
})

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function resolveDimension(value: any, fallback: number, minimum: number?): number
	if not isFiniteNumber(value) then
		return fallback
	end
	if minimum ~= nil and value < minimum then
		return fallback
	end
	return value
end

local function trim(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

-- Case/prefix-insensitive token: "Station_RepairPointPort" -> "repairpointport".
local function normalizeToken(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local s = trim(value)
	if s == "" then
		return nil
	end
	s = string.gsub(s, "^[Ss]tation_", "")
	s = string.gsub(s, "^[Pp]rop_", "")
	s = string.gsub(s, "[%s%-_]+", "")
	if s == "" then
		return nil
	end
	return string.lower(s)
end

-- Station specs: x/z for the 56x18 base hull, y offset above DeckY, yaw in
-- degrees for the mount's facing (-Z at yaw 0; +90 faces port/-X, -90 faces
-- starboard/+X). Order mirrors StationCatalog.Order, with Lookout appended.
local STATION_SPECS = {
	{ key = "Helm", x = 0, y = 3.4, z = 21.0, yaw = 0 },
	{ key = "ForeSailTrim", x = 2.0, y = 1.6, z = -9.5, yaw = 0 },
	{ key = "MainSailTrim", x = -2.0, y = 1.6, z = 6.5, yaw = 0 },
	{ key = "AnchorWindlass", x = 0, y = 1.4, z = -17.5, yaw = 0 },
	{ key = "BilgePump", x = -5.5, y = 1.2, z = 2.0, yaw = 90 },
	{ key = "RepairPointPort", x = -7.0, y = 1.4, z = -1.5, yaw = 90 },
	{ key = "RepairPointStarboard", x = 7.0, y = 1.4, z = -1.5, yaw = -90 },
	{ key = "HarpoonPort", x = -8.2, y = 2.0, z = -12.0, yaw = 90 },
	{ key = "HarpoonStarboard", x = 8.2, y = 2.0, z = -12.0, yaw = -90 },
	{ key = "FishingRail", x = 8.2, y = 1.8, z = 9.0, yaw = -90 },
	{ key = "GalleyCooker", x = -5.8, y = 1.8, z = 8.6, yaw = 0 },
	{ key = "NavigationTable", x = 4.8, y = 1.8, z = -14.0, yaw = 0 },
	{ key = "CargoHatch", x = 0, y = 1.6, z = -4.0, yaw = 0 },
	{ key = "Lookout", x = 0, y = 2.0, z = -14.0, yaw = 0 },
}

-- Prop mount specs (same base hull / DeckY-offset convention).
local PROP_SPECS = {
	{ key = "HelmWheel", x = 0, y = 4.25, z = 21.1, yaw = 0 },
	{ key = "HelmPedestal", x = 0, y = 3.2, z = 21.4, yaw = 0 },
	{ key = "ForeMast", x = 0, y = 0.0, z = -10.0, yaw = 0 },
	{ key = "MainMast", x = 0, y = 0.0, z = 6.0, yaw = 0 },
	{ key = "ForeSailWinch", x = 0, y = 0.5, z = -11.4, yaw = 0 },
	{ key = "MainSailWinch", x = 0, y = 0.5, z = 4.8, yaw = 0 },
	{ key = "AnchorWindlass", x = 0, y = 0.6, z = -17.5, yaw = 0 },
	{ key = "AnchorPort", x = -8.2, y = -2.6, z = -20.5, yaw = 90 },
	{ key = "AnchorStarboard", x = 8.2, y = -2.6, z = -20.5, yaw = -90 },
	{ key = "BilgePump", x = -5.5, y = 0.5, z = 2.0, yaw = 0 },
	{ key = "RepairPointPort", x = -7.0, y = 0.4, z = -1.5, yaw = 90 },
	{ key = "RepairPointStarboard", x = 7.0, y = 0.4, z = -1.5, yaw = -90 },
	{ key = "HarpoonPort", x = -8.4, y = 1.8, z = -12.0, yaw = 90 },
	{ key = "HarpoonStarboard", x = 8.4, y = 1.8, z = -12.0, yaw = -90 },
	{ key = "FishingRodPort", x = -8.4, y = 1.4, z = 9.0, yaw = 90 },
	{ key = "FishingRodStarboard", x = 8.4, y = 1.4, z = 9.0, yaw = -90 },
	{ key = "GalleyCooker", x = -5.8, y = 0.8, z = 8.6, yaw = 0 },
	{ key = "CargoHatch", x = 0, y = 0.75, z = -4.0, yaw = 0 },
	{ key = "NavigationTable", x = 4.8, y = 0.6, z = -14.0, yaw = 0 },
	{ key = "Lookout", x = 0, y = 2.0, z = -14.0, yaw = 0 },
	{ key = "SternLanternPort", x = -6.3, y = 4.1, z = 26.6, yaw = 0 },
	{ key = "SternLanternStarboard", x = 6.3, y = 4.1, z = 26.6, yaw = 0 },
	{ key = "Bowsprit", x = 0, y = 2.0, z = -28.5, yaw = 0 },
	{ key = "Figurehead", x = 0, y = 1.0, z = -29.2, yaw = 0 },
	{ key = "Deckhouse", x = 0, y = 1.2, z = 14.0, yaw = 0 },
}

-- Aliases map panel/legacy names onto the canonical station/prop keys. Both
-- repair sides and both launcher sides stay distinct.
local STATION_ALIASES = {
	HelmPanel = "Helm",
	Wheel = "Helm",
	ShipWheel = "Helm",
	Steering = "Helm",
	ForeSail = "ForeSailTrim",
	SailFore = "ForeSailTrim",
	SailTrimFore = "ForeSailTrim",
	MainSail = "MainSailTrim",
	SailMain = "MainSailTrim",
	SailTrimMain = "MainSailTrim",
	SailTrim = "MainSailTrim",
	Anchor = "AnchorWindlass",
	Windlass = "AnchorWindlass",
	Bilge = "BilgePump",
	Pump = "BilgePump",
	RepairPort = "RepairPointPort",
	RepairPointLeft = "RepairPointPort",
	RepairLeft = "RepairPointPort",
	RepairBoxPort = "RepairPointPort",
	RepairStarboard = "RepairPointStarboard",
	RepairPointRight = "RepairPointStarboard",
	RepairRight = "RepairPointStarboard",
	RepairBoxStarboard = "RepairPointStarboard",
	Fishing = "FishingRail",
	FishingRod = "FishingRail",
	Cooker = "GalleyCooker",
	Galley = "GalleyCooker",
	Cook = "GalleyCooker",
	Cargo = "CargoHatch",
	CargoHold = "CargoHatch",
	Hold = "CargoHatch",
	Navigation = "NavigationTable",
	Nav = "NavigationTable",
	NavTable = "NavigationTable",
	Chart = "NavigationTable",
	NavigationChart = "NavigationTable",
	LookoutSeat = "Lookout",
	LookoutPoint = "Lookout",
	CrowNest = "Lookout",
	HarpoonLeft = "HarpoonPort",
	HarpoonRight = "HarpoonStarboard",
}

local PROP_ALIASES = {
	Helm = "HelmWheel",
	HelmPanel = "HelmWheel",
	Wheel = "HelmWheel",
	ShipWheel = "HelmWheel",
	SailWinchFore = "ForeSailWinch",
	SailWinchMain = "MainSailWinch",
	Anchor = "AnchorWindlass",
	Windlass = "AnchorWindlass",
	AnchorLeft = "AnchorPort",
	AnchorRight = "AnchorStarboard",
	Bilge = "BilgePump",
	Pump = "BilgePump",
	RepairPort = "RepairPointPort",
	RepairBoxPort = "RepairPointPort",
	RepairStarboard = "RepairPointStarboard",
	RepairBoxStarboard = "RepairPointStarboard",
	FishingRod = "FishingRodStarboard",
	FishingRail = "FishingRodStarboard",
	Cooker = "GalleyCooker",
	Galley = "GalleyCooker",
	Cargo = "CargoHatch",
	Hold = "CargoHatch",
	Navigation = "NavigationTable",
	NavTable = "NavigationTable",
	LookoutSeat = "Lookout",
	LanternPort = "SternLanternPort",
	LanternStarboard = "SternLanternStarboard",
}

local STATION_ORDER: { string } = {}
local PROP_ORDER: { string } = {}
local stationKeySet: { [string]: boolean } = {}
local propKeySet: { [string]: boolean } = {}
local stationAliasesById: { [string]: { string } } = {}
local propAliasesById: { [string]: { string } } = {}

for _, spec in ipairs(STATION_SPECS) do
	table.insert(STATION_ORDER, spec.key)
	stationKeySet[spec.key] = true
	stationAliasesById[spec.key] = {}
end
for _, spec in ipairs(PROP_SPECS) do
	table.insert(PROP_ORDER, spec.key)
	propKeySet[spec.key] = true
	propAliasesById[spec.key] = {}
end

local function buildLookup(keys: { string }, keySet: { [string]: boolean }, aliases: { [string]: string }): { [string]: string }
	local lookup: { [string]: string } = {}
	for _, key in ipairs(keys) do
		local tok = normalizeToken(key)
		if tok ~= nil then
			lookup[tok] = key
		end
	end
	for alias, target in pairs(aliases) do
		if keySet[target] == true then
			local tok = normalizeToken(alias)
			if tok ~= nil and lookup[tok] == nil then
				lookup[tok] = target
			end
		end
	end
	return lookup
end

local stationLookup = buildLookup(STATION_ORDER, stationKeySet, STATION_ALIASES)
local propLookup = buildLookup(PROP_ORDER, propKeySet, PROP_ALIASES)

for alias, target in pairs(STATION_ALIASES) do
	if stationKeySet[target] == true then
		local list = stationAliasesById[target]
		if list ~= nil then
			table.insert(list, alias)
		end
	end
end
for alias, target in pairs(PROP_ALIASES) do
	if propKeySet[target] == true then
		local list = propAliasesById[target]
		if list ~= nil then
			table.insert(list, alias)
		end
	end
end

-- Freeze the spec lists (shallow; specs are never mutated).
for _, spec in ipairs(STATION_SPECS) do
	table.freeze(spec)
end
for _, spec in ipairs(PROP_SPECS) do
	table.freeze(spec)
end

ShipLayout.StationSpecs = table.freeze(STATION_SPECS)
ShipLayout.PropSpecs = table.freeze(PROP_SPECS)
ShipLayout.StationOrder = table.freeze(STATION_ORDER)
ShipLayout.PropOrder = table.freeze(PROP_ORDER)
ShipLayout.StationAliases = table.freeze(STATION_ALIASES)
ShipLayout.PropAliases = table.freeze(PROP_ALIASES)

-- Helm panel access ------------------------------------------------------------
-- Set of canonical station IDs the helmsman may trigger remotely while seated
-- at HelmSeat on the active ship. Launchers live in HELM_PANEL_WEAPONS and are
-- only allowed when the weapon window is ready.
ShipLayout.HELM_PANEL_ALLOWED = table.freeze({
	Helm = true,
	ForeSailTrim = true,
	MainSailTrim = true,
	AnchorWindlass = true,
	BilgePump = true,
	RepairPointPort = true,
	RepairPointStarboard = true,
	FishingRail = true,
	GalleyCooker = true,
	CargoHatch = true,
	NavigationTable = true,
	Lookout = true,
})

ShipLayout.HELM_PANEL_WEAPONS = table.freeze({
	HarpoonPort = true,
	HarpoonStarboard = true,
})

ShipLayout.HELM_ACCESS_PHASES = table.freeze({
	ActiveVoyage = true,
	MonsterEncounter = true,
	ReturningToTunnel = true,
})

ShipLayout.ACTIVE_VOYAGE_PHASES = table.freeze({
	ActiveVoyage = true,
	MonsterEncounter = true,
})

function ShipLayout.resolveStationId(id: any): string?
	if type(id) ~= "string" then
		return nil
	end
	local tok = normalizeToken(id)
	if tok == nil then
		return nil
	end
	return stationLookup[tok]
end

function ShipLayout.resolvePropId(id: any): string?
	if type(id) ~= "string" then
		return nil
	end
	local tok = normalizeToken(id)
	if tok == nil then
		return nil
	end
	return propLookup[tok]
end

--- Resolve any station/prop mount id (canonical, alias, or full attachment
-- name) to its canonical attachment name ("Station_*" or "Prop_*").
function ShipLayout.resolveMountName(id: any): string?
	if type(id) ~= "string" then
		return nil
	end
	local lower = string.lower(trim(id))
	if string.sub(lower, 1, 8) == "station_" then
		local key = ShipLayout.resolveStationId(id)
		return if key ~= nil then "Station_" .. key else nil
	elseif string.sub(lower, 1, 4) == "prop_" then
		local key = ShipLayout.resolvePropId(id)
		return if key ~= nil then "Prop_" .. key else nil
	end
	local stationKey = ShipLayout.resolveStationId(id)
	if stationKey ~= nil then
		return "Station_" .. stationKey
	end
	local propKey = ShipLayout.resolvePropId(id)
	if propKey ~= nil then
		return "Prop_" .. propKey
	end
	return nil
end

function ShipLayout.getStationAliases(id: any): { string }
	local key = ShipLayout.resolveStationId(id)
	local list = if key ~= nil then stationAliasesById[key] else nil
	if list == nil then
		return {}
	end
	local out = table.create(#list)
	for i, alias in ipairs(list) do
		out[i] = alias
	end
	return out
end

function ShipLayout.getPropAliases(id: any): { string }
	local key = ShipLayout.resolvePropId(id)
	local list = if key ~= nil then propAliasesById[key] else nil
	if list == nil then
		return {}
	end
	local out = table.create(#list)
	for i, alias in ipairs(list) do
		out[i] = alias
	end
	return out
end

function ShipLayout.isHelmVoyagePhase(phase: any): boolean
	return type(phase) == "string" and ShipLayout.HELM_ACCESS_PHASES[phase] == true
end

function ShipLayout.isActiveVoyagePhase(phase: any): boolean
	return type(phase) == "string" and ShipLayout.ACTIVE_VOYAGE_PHASES[phase] == true
end

--- Whether a station may be invoked from the helm panel. `opts.weaponsReady`
-- gates the harpoon launchers.
function ShipLayout.isHelmPanelStation(stationId: any, opts: any?): boolean
	local key = ShipLayout.resolveStationId(stationId)
	if key == nil then
		return false
	end
	if ShipLayout.HELM_PANEL_ALLOWED[key] == true then
		return true
	end
	if type(opts) == "table" and opts.weaponsReady == true and ShipLayout.HELM_PANEL_WEAPONS[key] == true then
		return true
	end
	return false
end

function ShipLayout.isHelmPanelActionAllowed(stationId: any, action: any, opts: any?): boolean
	if type(action) ~= "string" or #action < 1 or #action > 32 then
		return false
	end
	return ShipLayout.isHelmPanelStation(stationId, opts)
end

--- Pure access decision shared by ShipStationService.HandleAction and tests.
-- state = {
--   StationId, Action, Phase, RequiresActiveVoyage,
--   SeatedAtHelm (server-derived), NearStation (server-derived),
--   WeaponsReady, ClientFromHelm (IGNORED)
-- }
-- Returns allowed, reason. ClientFromHelm is never consulted.
function ShipLayout.canUseStation(state: any): (boolean, string?)
	if type(state) ~= "table" then
		return false, "Invalid station request."
	end
	local stationId = ShipLayout.resolveStationId(state.StationId)
	if stationId == nil then
		return false, "Unknown station."
	end
	if state.Action ~= nil then
		if type(state.Action) ~= "string" or #state.Action < 1 or #state.Action > 32 then
			return false, "Unknown action."
		end
	end
	local phase = if type(state.Phase) == "string" then state.Phase else "AwaitingValidatedPlayers"
	if state.RequiresActiveVoyage == true and not ShipLayout.isActiveVoyagePhase(phase) then
		return false, "Not underway."
	end
	if state.NearStation == true then
		return true, "Near station."
	end
	local seated = state.SeatedAtHelm == true
	if seated
		and ShipLayout.isHelmVoyagePhase(phase)
		and ShipLayout.isHelmPanelActionAllowed(stationId, state.Action, { weaponsReady = state.WeaponsReady == true })
	then
		return true, "Helm panel."
	end
	return false, "Too far from station."
end

-- Layout computation -----------------------------------------------------------
function ShipLayout.computeLayout(dims: any?)
	local d = if type(dims) == "table" then dims else {}
	local length = resolveDimension(d.Length, BASE_LENGTH, 1)
	local beam = resolveDimension(d.Beam, BASE_BEAM, 1)
	local height = resolveDimension(d.Height, BASE_HEIGHT, 1)
	local deckY = resolveDimension(d.DeckY, DEFAULT_DECK_Y)
	local xScale = math.clamp(beam / BASE_BEAM, 0.7, 1.4)
	local zScale = math.clamp(length / BASE_LENGTH, 0.8, 1.4)
	local maxX = beam * 0.44
	local maxZ = length * 0.44

	local function buildEntry(spec: any, kind: string): any
		local x = math.clamp(spec.x * xScale, -maxX, maxX)
		local z = math.clamp(spec.z * zScale, -maxZ, maxZ)
		local y = deckY + (spec.y or 0)
		local position = Vector3.new(x, y, z)
		local yaw = spec.yaw or 0
		local cframe = CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0)
		local prefix = if kind == "Station" then "Station_" else "Prop_"
		local name = prefix .. spec.key
		return {
			key = spec.key,
			id = spec.key,
			kind = kind,
			name = name,
			position = position,
			cframe = cframe,
			yawDegrees = yaw,
			x = x,
			y = y,
			z = z,
			baseX = spec.x,
			baseY = spec.y or 0,
			baseZ = spec.z,
		}
	end

	local stations = {}
	local props = {}
	local byName = {}
	local positions = {}
	local cframes = {}
	local stationPositions = {}
	local propPositions = {}
	local stationNames = {}
	local propNames = {}

	for _, spec in ipairs(STATION_SPECS) do
		local entry = buildEntry(spec, "Station")
		stations[spec.key] = entry
		byName[entry.name] = entry
		positions[entry.name] = entry.position
		cframes[entry.name] = entry.cframe
		stationPositions[spec.key] = entry.position
		table.insert(stationNames, entry.name)
	end
	for _, spec in ipairs(PROP_SPECS) do
		local entry = buildEntry(spec, "Prop")
		props[spec.key] = entry
		byName[entry.name] = entry
		positions[entry.name] = entry.position
		cframes[entry.name] = entry.cframe
		propPositions[spec.key] = entry.position
		table.insert(propNames, entry.name)
	end

	return {
		dims = {
			Length = length,
			Beam = beam,
			Height = height,
			DeckY = deckY,
		},
		deckY = deckY,
		stationOrder = STATION_ORDER,
		propOrder = PROP_ORDER,
		stationNames = stationNames,
		propNames = propNames,
		stations = stations,
		props = props,
		byName = byName,
		positions = positions,
		cframes = cframes,
		stationPositions = stationPositions,
		propPositions = propPositions,
	}
end

function ShipLayout.getStation(id: any, dims: any?): any?
	local key = ShipLayout.resolveStationId(id)
	if key == nil then
		return nil
	end
	return ShipLayout.computeLayout(dims).stations[key]
end

function ShipLayout.getProp(id: any, dims: any?): any?
	local key = ShipLayout.resolvePropId(id)
	if key == nil then
		return nil
	end
	return ShipLayout.computeLayout(dims).props[key]
end

function ShipLayout.getMount(id: any, dims: any?): any?
	local name = ShipLayout.resolveMountName(id)
	if name == nil then
		return nil
	end
	return ShipLayout.computeLayout(dims).byName[name]
end

function ShipLayout.getStationPosition(id: any, dims: any?): Vector3?
	local entry = ShipLayout.getStation(id, dims)
	return if entry ~= nil then entry.position else nil
end

function ShipLayout.getPropPosition(id: any, dims: any?): Vector3?
	local entry = ShipLayout.getProp(id, dims)
	return if entry ~= nil then entry.position else nil
end

return table.freeze(ShipLayout)
