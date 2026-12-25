--!nonstrict
--[[
EnvironmentAssetCatalog - pure registry of Rev2 surface / wildlife / wreck /
landmark / ship-prop / monster keys for TEMPEST TIDE.

Contract (Rev2 master sections 19 + 40:
  * One logical key per authored asset; templatePath lives under
    ReplicatedStorage.TempestTideAssets.<CategoryFolder>.<LogicalKey>
      Surface   -> TempestTideAssets.Surface
      Wrecks    -> TempestTideAssets.Wrecks
      Wildlife  -> TempestTideAssets.Wildlife
      SeaStacks -> TempestTideAssets.Landmarks
      ShipProps -> TempestTideAssets.ShipProps
      Monsters  -> TempestTideAssets.Monsters
  * New assetIds are ALWAYS nil until a real upload is recorded. Never
    fabricate an ID here (or anywhere else). Existing Studio templates listed
    under category "Existing" carry the real IDs recorded in
    records/asset_ids/*.json.
  * required=true keys: Surface_CargoRaft_A, Surface_DistressLifeboat_A,
    Surface_CargoCrate_A, Surface_Barrel_A, Bird_Gull_A, SeaStack_Arch_A,
    Ship_Cooker_A, Ship_Anchor_A, Ship_RepairBox_A. Everything else is
    optional.

Public API (pure; no Roblox services or datatypes at require time):
  EnvironmentAssetCatalog.Categories / Entries / Order / Aliases
  resolveKey(name) -> canonicalKey | nil       (alias + case-insensitive)
  get(name) -> entry | nil                     (virtual entries included)
  isTemplateKey(name) -> boolean
  isRequired(name) -> boolean
  getKeysByCategory(category) -> { key... }
  getRequiredKeys() -> { key... }
  getKeysWithFallback() -> { key... }
  resolveTemplate(root, name) -> Instance | nil (or nil for virtual/missing)
  getTemplatePath(name) -> string | nil
  validateTemplate(instance, opts?) -> { ok, status, reason, ... }
  applyDecorativeFlags(instance) -> partCount   (clone normalisation helper)
  publishReadiness(root, target, opts?) -> summary
      writes AssetReady_<key> / AssetStatus_<key> attributes on target.

validateTemplate statuses:
  "missing"         instance is nil
  "no_parts"        no BasePart found in the instance / descendants
  "invisible"       BaseParts exist but every one is effectively invisible
                    (Transparency >= 0.999) or has a non-finite / zero size
  "invalid_size"    a BasePart Size is non-finite or non-positive
  "not_decorative"  decorative flags missing AND opts.requireDecorative=true
  "needs_normalize" visible BasePart exists; decorative flags still need
                    applyDecorativeFlags() on the clone (ok stays true)
  "ready"           visible BasePart + all decorative flags already set
  ok is true for "ready" and "needs_normalize" (a clone is usable after
  normalisation), false otherwise.
]]

local EnvironmentAssetCatalog = {}

EnvironmentAssetCatalog.TemplateRootName = "TempestTideAssets"
EnvironmentAssetCatalog.TemplateRootPath = "ReplicatedStorage.TempestTideAssets"
EnvironmentAssetCatalog.DefaultTemplatesPath = "ReplicatedStorage"

EnvironmentAssetCatalog.Categories = {
	Surface = {
		folder = "Surface",
		rootPath = "ReplicatedStorage.TempestTideAssets.Surface",
		label = "Surface salvage, rafts, buoys and drift props",
	},
	Wrecks = {
		folder = "Wrecks",
		rootPath = "ReplicatedStorage.TempestTideAssets.Wrecks",
		label = "Distant broken hulls and wreck debris",
	},
	Wildlife = {
		folder = "Wildlife",
		rootPath = "ReplicatedStorage.TempestTideAssets.Wildlife",
		label = "Birds, whale and distant schooner silhouette",
	},
	SeaStacks = {
		folder = "Landmarks",
		rootPath = "ReplicatedStorage.TempestTideAssets.Landmarks",
		label = "Sea stacks and offshore rock landmarks",
	},
	ShipProps = {
		folder = "ShipProps",
		rootPath = "ReplicatedStorage.TempestTideAssets.ShipProps",
		label = "Deck clutter, ship equipment and supplied user models",
	},
	Monsters = {
		folder = "Monsters",
		rootPath = "ReplicatedStorage.TempestTideAssets.Monsters",
		label = "Monster hero templates",
	},
	Existing = {
		folder = nil,
		rootPath = "ReplicatedStorage",
		label = "Existing verified Studio templates (not re-uploaded)",
	},
}

local Entries = {}
local Order = {}
local ByCategory = {}

local function add(key, category, required, extra)
	assert(type(key) == "string" and key ~= "", "catalog key required")
	local cat = EnvironmentAssetCatalog.Categories[category]
	assert(cat ~= nil, "unknown catalog category " .. tostring(category))
	assert(Entries[key] == nil, "duplicate catalog key " .. tostring(key))
	extra = extra or {}
	local entry = {
		key = key,
		logicalKey = key,
		category = category,
		folder = cat.folder,
		required = required == true,
		fallbackAllowed = extra.fallbackAllowed == true,
		virtual = extra.virtual == true,
		existing = category == "Existing",
		assetId = extra.assetId, -- number | nil; nil until a real upload is recorded
		meshId = extra.meshId,
		sourceAssetId = extra.sourceAssetId,
		status = extra.status or (if category == "Existing" then "existing" else "pending_upload"),
		displayName = extra.displayName or key,
		source = extra.source,
		note = extra.note,
		templatePath = nil,
	}
	if entry.virtual then
		entry.templatePath = nil
		entry.status = "runtime_composed"
	elseif category == "Existing" then
		entry.templatePath = extra.templatePath or (cat.rootPath .. "." .. key)
	else
		entry.templatePath = cat.rootPath .. "." .. key
	end
	Entries[key] = entry
	Order[#Order + 1] = key
	local list = ByCategory[category]
	if list == nil then
		list = {}
		ByCategory[category] = list
	end
	list[#list + 1] = key
end

-- Surface salvage / drift props (folder: Surface) ---------------------------
add("Surface_CargoRaft_A", "Surface", true, {
	displayName = "Cargo Raft",
	source = "Rev2 master section 19 (surface salvage)",
	note = "Primary floating cargo event piece; alias FloatingCargo.",
})
add("Surface_CargoCrate_A", "Surface", true, {
	displayName = "Cargo Crate",
	source = "Rev2 master section 19 (surface salvage)",
})
add("Surface_Barrel_A", "Surface", true, {
	displayName = "Floating Barrel",
	source = "Rev2 master section 19 (surface salvage)",
})
add("Surface_DriftTimber_A", "Surface", false, {
	displayName = "Drift Timber",
	source = "Rev2 master section 19 (surface salvage)",
	note = "Awaiting user-authored Surface_DriftTimber_A template; skipped when absent (no procedural substitute).",
})
add("Surface_RopeNetBundle_A", "Surface", false, {
	displayName = "Rope Net Bundle",
	source = "Rev2 master section 19 (surface salvage)",
})
add("Surface_FishingBuoy_A", "Surface", false, {
	displayName = "Fishing Buoy",
	source = "Rev2 master section 19 (surface salvage)",
})
add("Surface_BellBuoy_A", "Surface", false, {
	displayName = "Bell Buoy",
	source = "Rev2 master section 19 (surface salvage)",
})
add("Surface_DistressLifeboat_A", "Surface", true, {
	displayName = "Distress Lifeboat",
	source = "Rev2 master section 19 (surface salvage)",
	note = "Distress light event piece; alias DistressLight.",
})

-- Wrecks (folder: Wrecks) ---------------------------------------------------
add("Wreck_Brigantine_HalfSunk_A", "Wrecks", false, {
	displayName = "Half-Sunk Brigantine Wreck",
	source = "Rev2 master section 40 (wrecks)",
})
add("Wreck_Schooner_Broken_A", "Wrecks", false, {
	displayName = "Broken Schooner Wreck",
	source = "Rev2 master section 40 (wrecks)",
})
add("Wreck_HullSection_A", "Wrecks", false, {
	displayName = "Wreck Hull Section",
	source = "Rev2 master section 40 (wrecks)",
})
add("Wreck_MastDebris_A", "Wrecks", false, {
	displayName = "Wreck Mast Debris",
	source = "Rev2 master section 40 (wrecks)",
})
add("Ship_Hull_A", "Existing", false, {
	displayName = "Wreck Hull A (supplied user model)",
	templatePath = "ReplicatedStorage.TempestTideAssets.Wrecks.Ship_Hull_A",
	assetId = 98958693425745,
	meshId = 88524084115312,
	source = "hull.zip -> assets/models/shipprops/Ship_Hull_A.glb; records/asset_ids/_asset_ids_ship_props.json",
	note = "Real uploaded hull template used for Broken Fleet wreck visuals; active gameplay hull remains WoodenShip_A.",
})

-- Birds / wildlife (folder: Wildlife) ---------------------------------------
add("Bird_Gull_A", "Wildlife", true, {
	displayName = "Herring Gull",
	source = "Rev2 master section 19 (birds/wildlife)",
	note = "Awaiting user-authored Bird_Gull_A template; skipped when absent (no procedural substitute).",
})
add("Bird_Gannet_A", "Wildlife", false, {
	displayName = "Gannet",
	source = "Rev2 master section 19 (birds/wildlife)",
	note = "Awaiting user-authored Bird_Gannet_A template; skipped when absent (no procedural substitute).",
})
add("Bird_StormPetrel_A", "Wildlife", false, {
	displayName = "Storm Petrel",
	source = "Rev2 master section 19 (birds/wildlife)",
	note = "Awaiting user-authored Bird_StormPetrel_A template; skipped when absent (no procedural substitute).",
})
add("MarineMammal_Humpback_A", "Wildlife", false, {
	displayName = "Humpback Whale (surface)",
	source = "Rev2 master section 19 (birds/wildlife)",
	note = "Alias Whale_HumpbackSurface_A; rare blow/surface silhouette. Awaiting user-authored template; skipped when absent.",
})
add("DistantSchooner_Silhouette_A", "Wildlife", false, {
	displayName = "Distant Schooner Silhouette",
	source = "Rev2 master section 19 (birds/wildlife)",
	note = "Awaiting user-authored DistantSchooner_Silhouette_A template; skipped when absent (no procedural substitute).",
})
add("FishShoal_A", "Wildlife", false, {
	displayName = "Surface Fish Shoal (event composition)",
	virtual = true,
	note = "Alias FishShoal. No authored template in the master key list; runtime composes the event from fish assets.",
})

-- Sea stacks / landmarks (folder: Landmarks) --------------------------------
add("SeaStack_Arch_A", "SeaStacks", true, {
	displayName = "Sea Stack Arch",
	source = "Rev2 master section 40 (seastacks)",
	note = "Canonical key; legacy alias SeaStack_A.",
})
add("SeaStack_Fang_A", "SeaStacks", false, {
	displayName = "Sea Stack Fang",
	source = "Rev2 master section 40 (seastacks)",
	note = "Legacy alias SeaStack_B.",
})
add("SeaStack_Shelf_A", "SeaStacks", false, {
	displayName = "Sea Stack Shelf",
	source = "Rev2 master section 40 (seastacks)",
	note = "Legacy alias SeaStack_C.",
})
add("SeaStack_BasaltCluster_A", "SeaStacks", false, {
	displayName = "Sea Stack Basalt Cluster",
	source = "Rev2 master section 40 (seastacks)",
	note = "Legacy alias SeaStack_D.",
})
add("SeaStack_LowBoulder_A", "SeaStacks", false, {
	displayName = "Sea Stack Low Boulder",
	source = "Rev2 master section 40 (seastacks)",
	note = "Legacy aliases SeaStack_E / SeaStack_Boulder_A.",
})

-- Ship props (folder: ShipProps) --------------------------------------------
add("ShipProp_RopeCoil_A", "ShipProps", false, {
	displayName = "Rope Coil",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_NetBundle_A", "ShipProps", false, {
	displayName = "Net Bundle",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_WoodBarrel_A", "ShipProps", false, {
	displayName = "Deck Wood Barrel",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_Lantern_A", "ShipProps", false, {
	displayName = "Deck Lantern",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_AnchorSpare_A", "ShipProps", false, {
	displayName = "Spare Anchor",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_WoodenCrate_A", "ShipProps", false, {
	displayName = "Deck Wooden Crate",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_Bucket_A", "ShipProps", false, {
	displayName = "Deck Bucket",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_FoldedSail_A", "ShipProps", false, {
	displayName = "Folded Sail",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_CompassTable_A", "ShipProps", false, {
	displayName = "Compass Table",
	source = "Rev2 master section 19 (ship props)",
})
add("ShipProp_FishingGear_A", "ShipProps", false, {
	displayName = "Fishing Gear Bundle",
	source = "Rev2 master section 19 (ship props)",
})
add("Ship_Cooker_A", "ShipProps", true, {
	displayName = "Ship Cooker (supplied user model)",
	source = "cooker.glb -> assets/models/shipprops/Ship_Cooker_A.glb",
	assetId = 92157408831523,
	meshId = 120385453736628,
	status = "existing",
	note = "Published Model template TempestTideAssets.ShipProps.Ship_Cooker_A (approved); real map ColorMap=131496485666870.",
})
add("Ship_Anchor_A", "ShipProps", true, {
	displayName = "Ship Anchor (supplied user model)",
	source = "anchor.glb -> assets/models/shipprops/Ship_Anchor_A.glb",
	assetId = 104875168614414,
	meshId = 108637003297747,
	status = "existing",
	note = "Published Model template TempestTideAssets.ShipProps.Ship_Anchor_A (approved); real map ColorMap=104875865729708.",
})
add("Ship_RepairBox_A", "ShipProps", true, {
	displayName = "Ship Repair Box (supplied user model)",
	source = "repairbox.glb -> assets/models/shipprops/Ship_RepairBox_A.glb",
	assetId = 75536244708518,
	meshId = 93265568729086,
	status = "existing",
	note = "Published Model template TempestTideAssets.ShipProps.Ship_RepairBox_A (approved); real map ColorMap=116362996542535.",
})
add("Ship_Cannon_A", "ShipProps", false, {
	displayName = "Ship Cannon (supplied user model)",
	source = "cannon.zip -> assets/models/shipprops/Ship_Cannon_A.glb",
	assetId = 85701504729221,
	meshId = 122976323125565,
	status = "existing",
	note = "Real uploaded ship-prop template TempestTideAssets.ShipProps.Ship_Cannon_A (approved); weapon station firing remains gated on server validation.",
})

-- Monster hero templates (folder: Monsters) ---------------------------------
add("Monster_Kraken_Hero_A", "Monsters", false, {
	displayName = "Kraken Hero",
	source = "Rev2 master section 19 (monsters)",
	note = "Template for the monster reveal owner; never spawned by ambient SurfaceLife.",
})
add("Monster_AbyssalSerpent_Hero_A", "Monsters", false, {
	displayName = "Abyssal Serpent Hero",
	source = "Rev2 master section 19 (monsters)",
	note = "Template for the monster reveal owner; never spawned by ambient SurfaceLife.",
})

-- Existing verified Studio templates (real IDs from records/asset_ids) ------
add("MenuFrameModel", "Existing", false, {
	displayName = "Ornate Menu Frame (existing)",
	templatePath = "ReplicatedStorage.MenuFrameModel",
	assetId = 127804231866704,
	meshId = 116633528892646,
	source = "records/asset_ids/_asset_ids_menu_frame.json",
})
add("MenuPierModel", "Existing", false, {
	displayName = "Title Wooden Pier (existing)",
	templatePath = "ReplicatedStorage.MenuPierModel",
	assetId = 114067308603493,
	source = "records/asset_ids/_asset_ids_title_pier.json",
})
add("MenuHutModel", "Existing", false, {
	displayName = "Title Harbor Hut (existing)",
	templatePath = "ReplicatedStorage.MenuHutModel",
	assetId = 105361968336783,
	source = "records/asset_ids/_asset_ids_title_extras.json",
})
add("MenuLighthouseModel", "Existing", false, {
	displayName = "Title Lighthouse (existing)",
	templatePath = "ReplicatedStorage.MenuLighthouseModel",
	assetId = 92082142204239,
	source = "records/asset_ids/_asset_ids_title_extras.json",
})
add("MenuShipModel", "Existing", false, {
	displayName = "Title Wooden Ship (existing)",
	templatePath = "ReplicatedStorage.MenuShipModel",
	assetId = 99243161071346,
	source = "records/asset_ids/_asset_ids_woodenship.json",
})
add("ShipVisualModel", "Existing", false, {
	displayName = "Gameplay Ship Visual Model (existing)",
	templatePath = "Workspace.ShipVisualModel",
	assetId = 99243161071346,
	sourceAssetId = 99243161071346,
	source = "records/asset_ids/_asset_ids_woodenship.json",
	note = "Runtime Workspace template; sourced from WoodenShip_A (Contract model 99243161071346).",
})

-- Alias map (event / legacy / shorthand -> canonical logical key) -----------
EnvironmentAssetCatalog.Aliases = {
	FloatingCargo = "Surface_CargoRaft_A",
	CargoRaft = "Surface_CargoRaft_A",
	CargoCrate = "Surface_CargoCrate_A",
	DistressLight = "Surface_DistressLifeboat_A",
	DistressLifeboat = "Surface_DistressLifeboat_A",
	Barrel = "Surface_Barrel_A",
	DriftTimber = "Surface_DriftTimber_A",
	RopeNetBundle = "Surface_RopeNetBundle_A",
	FishingBuoy = "Surface_FishingBuoy_A",
	BellBuoy = "Surface_BellBuoy_A",
	Gull = "Bird_Gull_A",
	Gannet = "Bird_Gannet_A",
	StormPetrel = "Bird_StormPetrel_A",
	Whale_HumpbackSurface_A = "MarineMammal_Humpback_A",
	Humpback = "MarineMammal_Humpback_A",
	HumpbackWhale = "MarineMammal_Humpback_A",
	SchoonerSilhouette = "DistantSchooner_Silhouette_A",
	DistantSchooner = "DistantSchooner_Silhouette_A",
	FishShoal = "FishShoal_A",
	SeaStack_A = "SeaStack_Arch_A",
	SeaStack_B = "SeaStack_Fang_A",
	SeaStack_C = "SeaStack_Shelf_A",
	SeaStack_D = "SeaStack_BasaltCluster_A",
	SeaStack_E = "SeaStack_LowBoulder_A",
	SeaStack_Boulder_A = "SeaStack_LowBoulder_A",
	SeaStack_Rock_A = "SeaStack_LowBoulder_A",
	KrakenHero = "Monster_Kraken_Hero_A",
	AbyssalSerpentHero = "Monster_AbyssalSerpent_Hero_A",
	Monster_Kraken = "Monster_Kraken_Hero_A",
	Monster_AbyssalSerpent = "Monster_AbyssalSerpent_Hero_A",
}

EnvironmentAssetCatalog.Entries = Entries
EnvironmentAssetCatalog.Order = Order

-- Lookup indices ------------------------------------------------------------
local LowerKeys = {}
for _, key in ipairs(Order) do
	LowerKeys[string.lower(key)] = key
end
local LowerAliases = {}
for alias, target in pairs(EnvironmentAssetCatalog.Aliases) do
	LowerAliases[string.lower(alias)] = target
end

function EnvironmentAssetCatalog.resolveKey(name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if Entries[name] ~= nil then
		return name
	end
	local alias = EnvironmentAssetCatalog.Aliases[name]
	if alias ~= nil then
		return alias
	end
	local lower = string.lower(name)
	local lowerAlias = LowerAliases[lower]
	if lowerAlias ~= nil then
		return lowerAlias
	end
	return LowerKeys[lower]
end

function EnvironmentAssetCatalog.get(name)
	local key = EnvironmentAssetCatalog.resolveKey(name)
	if key == nil then
		return nil
	end
	return Entries[key]
end

function EnvironmentAssetCatalog.isTemplateKey(name)
	local entry = EnvironmentAssetCatalog.get(name)
	return entry ~= nil and entry.virtual ~= true
end

function EnvironmentAssetCatalog.isRequired(name)
	local entry = EnvironmentAssetCatalog.get(name)
	return entry ~= nil and entry.required == true
end

function EnvironmentAssetCatalog.getKeysByCategory(category)
	local list = ByCategory[category]
	if list == nil then
		return {}
	end
	return table.clone(list)
end

function EnvironmentAssetCatalog.getRequiredKeys()
	local out = {}
	for _, key in ipairs(Order) do
		if Entries[key].required then
			out[#out + 1] = key
		end
	end
	return out
end

function EnvironmentAssetCatalog.getKeysWithFallback()
	local out = {}
	for _, key in ipairs(Order) do
		if Entries[key].fallbackAllowed then
			out[#out + 1] = key
		end
	end
	return out
end

function EnvironmentAssetCatalog.getTemplatePath(name)
	local entry = EnvironmentAssetCatalog.get(name)
	if entry == nil then
		return nil
	end
	return entry.templatePath
end

-- Minimal child lookup that works with real Instances and plain mock tables.
local function findChild(node, childName)
	if node == nil or childName == nil then
		return nil
	end
	if type(node) == "table" then
		local direct = node[childName]
		if direct ~= nil and direct ~= node.children and direct ~= node.Children then
			return direct
		end
		local fn = node.FindFirstChild
		if type(fn) == "function" then
			local ok, result = pcall(fn, node, childName)
			if ok and result ~= nil then
				return result
			end
		end
		local kids = node.children or node.Children
		if type(kids) == "table" then
			if type(kids[childName]) == "table" then
				return kids[childName]
			end
			for _, kid in ipairs(kids) do
				if type(kid) == "table" and kid.Name == childName then
					return kid
				end
			end
		elseif type(kids) == "userdata" then
			local ok, result = pcall(function()
				return kids:FindFirstChild(childName)
			end)
			if ok and result ~= nil then
				return result
			end
		end
		return nil
	end
	local ok, result = pcall(function()
		return node:FindFirstChild(childName)
	end)
	if ok then
		return result
	end
	return nil
end

local function getNodeName(node)
	if node == nil then
		return nil
	end
	if type(node) == "table" then
		return node.Name or node.name
	end
	local ok, name = pcall(function()
		return node.Name
	end)
	if ok then
		return name
	end
	return nil
end

local function hasCategoryFolder(node)
	if node == nil then
		return false
	end
	for _, cat in pairs(EnvironmentAssetCatalog.Categories) do
		if cat.folder ~= nil and findChild(node, cat.folder) ~= nil then
			return true
		end
	end
	return false
end

local function lookupIn(container, dottedPath)
	if container == nil or type(dottedPath) ~= "string" or dottedPath == "" then
		return nil
	end
	local current = container
	for segment in string.gmatch(dottedPath, "[^%.]+") do
		current = findChild(current, segment)
		if current == nil then
			return nil
		end
	end
	return current
end

local function resolveExistingTemplate(root, entry)
	local path = entry.templatePath or ""
	if string.sub(path, 1, 10) == "Workspace." then
		local childPath = string.sub(path, 11)
		if root ~= nil and getNodeName(root) == "Workspace" then
			local hit = lookupIn(root, childPath)
			if hit ~= nil then
				return hit
			end
		end
		-- Real Roblox path: read the service directly (safe at runtime only).
		local ok, ws = pcall(function()
			return game:GetService("Workspace")
		end)
		if ok and ws ~= nil then
			local hit = lookupIn(ws, childPath)
			if hit ~= nil then
				return hit
			end
			-- ShipAssemblySetup reparents Workspace.ShipVisualModel into
			-- ExistingShip.Visual during gameplay; that is the same live model.
			if childPath == "ShipVisualModel" then
				local ship = findChild(ws, "ExistingShip")
				local visual = ship ~= nil and findChild(ship, "Visual") or nil
				if visual ~= nil then
					return visual
				end
			end
		end
		if root ~= nil then
			local wsProxy = findChild(root, "Workspace")
			if wsProxy ~= nil then
				local hit = lookupIn(wsProxy, childPath)
				if hit ~= nil then
					return hit
				end
			end
		end
		return nil
	end
	-- ReplicatedStorage.<dotted.path>
	local rsPrefix = "ReplicatedStorage."
	local childPath = if string.sub(path, 1, #rsPrefix) == rsPrefix then string.sub(path, #rsPrefix + 1) else entry.key
	local direct = lookupIn(root, childPath)
	if direct ~= nil then
		return direct
	end
	if root ~= nil then
		local rs = findChild(root, "ReplicatedStorage")
		if rs ~= nil then
			direct = lookupIn(rs, childPath)
			if direct ~= nil then
				return direct
			end
		end
	end
	local ok, rs = pcall(function()
		return game:GetService("ReplicatedStorage")
	end)
	if ok and rs ~= nil then
		return lookupIn(rs, childPath)
	end
	return nil
end

-- Resolve the authored template for a logical key (or alias).
-- `root` may be ReplicatedStorage, ReplicatedStorage.TempestTideAssets, or a
-- mock tree exposing FindFirstChild / children.
function EnvironmentAssetCatalog.resolveTemplate(root, name)
	local entry = EnvironmentAssetCatalog.get(name)
	if entry == nil or entry.virtual or entry.templatePath == nil then
		return nil
	end
	if entry.category == "Existing" then
		return resolveExistingTemplate(root, entry)
	end
	local assetsRoot = nil
	if root ~= nil then
		if getNodeName(root) == EnvironmentAssetCatalog.TemplateRootName or hasCategoryFolder(root) then
			assetsRoot = root
		else
			assetsRoot = findChild(root, EnvironmentAssetCatalog.TemplateRootName)
		end
	end
	if assetsRoot == nil then
		local ok, rs = pcall(function()
			return game:GetService("ReplicatedStorage")
		end)
		if ok and rs ~= nil then
			assetsRoot = findChild(rs, EnvironmentAssetCatalog.TemplateRootName)
		end
	end
	if assetsRoot == nil then
		return nil
	end
	local folderName = entry.folder
	if folderName == nil then
		return nil
	end
	local folder = findChild(assetsRoot, folderName)
	if folder == nil then
		return nil
	end
	return findChild(folder, entry.key)
end

-- Template validation --------------------------------------------------------
local BASE_PART_CLASSES = {
	Part = true,
	MeshPart = true,
	WedgePart = true,
	CornerWedgePart = true,
	TrussPart = true,
	Seat = true,
	VehicleSeat = true,
	SkateboardPlatform = true,
	SpawnLocation = true,
	UnionOperation = true,
	NegateOperation = true,
	IntersectOperation = true,
	PartOperation = true,
}

local DECORATIVE_FLAG_LIST = { "Anchored", "CanCollide", "CanTouch", "CanQuery", "CastShadow", "Massless" }
local DECORATIVE_EXPECTED = {
	Anchored = true,
	CanCollide = false,
	CanTouch = false,
	CanQuery = false,
	CastShadow = false,
	Massless = true,
}

local function nodeTypeOf(node)
	return type(node) == "table" or type(node) == "userdata"
end

local function isBasePart(node)
	if not nodeTypeOf(node) then
		return false
	end
	if type(node) == "table" and type(node.IsA) == "function" then
		local ok, result = pcall(node.IsA, node, "BasePart")
		if ok then
			return result == true
		end
	end
	if type(node) == "userdata" then
		local ok, result = pcall(function()
			return node:IsA("BasePart")
		end)
		if ok then
			return result == true
		end
	end
	local className = nil
	if type(node) == "table" then
		className = node.ClassName or node.className
	else
		local ok, name = pcall(function()
			return node.ClassName
		end)
		if ok then
			className = name
		end
	end
	return className ~= nil and (className == "BasePart" or BASE_PART_CLASSES[className] == true)
end

local function getChildren(node)
	if not nodeTypeOf(node) then
		return {}
	end
	if type(node) == "table" then
		if type(node.GetChildren) == "function" then
			local ok, result = pcall(node.GetChildren, node)
			if ok and type(result) == "table" then
				return result
			end
		end
		local kids = node.children or node.Children
		if type(kids) == "table" then
			if #kids > 0 then
				return kids
			end
			-- Map-style children table: preserve deterministic ordering by Name.
			local out = {}
			for _, kid in pairs(kids) do
				if type(kid) == "table" or type(kid) == "userdata" then
					out[#out + 1] = kid
				end
			end
			table.sort(out, function(a, b)
				return tostring(getNodeName(a) or "") < tostring(getNodeName(b) or "")
			end)
			return out
		end
		return {}
	end
	local ok, result = pcall(function()
		return node:GetChildren()
	end)
	if ok and type(result) == "table" then
		return result
	end
	return {}
end

local function collectBaseParts(node)
	local parts = {}
	local seen = {}
	local function walk(current)
		if current == nil or seen[current] then
			return
		end
		seen[current] = true
		if isBasePart(current) then
			parts[#parts + 1] = current
		end
		local kids = getChildren(current)
		for i = 1, #kids do
			walk(kids[i])
		end
	end
	walk(node)
	return parts
end

local function readSize(size)
	if type(size) == "table" then
		local x = size.X or size.x or size[1]
		local y = size.Y or size.y or size[2]
		local z = size.Z or size.z or size[3]
		return x, y, z
	elseif type(size) == "userdata" or type(size) == "vector" then
		local ok, x, y, z = pcall(function()
			return size.X, size.Y, size.Z
		end)
		if ok then
			return x, y, z
		end
	end
	return nil, nil, nil
end

local function isFinitePositive(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge and v > 0
end

local function sizeIsValid(size)
	local x, y, z = readSize(size)
	return isFinitePositive(x) and isFinitePositive(y) and isFinitePositive(z)
end

local function partTransparency(part)
	if type(part) == "table" then
		local t = part.Transparency
		if t == nil then
			t = part.transparency
		end
		if type(t) == "number" and t == t then
			return t
		end
		return 0
	end
	local ok, t = pcall(function()
		return part.Transparency
	end)
	if ok and type(t) == "number" and t == t then
		return t
	end
	return 0
end

local function readFlag(part, flag)
	if type(part) == "table" then
		return part[flag]
	end
	local ok, value = pcall(function()
		return part[flag]
	end)
	if ok then
		return value
	end
	return nil
end

-- Checks a template instance (real Instance or plain descriptor table).
-- Returns { ok, status, reason, partCount, visiblePartCount, decorativeOk,
--           missingFlags = { flag names... }, missingPartFlags = {...} }.
function EnvironmentAssetCatalog.validateTemplate(instance, opts)
	opts = opts or {}
	if instance == nil then
		return {
			ok = false,
			status = "missing",
			reason = "template_missing",
			partCount = 0,
			visiblePartCount = 0,
			decorativeOk = false,
			missingFlags = {},
		}
	end
	local parts = collectBaseParts(instance)
	if #parts == 0 then
		return {
			ok = false,
			status = "no_parts",
			reason = "no_base_part",
			partCount = 0,
			visiblePartCount = 0,
			decorativeOk = false,
			missingFlags = {},
		}
	end

	local visibleParts = {}
	local invalidSize = 0
	for i = 1, #parts do
		local part = parts[i]
		if not sizeIsValid(part.Size) then
			invalidSize += 1
		elseif partTransparency(part) < 0.999 then
			visibleParts[#visibleParts + 1] = part
		end
	end

	if #visibleParts == 0 then
		local hasSized = #parts - invalidSize
		if hasSized == 0 then
			return {
				ok = false,
				status = "invalid_size",
				reason = "base_part_size_non_positive_or_non_finite",
				partCount = #parts,
				visiblePartCount = 0,
				decorativeOk = false,
				missingFlags = {},
			}
		end
		return {
			ok = false,
			status = "invisible",
			reason = "no_visible_base_part",
			partCount = #parts,
			visiblePartCount = 0,
			decorativeOk = false,
			missingFlags = {},
		}
	end

	local missingFlagSet = {}
	local missingList = {}
	local missingPartFlags = 0
	for i = 1, #parts do
		local part = parts[i]
		local partMissing = {}
		for j = 1, #DECORATIVE_FLAG_LIST do
			local flag = DECORATIVE_FLAG_LIST[j]
			if readFlag(part, flag) ~= DECORATIVE_EXPECTED[flag] then
				partMissing[#partMissing + 1] = flag
				if missingFlagSet[flag] == nil then
					missingFlagSet[flag] = true
					missingList[#missingList + 1] = flag
				end
			end
		end
		if #partMissing > 0 then
			missingPartFlags += 1
		end
	end
	local decorativeOk = #missingList == 0
	local result = {
		ok = true,
		status = if decorativeOk then "ready" else "needs_normalize",
		reason = if decorativeOk then nil else "decorative_flags_missing",
		partCount = #parts,
		visiblePartCount = #visibleParts,
		decorativeOk = decorativeOk,
		missingFlags = missingList,
		missingFlagPartCount = missingPartFlags,
	}
	if opts.requireDecorative == true and not decorativeOk then
		result.ok = false
		result.status = "not_decorative"
		result.reason = "decorative_flags_missing:" .. table.concat(missingList, ",")
	end
	return result
end

-- Forces decorative flags on every BasePart in an instance (used on clones;
-- never call on the template itself). Returns the number of parts touched.
function EnvironmentAssetCatalog.applyDecorativeFlags(instance)
	if instance == nil then
		return 0
	end
	local parts = collectBaseParts(instance)
	for i = 1, #parts do
		local part = parts[i]
		if type(part) == "table" and type(part.IsA) ~= "function" and type(part.SetAttribute) ~= "function" and part.ClassName == nil then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
			part.Massless = true
		else
			pcall(function()
				part.Anchored = true
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
				part.CastShadow = false
				part.Massless = true
			end)
		end
	end
	if type(instance) == "table" and type(instance.SetAttribute) == "function" then
		pcall(function()
			instance:SetAttribute("Decorative", true)
		end)
	elseif type(instance) == "userdata" then
		pcall(function()
			instance:SetAttribute("Decorative", true)
		end)
	end
	return #parts
end

-- Publish AssetReady_<key> / AssetStatus_<key> QA attributes on target for
-- every registered key (or opts.keys). Returns a summary table.
function EnvironmentAssetCatalog.publishReadiness(root, target, opts)
	opts = opts or {}
	if root == nil then
		local ok, rs = pcall(function()
			return game:GetService("ReplicatedStorage")
		end)
		if ok then
			root = rs
		end
	end
	local keys = opts.keys or Order
	local summary = {
		total = 0,
		ready = 0,
		normalized = 0,
		missing = 0,
		virtual = 0,
		missingKeys = {},
		statuses = {},
	}
	local canSet = target ~= nil and (type(target) == "table" or type(target) == "userdata")
		and (type(target) == "table" and type(target.SetAttribute) == "function" or type(target) == "userdata")

	for i = 1, #keys do
		local key = keys[i]
		local entry = Entries[key]
		if entry ~= nil then
			summary.total += 1
			local ok = false
			local status = "missing"
			if entry.virtual then
				status = "runtime_composed"
				summary.virtual += 1
			else
				local template = EnvironmentAssetCatalog.resolveTemplate(root, key)
				if template == nil then
					status = "missing"
					summary.missing += 1
					summary.missingKeys[#summary.missingKeys + 1] = key
				else
					local validation = EnvironmentAssetCatalog.validateTemplate(template)
					ok = validation.ok == true
					status = validation.status
					if ok then
						summary.ready += 1
						if status == "needs_normalize" then
							summary.normalized += 1
						end
					else
						summary.missing += 1
						summary.missingKeys[#summary.missingKeys + 1] = key
					end
				end
			end
			summary.statuses[key] = status
			if canSet then
				pcall(function()
					target:SetAttribute("AssetReady_" .. key, ok)
					target:SetAttribute("AssetStatus_" .. key, status)
				end)
			end
		end
	end
	return summary
end

return EnvironmentAssetCatalog
