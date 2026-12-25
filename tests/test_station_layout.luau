-- Pure Lune validation for the ShipLayout station/prop mount manifest and
-- server-derived helm-panel access rules.
-- Run: lune run tests/test_station_layout.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Color3 = roblox.Color3
Instance = roblox.Instance
game = { GetService = function(_, _name) return {} end }

local ShipLayout = require("../src/gameplay_shared/ShipLayout")
local StationCatalog = require("../src/gameplay_shared/StationCatalog")
local ShipAssemblySetup = require("../src/ship/ShipAssemblySetup")
local ShipStationService = require("../src/gameplay_server/ShipStationService")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end
local function finiteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function finiteVec(v)
	return v ~= nil and finiteNumber(v.X) and finiteNumber(v.Y) and finiteNumber(v.Z)
end
local function finiteCFrame(cf)
	if cf == nil then
		return false
	end
	local ok, pos = pcall(function()
		return cf.Position
	end)
	if not ok or not finiteVec(pos) then
		return false
	end
	local okLook, look = pcall(function()
		return cf.LookVector
	end)
	return okLook and finiteVec(look)
end

-- Defaults parity --------------------------------------------------------------
check(ShipLayout.DEFAULT_DIMS.Length == 56 and ShipLayout.DEFAULT_DIMS.Beam == 18, "ShipLayout default hull is 56x18")
check(ShipLayout.DEFAULT_DIMS.DeckY == 3.0, "ShipLayout default DeckY is 3.0")
check(ShipLayout.DEFAULT_DIMS.Length == ShipAssemblySetup.DEFAULT_DIMS.Length, "default Length matches ShipAssemblySetup")
check(ShipLayout.DEFAULT_DIMS.Beam == ShipAssemblySetup.DEFAULT_DIMS.Beam, "default Beam matches ShipAssemblySetup")
check(ShipLayout.DEFAULT_DIMS.Height == ShipAssemblySetup.DEFAULT_DIMS.Height, "default Height matches ShipAssemblySetup")
check(ShipLayout.DEFAULT_DIMS.DeckY == ShipAssemblySetup.DEFAULT_DIMS.DeckY, "default DeckY matches ShipAssemblySetup")

-- Layout sanity ----------------------------------------------------------------
local layout = ShipLayout.computeLayout()
check(layout ~= nil and layout.dims ~= nil, "computeLayout returns a layout table")
check(near(layout.deckY, 3.0), "layout deckY is 3.0")
check(#ShipLayout.StationOrder >= #StationCatalog.Order, "layout covers at least every catalog station")
check(#ShipLayout.PropOrder >= 15, "layout defines prop mounts")

local orderMatches = true
for i, id in ipairs(StationCatalog.Order) do
	if ShipLayout.StationOrder[i] ~= id then
		orderMatches = false
		check(false, "station order mismatch at " .. tostring(i) .. ": " .. tostring(id))
	end
end
check(orderMatches, "StationOrder mirrors StationCatalog.Order")

local seenNames = {}
local allFinite = true
for _, name in ipairs(layout.stationNames) do
	local pos = layout.positions[name]
	local cf = layout.cframes[name]
	if not finiteVec(pos) or not finiteCFrame(cf) or seenNames[name] then
		allFinite = false
		check(false, "invalid station mount " .. tostring(name))
	end
	seenNames[name] = true
end
for _, name in ipairs(layout.propNames) do
	local pos = layout.positions[name]
	local cf = layout.cframes[name]
	if not finiteVec(pos) or not finiteCFrame(cf) or seenNames[name] then
		allFinite = false
		check(false, "invalid prop mount " .. tostring(name))
	end
	seenNames[name] = true
end
check(allFinite, "all station/prop positions and CFrames are finite and unique")

-- Every catalog station has a LayoutKey resolving to a computed station mount.
for _, id in ipairs(StationCatalog.Order) do
	local spec = StationCatalog.Stations[id]
	check(spec ~= nil and spec.LayoutKey ~= nil, "catalog station has LayoutKey: " .. id)
	if spec ~= nil and spec.LayoutKey ~= nil then
		check(StationCatalog.LayoutKeys[id] == spec.LayoutKey, "LayoutKeys map matches station field: " .. id)
		check(layout.stations[spec.LayoutKey] ~= nil, "computed layout has station for LayoutKey: " .. id)
		check(layout.positions["Station_" .. spec.LayoutKey] ~= nil, "attachment position exists: Station_" .. spec.LayoutKey)
	end
end

-- Mount geometry ordering for the 56x18 brigantine.
local helm = layout.stations.Helm
local fore = layout.stations.ForeSailTrim
local main = layout.stations.MainSailTrim
local anchor = layout.stations.AnchorWindlass
local bilge = layout.stations.BilgePump
local repairPort = layout.stations.RepairPointPort
local repairStarboard = layout.stations.RepairPointStarboard
local harpoonPort = layout.stations.HarpoonPort
local harpoonStarboard = layout.stations.HarpoonStarboard
local fishing = layout.stations.FishingRail
local cargo = layout.stations.CargoHatch
local nav = layout.stations.NavigationTable
local cooker = layout.stations.GalleyCooker

check(helm.position.Z > 0 and helm.position.Y > layout.deckY, "Helm sits aft and above the deck")
check(fore.position.Z < helm.position.Z, "Fore sail trim is forward of the helm")
check(main.position.Z < helm.position.Z, "Main sail trim is forward of the helm")
check(anchor.position.Z < cargo.position.Z, "Anchor windlass is forward of the cargo hatch")
check(cooker ~= nil and cargo.position.Z < cooker.position.Z, "Cargo hatch is aft of the galley cooker")
check(nav.position.Z < cargo.position.Z, "Navigation table is forward of the cargo hatch")
check(fore.position.Z < main.position.Z, "Fore mast station is forward of the main mast station")
check(repairPort.position.X < 0 and repairStarboard.position.X > 0, "Repair points sit on port/starboard sides")
check(harpoonPort.position.X < 0 and harpoonStarboard.position.X > 0, "Harpoon mounts sit on port/starboard sides")
check(fishing.position.X > 0, "Fishing rail is on the starboard side")
check(bilge.position.X < 0, "Bilge pump is on the port side")
check(repairPort.position.X < bilge.position.X, "Port repair point is outboard of the bilge pump")
check(math.abs(helm.position.X) < 1e-6 and math.abs(anchor.position.X) < 1e-6, "Helm and windlass are on the centerline")
check(math.abs(fore.position.Z - (-9.5)) < 1e-6, "Fore sail trim keeps its authored Z")

-- Prop mounts near their stations.
local wheelProp = layout.props.HelmWheel
check(wheelProp ~= nil and wheelProp.position.Z > 20, "Helm wheel prop is at the stern castle")
check(layout.props.MainMast ~= nil and near(layout.props.MainMast.position.Z, 6.0), "Main mast prop mount at z=6")
check(layout.props.ForeMast ~= nil and near(layout.props.ForeMast.position.Z, -10.0), "Fore mast prop mount at z=-10")
check(layout.props.AnchorPort ~= nil and layout.props.AnchorPort.position.X < 0, "Port anchor prop is port side")
check(layout.props.AnchorStarboard ~= nil and layout.props.AnchorStarboard.position.X > 0, "Starboard anchor prop is starboard side")

-- DeckY drives every mount Y; scaling follows hull dims.
local shifted = ShipLayout.computeLayout({ DeckY = -2.0 })
check(near(shifted.stations.Helm.position.Y, helm.position.Y - 5.0), "DeckY shifts Helm Y by exactly 5")
check(near(shifted.stations.CargoHatch.position.Y, cargo.position.Y - 5.0), "DeckY shifts CargoHatch Y by exactly 5")
check(near(shifted.props.HelmWheel.position.Y, wheelProp.position.Y - 5.0), "DeckY shifts prop mounts too")
local scaled = ShipLayout.computeLayout({ Length = 70, Beam = 20, DeckY = 4.0 })
check(finiteVec(scaled.stations.Helm.position), "scaled layout finite")
check(math.abs(scaled.stations.Helm.position.Z) > math.abs(helm.position.Z), "longer hull stretches Z")
check(math.abs(scaled.stations.RepairPointPort.position.X) > math.abs(repairPort.position.X), "wider hull stretches X")
check(near(scaled.stations.Helm.position.Y - 4.0, helm.position.Y - 3.0), "Y offset above DeckY is hull-independent")
local nanLayout = ShipLayout.computeLayout({ Length = 0 / 0, Beam = math.huge, DeckY = 0 / 0 })
check(finiteVec(nanLayout.stations.Helm.position), "NaN dims fall back to finite defaults")

-- Alias resolution -------------------------------------------------------------
check(ShipLayout.resolveStationId("RepairPointPort") == "RepairPointPort", "canonical RepairPointPort resolves")
check(ShipLayout.resolveStationId("Station_RepairPointPort") == "RepairPointPort", "Station_ prefixed id resolves")
check(ShipLayout.resolveStationId("RepairPort") == "RepairPointPort", "alias RepairPort resolves to port")
check(ShipLayout.resolveStationId("RepairStarboard") == "RepairPointStarboard", "alias RepairStarboard resolves to starboard")
check(ShipLayout.resolveStationId("RepairPointPort") ~= ShipLayout.resolveStationId("RepairPointStarboard"), "repair sides stay distinct")
check(ShipLayout.resolveStationId("Anchor") == "AnchorWindlass", "anchor alias")
check(ShipLayout.resolveStationId("Bilge") == "BilgePump", "bilge alias")
check(ShipLayout.resolveStationId("Fishing") == "FishingRail", "fishing alias")
check(ShipLayout.resolveStationId("Cooker") == "GalleyCooker", "cooker alias")
check(ShipLayout.resolveStationId("Cargo") == "CargoHatch", "cargo alias")
check(ShipLayout.resolveStationId("Navigation") == "NavigationTable", "navigation alias")
check(ShipLayout.resolveStationId("HelmPanel") == "Helm", "helm panel alias")
check(ShipLayout.resolveStationId("LookoutSeat") == "Lookout", "lookout alias")
check(ShipLayout.resolveStationId("NotAStation") == nil, "unknown station id rejected")
check(ShipLayout.resolvePropId("Prop_RepairPort") == "RepairPointPort", "prop alias resolves")
check(ShipLayout.resolvePropId("Prop_HelmWheel") == "HelmWheel", "prop canonical resolves")
check(ShipLayout.resolveMountName("HelmWheel") == "Prop_HelmWheel", "unprefixed prop resolves to Prop_ mount")
check(ShipLayout.resolveMountName("Station_Anchor") == "Station_AnchorWindlass", "prefixed station alias resolves")
check(ShipLayout.getStationPosition("Helm") == helm.position, "getStationPosition matches layout")
check(ShipLayout.getPropPosition("Prop_HelmWheel") == wheelProp.position, "getPropPosition matches layout")

-- Helm panel allowlist ---------------------------------------------------------
local allowedStations = {
	"Helm",
	"ForeSailTrim",
	"MainSailTrim",
	"AnchorWindlass",
	"BilgePump",
	"RepairPointPort",
	"RepairPointStarboard",
	"FishingRail",
	"GalleyCooker",
	"CargoHatch",
	"NavigationTable",
	"Lookout",
}
for _, id in ipairs(allowedStations) do
	check(ShipLayout.HELM_PANEL_ALLOWED[id] == true, "HELM_PANEL_ALLOWED contains " .. id)
	check(ShipLayout.isHelmPanelStation(id) == true, "isHelmPanelStation true for " .. id)
	check(ShipLayout.isHelmPanelActionAllowed(id, "Use") == true, "isHelmPanelActionAllowed true for " .. id)
end
check(ShipLayout.HELM_PANEL_ALLOWED.HarpoonPort ~= true, "HarpoonPort excluded from default allowlist")
check(ShipLayout.HELM_PANEL_ALLOWED.HarpoonStarboard ~= true, "HarpoonStarboard excluded from default allowlist")
check(ShipLayout.isHelmPanelStation("HarpoonPort") == false, "launcher denied without weapon window")
check(ShipLayout.isHelmPanelStation("HarpoonStarboard") == false, "starboard launcher denied without weapon window")
check(ShipLayout.isHelmPanelStation("HarpoonPort", { weaponsReady = true }) == true, "port launcher allowed when weapons ready")
check(ShipLayout.isHelmPanelStation("HarpoonStarboard", { weaponsReady = true }) == true, "starboard launcher allowed when weapons ready")
check(ShipLayout.isHelmPanelStation("Anchor") == true, "alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("RepairPort") == true, "repair port alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("RepairStarboard") == true, "repair starboard alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("Cooker") == true, "cooker alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("Cargo") == true, "cargo alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("Navigation") == true, "navigation alias in allowlist accepted")
check(ShipLayout.isHelmPanelStation("Fishing") == true, "fishing alias in allowlist accepted")
check(ShipLayout.isHelmPanelActionAllowed("AnchorWindlass", "") == false, "empty action rejected")
check(ShipLayout.isHelmPanelActionAllowed("AnchorWindlass", "Toggle") == true, "non-empty action accepted")

-- Pure access decisions: helm panel vs proximity vs non-helm denial.
local function access(overrides)
	local state = {
		StationId = "AnchorWindlass",
		Action = "Toggle",
		Phase = "ActiveVoyage",
		RequiresActiveVoyage = true,
		SeatedAtHelm = false,
		NearStation = false,
		WeaponsReady = false,
	}
	for k, v in pairs(overrides or {}) do
		state[k] = v
	end
	return ShipLayout.canUseStation(state)
end

local ok, reason = access({ SeatedAtHelm = true })
check(ok == true and reason == "Helm panel.", "seated at helm can use allowlisted station without proximity")
ok, reason = access({ SeatedAtHelm = false, NearStation = false })
check(ok == false and reason == "Too far from station.", "non-helm denied when not near station")
ok, reason = access({ SeatedAtHelm = false, NearStation = true })
check(ok == true, "non-helm allowed when physically near")
ok, reason = access({ SeatedAtHelm = false, NearStation = false, ClientFromHelm = true })
check(ok == false, "client fromHelm=true cannot bypass proximity")
ok, reason = access({ SeatedAtHelm = true, StationId = "HarpoonPort", WeaponsReady = false })
check(ok == false, "seated helm cannot fire launcher without weapon window")
ok, reason = access({ SeatedAtHelm = true, StationId = "HarpoonPort", WeaponsReady = true })
check(ok == true, "seated helm can fire launcher when weapons ready")
ok, reason = access({ SeatedAtHelm = false, NearStation = true, StationId = "HarpoonPort", WeaponsReady = false, Phase = "Debrief" })
check(ok == false and reason == "Not underway.", "Debrief blocks harpoon regardless of proximity")
ok, reason = access({ SeatedAtHelm = false, NearStation = true, StationId = "HarpoonPort", WeaponsReady = false })
check(ok == true, "physical launcher access works without helm/weapon window")
ok, reason = access({ SeatedAtHelm = true, Phase = "Debrief" })
check(ok == false, "Debrief does not allow helm panel access")
ok, reason = access({ SeatedAtHelm = true, Phase = "AwaitingValidatedPlayers" })
check(ok == false, "awaiting phase denies helm panel access")
ok, reason = access({ SeatedAtHelm = true, Phase = "MonsterEncounter" })
check(ok == true, "MonsterEncounter allows helm panel access")
ok, reason = access({ SeatedAtHelm = true, Phase = "ReturningToTunnel", StationId = "Helm", RequiresActiveVoyage = false })
check(ok == true, "ReturningToTunnel allows helm panel access for non-voyage stations")
ok, reason = access({ SeatedAtHelm = true, Phase = "ReturningToTunnel" })
check(ok == false and reason == "Not underway.", "ReturningToTunnel still gates active-voyage stations")
ok, reason = access({ SeatedAtHelm = false, NearStation = true, Phase = "Debrief" })
check(ok == false and reason == "Not underway.", "active-voyage station denied in Debrief even when near")
ok, reason = access({ StationId = "Helm", RequiresActiveVoyage = false, SeatedAtHelm = false, NearStation = true, Phase = "Debrief" })
check(ok == true and reason == "Near station.", "non-voyage station still usable near in Debrief")
ok, reason = access({ StationId = "Helm", RequiresActiveVoyage = false, SeatedAtHelm = true, Phase = "Debrief" })
check(ok == false, "seated helm in Debrief denied when not near")
ok, reason = access({ StationId = "Bogus", SeatedAtHelm = true })
check(ok == false and reason == "Unknown station.", "unknown station rejected")
ok, reason = access({ Action = "", SeatedAtHelm = true })
check(ok == false, "empty action rejected by access check")
ok, reason = ShipLayout.canUseStation(nil)
check(ok == false, "nil state rejected")
check(ShipLayout.isHelmVoyagePhase("ActiveVoyage") and ShipLayout.isHelmVoyagePhase("MonsterEncounter") and ShipLayout.isHelmVoyagePhase("ReturningToTunnel"), "helm phases accepted")
check(not ShipLayout.isHelmVoyagePhase("AwaitingValidatedPlayers") and not ShipLayout.isHelmVoyagePhase("Departing") and not ShipLayout.isHelmVoyagePhase("Debrief"), "non-helm phases rejected")
check(ShipLayout.isActiveVoyagePhase("ActiveVoyage") and ShipLayout.isActiveVoyagePhase("MonsterEncounter"), "active voyage phases accepted")
check(not ShipLayout.isActiveVoyagePhase("ReturningToTunnel") and not ShipLayout.isActiveVoyagePhase("Departing"), "non-active phases rejected")

-- ShipStationService static helpers mirror the shared rules and load in Lune.
check(ShipStationService.resolveStationId("Anchor") == "AnchorWindlass", "service resolves station aliases")
check(ShipStationService.isHelmPanelStation("BilgePump") == true, "service helm allowlist")
check(ShipStationService.isHelmPanelStation("HarpoonPort") == false, "service helm allowlist excludes launchers")
check(ShipStationService.isHelmPanelStation("HarpoonPort", true) == true, "service helm allowlist launchers when ready")
local svcOk, svcReason = ShipStationService.resolveStationAccess({
	StationId = "AnchorWindlass",
	Action = "Toggle",
	Phase = "ActiveVoyage",
	RequiresActiveVoyage = true,
	SeatedAtHelm = false,
	NearStation = false,
	ClientFromHelm = true,
})
check(svcOk == false and svcReason == "Too far from station.", "non-helm denial through service helper")
svcOk = ShipStationService.resolveStationAccess({
	StationId = "Anchor",
	Action = "Toggle",
	Phase = "ActiveVoyage",
	RequiresActiveVoyage = true,
	SeatedAtHelm = true,
	NearStation = false,
})
check(svcOk == true, "seated helm alias access through service helper")

-- ShipAssemblySetup layout attachment installation ------------------------------
local testRoot = Instance.new("Part")
testRoot.Name = "ShipRoot"
testRoot.CFrame = CFrame.new(0, 0, 0)
local testModel = Instance.new("Model")
testModel.Name = "ExistingShip"
testRoot.Parent = testModel
local testVisual = Instance.new("Model")
testVisual.Name = "Visual"
testVisual.Parent = testModel

local installed = ShipAssemblySetup.installLayoutAttachments(testRoot, testModel, testVisual, ShipAssemblySetup.DEFAULT_DIMS)
check(installed ~= nil and installed.stations ~= nil, "installLayoutAttachments returns layout")
local helmAttachment = testRoot:FindFirstChild("Station_Helm")
check(helmAttachment ~= nil and helmAttachment:IsA("Attachment"), "root Attachment Station_Helm created")
check(helmAttachment ~= nil and helmAttachment:GetAttribute("LayoutKey") == "Helm", "root Attachment carries LayoutKey")
check(helmAttachment ~= nil and helmAttachment:GetAttribute("LayoutKind") == "Station", "root Attachment carries LayoutKind")
check(helmAttachment ~= nil and helmAttachment:GetAttribute("LayoutSource") == "layout", "runtime root Attachment source is layout")
if helmAttachment ~= nil then
	check(near(helmAttachment.CFrame.Position.Y, helm.position.Y, 1e-3), "root Attachment Y matches ShipLayout Helm Y")
	check(near(helmAttachment.CFrame.Position.Z, helm.position.Z, 1e-3), "root Attachment Z matches ShipLayout Helm Z")
end
check(testRoot:FindFirstChild("Prop_HelmWheel") ~= nil, "root Attachment Prop_HelmWheel created")
check(installed.positions["Station_Helm"] == installed.stations.Helm.position, "installed positions table mirrors layout")
check(installed.attachments["Station_Helm"] == helmAttachment, "installed attachments table exposes Attachment")
local missingAttachments = {}
for _, id in ipairs(StationCatalog.Order) do
	local key = StationCatalog.LayoutKeys[id]
	local att = testRoot:FindFirstChild("Station_" .. key)
	if att == nil or not att:IsA("Attachment") then
		table.insert(missingAttachments, id)
	end
end
check(#missingAttachments == 0, "every catalog station has a root Attachment Station_<LayoutKey>")

-- Authored imported markers override computed positions.
local hullPart = Instance.new("Part")
hullPart.Name = "Hull"
hullPart.CFrame = CFrame.new(0, 0, 0)
hullPart.Parent = testVisual
local authored = Instance.new("Attachment")
authored.Name = "Station_CargoHatch"
authored.CFrame = CFrame.new(1.5, 5.5, -3.0)
authored.Parent = hullPart
local installed2 = ShipAssemblySetup.installLayoutAttachments(testRoot, testModel, testVisual, ShipAssemblySetup.DEFAULT_DIMS)
check(installed2.stations.CargoHatch.source == "imported", "authored Station_ attachment overrides layout position")
check(finiteVec(installed2.stations.CargoHatch.position), "imported station position finite")
check(near(installed2.stations.CargoHatch.position.X, 1.5, 1e-3), "imported station keeps authored X")
check(near(installed2.stations.CargoHatch.position.Z, -3.0, 1e-3), "imported station keeps authored Z")
local updatedRoot = testRoot:FindFirstChild("Station_CargoHatch")
check(updatedRoot ~= nil and updatedRoot:IsA("Attachment"), "root station attachment exists after imported override")
if updatedRoot ~= nil then
	check(near(updatedRoot.CFrame.Position.Y, 5.5, 1e-3), "root station attachment updated to imported Y")
end

-- Direct model markers captured before alignment/reparent, including aliases.
local sourceModel = Instance.new("Model")
sourceModel.Name = "ShipVisualModel"
local sourcePart = Instance.new("Part")
sourcePart.Name = "Hull"
sourcePart.CFrame = CFrame.new(0, 0, 0)
sourcePart.Parent = sourceModel
local directMarker = Instance.new("Attachment")
directMarker.Name = "Station_RepairPort"
directMarker.CFrame = CFrame.new(-6.0, 5.0, -2.0)
directMarker.Parent = sourceModel
local overrides = ShipAssemblySetup.captureImportedMounts(sourceModel, CFrame.new(), CFrame.new(), CFrame.new())
local captured = overrides["Station_RepairPointPort"]
check(captured ~= nil and finiteCFrame(captured), "captureImportedMounts resolves alias marker to canonical name")
check(captured ~= nil and near(captured.Position.X, -6.0, 1e-3), "captured marker keeps authored X")
check(captured ~= nil and near(captured.Position.Z, -2.0, 1e-3), "captured marker keeps authored Z")
local freshRoot = Instance.new("Part")
freshRoot.Name = "ShipRoot"
freshRoot.CFrame = CFrame.new(0, 0, 0)
local freshModel = Instance.new("Model")
freshModel.Name = "ExistingShip"
freshRoot.Parent = freshModel
local freshVisual = Instance.new("Model")
freshVisual.Name = "Visual"
freshVisual.Parent = freshModel
local installed3 = ShipAssemblySetup.installLayoutAttachments(freshRoot, freshModel, freshVisual, ShipAssemblySetup.DEFAULT_DIMS, overrides)
check(installed3.stations.RepairPointPort.source == "imported", "captured imported marker used by installer")
check(near(installed3.stations.RepairPointPort.position.X, -6.0, 1e-3), "captured imported marker position applied")
local freshAtt = freshRoot:FindFirstChild("Station_RepairPointPort")
check(freshAtt ~= nil and freshAtt:IsA("Attachment"), "canonical root Attachment created from alias marker")
if freshAtt ~= nil then
	check(near(freshAtt.CFrame.Position.X, -6.0, 1e-3), "root Attachment matches imported alias marker")
end

print(string.format("test_station_layout: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d station layout checks failed", failed))
end
