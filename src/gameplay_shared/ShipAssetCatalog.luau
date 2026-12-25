--!strict
--[[
ShipAssetCatalog - data-only registry of the uploaded Tempest Tide ship prop
templates. No asset IDs are invented here: every template path is a real
Instance path under ReplicatedStorage.TempestTideAssets.ShipProps.<Key> and
resolve() reports Presence honestly from the live DataModel (or an injected
root in tests). Entries whose models were never uploaded (weapons) carry no
Template path and report Missing/Unavailable so visual controllers never draw
fake substitutes.

Entry fields:
  Key          canonical template name under ...ShipProps
  DisplayName  human label for logs/QA
  Category     "Station" | "Prop" | "Weapon"
  Rig          "Cooker" | "Anchor" | "HelmWheel" | "Comp" | "RepairBox" | "Static" | "None"
  Mount        logical mount name (ShipLayout.Mounts / Mount_<name> / TT_Stations)
  StationId    StationCatalog id this prop serves (nil for pure decor)
  Required     true when a station/gameplay loop visibly depends on the model
  Status       "Available" (a model is expected at Template) or "Missing"
  Template     dotted path when Status == "Available", nil otherwise
  Aliases      extra child names accepted under ShipProps (e.g. "Cooker")
]]

local ShipAssetCatalog = {}

ShipAssetCatalog.AssetFolder = "TempestTideAssets"
ShipAssetCatalog.PropsFolder = "ShipProps"
ShipAssetCatalog.TemplateRoot = "ReplicatedStorage.TempestTideAssets.ShipProps"

local function templatePath(key: string): string
	return ShipAssetCatalog.TemplateRoot .. "." .. key
end

local function entry(spec: any): any
	local status = spec.Status or "Available"
	local out = {
		Key = spec.Key,
		DisplayName = spec.DisplayName or spec.Key,
		Category = spec.Category or "Prop",
		Rig = spec.Rig or "Static",
		Mount = spec.Mount or spec.Key,
		StationId = spec.StationId,
		Required = spec.Required == true,
		Status = status,
		Template = if status == "Available" then templatePath(spec.Key) else nil,
		Aliases = if type(spec.Aliases) == "table" then table.freeze(table.clone(spec.Aliases)) else table.freeze({}),
		Note = spec.Note,
	}
	return table.freeze(out)
end

local ENTRIES = {
	Ship_Cooker_A = entry({
		Key = "Ship_Cooker_A",
		DisplayName = "Galley Cooker",
		Category = "Station",
		Rig = "Cooker",
		Mount = "GalleyCooker",
		StationId = "GalleyCooker",
		Required = true,
		Status = "Available",
		Aliases = { "Cooker" },
	}),
	Ship_Anchor_A = entry({
		Key = "Ship_Anchor_A",
		DisplayName = "Ship Anchor",
		Category = "Station",
		Rig = "Anchor",
		Mount = "AnchorBow",
		StationId = "AnchorWindlass",
		Required = true,
		Status = "Available",
	}),
	Ship_RepairBox_A = entry({
		Key = "Ship_RepairBox_A",
		DisplayName = "Repair Box",
		Category = "Station",
		Rig = "RepairBox",
		Mount = "RepairPointStarboard",
		StationId = "RepairPointStarboard",
		Required = true,
		Status = "Available",
	}),
	Ship_HelmWheel_A = entry({
		Key = "Ship_HelmWheel_A",
		DisplayName = "Helm Wheel",
		Category = "Station",
		Rig = "HelmWheel",
		Mount = "Helm",
		StationId = "Helm",
		Required = false,
		Status = "Missing",
		Note = "No dedicated wheel mesh uploaded; procedural helm handle remains until a real template exists.",
	}),
	Ship_NavTable_A = entry({
		Key = "Ship_NavTable_A",
		DisplayName = "Navigation Table",
		Category = "Station",
		Rig = "Compass",
		Mount = "NavigationTable",
		StationId = "NavigationTable",
		Required = false,
		Status = "Missing",
	}),
	Ship_CargoHatch_A = entry({
		Key = "Ship_CargoHatch_A",
		DisplayName = "Cargo Hatch",
		Category = "Station",
		Rig = "Static",
		Mount = "CargoHatch",
		StationId = "CargoHatch",
		Required = false,
		Status = "Missing",
	}),
	Ship_Lantern_A = entry({
		Key = "Ship_Lantern_A",
		DisplayName = "Ship Lantern",
		Category = "Prop",
		Rig = "Static",
		Mount = "SternLanternPort",
		Required = false,
		Status = "Missing",
	}),
	Ship_Cannon_A = entry({
		Key = "Ship_Cannon_A",
		DisplayName = "Deck Cannon",
		Category = "Weapon",
		Rig = "Turret",
		Mount = "Cannon",
		Required = false,
		Status = "Available",
		Note = "Real uploaded ship-prop template TempestTideAssets.ShipProps.Ship_Cannon_A (asset 85701504729221); station firing remains gated on server validation.",
	}),
	Ship_Harpoon_A = entry({
		Key = "Ship_Harpoon_A",
		DisplayName = "Harpoon Launcher",
		Category = "Weapon",
		Rig = "None",
		Mount = "Harpoon",
		Required = false,
		Status = "Missing",
		Note = "No uploaded harpoon template; procedural weapon visuals stay hidden.",
	}),
}

local ORDER = {
	"Ship_Cooker_A",
	"Ship_Anchor_A",
	"Ship_RepairBox_A",
	"Ship_HelmWheel_A",
	"Ship_NavTable_A",
	"Ship_CargoHatch_A",
	"Ship_Lantern_A",
	"Ship_Cannon_A",
	"Ship_Harpoon_A",
}

local ALIAS_TO_KEY: { [string]: string } = {}
for key, spec in pairs(ENTRIES) do
	for _, alias in ipairs(spec.Aliases) do
		ALIAS_TO_KEY[alias] = key
	end
end

ShipAssetCatalog.Order = table.freeze(table.clone(ORDER))
ShipAssetCatalog.Entries = table.freeze(ENTRIES)
ShipAssetCatalog.CookerKeys = table.freeze({ "Ship_Cooker_A", "Cooker" })
ShipAssetCatalog.RiggedKeys = table.freeze({ "Ship_Cooker_A", "Ship_Anchor_A", "Ship_RepairBox_A", "Ship_HelmWheel_A", "Ship_NavTable_A" })

function ShipAssetCatalog.canonicalKey(nameOrAlias: any): string?
	if type(nameOrAlias) ~= "string" or nameOrAlias == "" then
		return nil
	end
	if ENTRIES[nameOrAlias] ~= nil then
		return nameOrAlias
	end
	return ALIAS_TO_KEY[nameOrAlias]
end

function ShipAssetCatalog.get(nameOrAlias: any): any?
	local key = ShipAssetCatalog.canonicalKey(nameOrAlias)
	if key == nil then
		return nil
	end
	return ENTRIES[key]
end

function ShipAssetCatalog.templatePath(nameOrAlias: any): string?
	local spec = ShipAssetCatalog.get(nameOrAlias)
	if spec == nil then
		return nil
	end
	return spec.Template
end

function ShipAssetCatalog.keysWithRig(rig: string): { string }
	local out = {}
	for _, key in ipairs(ORDER) do
		if ENTRIES[key].Rig == rig then
			table.insert(out, key)
		end
	end
	return out
end

function ShipAssetCatalog.staticKeys(): { string }
	local out = {}
	for _, key in ipairs(ORDER) do
		local spec = ENTRIES[key]
		if spec.Rig == "Static" and spec.Category ~= "Weapon" then
			table.insert(out, key)
		end
	end
	return out
end

function ShipAssetCatalog.weaponKeys(): { string }
	local out = {}
	for _, key in ipairs(ORDER) do
		if ENTRIES[key].Category == "Weapon" then
			table.insert(out, key)
		end
	end
	return out
end

local function childNamed(parent: any, name: string): any?
	if parent == nil then
		return nil
	end
	local ok, res = pcall(function()
		return parent:FindFirstChild(name)
	end)
	if ok and res ~= nil then
		return res
	end
	return nil
end

local function defaultRoot(): any?
	local ok, result = pcall(function()
		return game:GetService("ReplicatedStorage")
	end)
	if ok then
		return result
	end
	return nil
end

local function propsFolder(root: any): any?
	local assets = childNamed(root, ShipAssetCatalog.AssetFolder)
	if assets == nil then
		return nil
	end
	return childNamed(assets, ShipAssetCatalog.PropsFolder)
end

-- Resolve one catalog entry against the live (or injected) ReplicatedStorage.
-- Accepts canonical keys and aliases. Never throws and never invents a path.
function ShipAssetCatalog.resolve(nameOrAlias: any, root: any?): any
	local key = ShipAssetCatalog.canonicalKey(nameOrAlias)
	if key == nil then
		return {
			Key = tostring(nameOrAlias),
			Present = false,
			Status = "Unknown",
			Template = nil,
			Path = nil,
			Rig = "Static",
			Mount = tostring(nameOrAlias),
			Required = false,
		}
	end
	local spec = ENTRIES[key]
	if spec.Status ~= "Available" or spec.Template == nil then
		return {
			Key = key,
			Entry = spec,
			Present = false,
			Status = spec.Status,
			Template = nil,
			Path = nil,
			Rig = spec.Rig,
			Mount = spec.Mount,
			StationId = spec.StationId,
			Required = spec.Required,
			Aliases = spec.Aliases,
			Note = spec.Note,
		}
	end
	local rs = if root ~= nil then root else defaultRoot()
	local folder = propsFolder(rs)
	local found: any = nil
	local foundPath: string? = nil
	local primary = childNamed(folder, key)
	if primary ~= nil then
		found = primary
		foundPath = ShipAssetCatalog.TemplateRoot .. "." .. key
	else
		for _, alias in ipairs(spec.Aliases) do
			local alt = childNamed(folder, alias)
			if alt ~= nil then
				found = alt
				foundPath = ShipAssetCatalog.TemplateRoot .. "." .. alias
				break
			end
		end
	end
	if found == nil then
		return {
			Key = key,
			Entry = spec,
			Present = false,
			Status = "Missing",
			Template = nil,
			Path = ShipAssetCatalog.TemplateRoot .. "." .. key,
			Rig = spec.Rig,
			Mount = spec.Mount,
			StationId = spec.StationId,
			Required = spec.Required,
			Aliases = spec.Aliases,
		}
	end
	return {
		Key = key,
		Entry = spec,
		Present = true,
		Status = "Available",
		Template = found,
		Path = foundPath,
		Rig = spec.Rig,
		Mount = spec.Mount,
		StationId = spec.StationId,
		Required = spec.Required,
		Aliases = spec.Aliases,
	}
end

function ShipAssetCatalog.resolveAll(root: any?): { [string]: any }
	local out = {}
	for _, key in ipairs(ORDER) do
		out[key] = ShipAssetCatalog.resolve(key, root)
	end
	return out
end

return table.freeze(ShipAssetCatalog)
