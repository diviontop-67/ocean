-- Pure Lune validation for the generated underwater asset manifest and the
-- template wiring helpers used by UnderwaterHabitatBuilder / FishSchool.
-- Verifies every assets/models/underwater/asset_manifest.json key resolves
-- structurally, IDs never mix model assetId with meshId, and the builder picks
-- pre-imported templates (with LOD variants) when present.
-- Run: lune run tests/test_underwater_manifest.luau

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Instance = roblox.Instance
Enum = roblox.Enum
script = {}

local Manifest = require("../src/underwater/UnderwaterAssetManifest")
local Builder = require("../src/underwater/UnderwaterHabitatBuilder")
local Config = require("../src/underwater/UnderwaterConfig")
local FishSchool = require("../src/underwater/UnderwaterFishSchool")

local rawText = fs.readFile("assets/models/underwater/asset_manifest.json")
local raw = serde.decode("json", rawText)

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function arraysEqual(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	if #a ~= #b then
		return false
	end
	for i = 1, #a do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end

-- 1. Top-level module shape matches the JSON manifest -----------------------
local rawKeys = {}
local rawLogical = {}
local rawVariants = {}
for key, entry in pairs(raw.assets) do
	rawKeys[key] = entry
	if entry.lod == 0 and entry.baseKey == nil then
		rawLogical[#rawLogical + 1] = key
	else
		rawVariants[#rawVariants + 1] = key
	end
end

check(raw.logicalKeyCount == 31, "JSON manifest declares 31 logical keys")
check(raw.fileCount == 50, "JSON manifest declares 50 GLBs")
check(#rawLogical == 31, "JSON has 31 logical entries (got " .. tostring(#rawLogical) .. ")")
check(#rawVariants == 19, "JSON has 19 LOD variant entries (got " .. tostring(#rawVariants) .. ")")

check(Manifest.SourceManifest == "assets/models/underwater/asset_manifest.json", "module records source manifest path")
check(Manifest.LogicalKeyCount == raw.logicalKeyCount, "module LogicalKeyCount mirrors JSON")
check(Manifest.FileCount == raw.fileCount, "module FileCount mirrors JSON")
check(Manifest.Status == "partial", "module status is partial (one uploaded id, rest pending)")
check(Manifest.UploadedAssetIdsAvailable == raw.uploadedAssetIdsAvailable, "module mirrors uploadedAssetIdsAvailable")
check(Manifest.UploadedAssetIdsAvailable == true, "module reports the one known uploaded asset ID")
check(Manifest.UploadedAssetIdCount == raw.uploadedAssetIdCount, "module UploadedAssetIdCount mirrors JSON")
check(Manifest.UploadedAssetIdCount == 1, "exactly one uploaded asset ID (FishingRod_Basic_A)")
check(Manifest.UploadedAssetIds.FishingRod_Basic_A == 81466539814810, "module exposes the known fishing rod Model id")
check(Manifest.TemplateRoot == "ReplicatedStorage.TempestTideAssets.Underwater", "template root constant")
check(#Manifest.LogicalKeys == 31, "module LogicalKeys has 31 entries")
check(#Manifest.VariantKeys == 19, "module VariantKeys has 19 entries")
check(#Manifest.Keys == 50, "module Keys has 50 entries")

-- 2. Every manifest key resolves structurally ---------------------------------
local moduleKeySet = {}
for _, key in ipairs(Manifest.Keys) do
	check(type(key) == "string" and key ~= "", "Keys entry is a non-empty string")
	check(moduleKeySet[key] == nil, "Keys has no duplicate " .. tostring(key))
	moduleKeySet[key] = true
	local entry = Manifest.Assets[key]
	check(entry ~= nil, "Assets has entry for key " .. key)
	local rawEntry = raw.assets[key]
	check(rawEntry ~= nil, "key exists in JSON manifest: " .. key)
	if entry ~= nil and rawEntry ~= nil then
		check(entry.key == key, key .. " entry.key matches map key")
		check(entry.lod == rawEntry.lod, key .. " lod mirrors JSON")
		check(entry.category == rawEntry.category, key .. " category mirrors JSON")
		check(entry.file == rawEntry.file, key .. " file mirrors JSON")
		check(entry.pivot == rawEntry.pivot, key .. " pivot mirrors JSON")
		check(entry.front == rawEntry.front, key .. " front mirrors JSON")
		check(entry.up == rawEntry.up, key .. " up mirrors JSON")
		check(entry.triangles == rawEntry.triangles, key .. " triangles mirror JSON")
		check(entry.vertices == rawEntry.vertices, key .. " vertices mirror JSON")
		check(entry.glbBytes == rawEntry.glbBytes, key .. " glbBytes mirrors JSON")
		check(entry.sha256 == rawEntry.sha256, key .. " sha256 mirrors JSON")
		check(type(entry.dimensions) == "table" and entry.dimensions.x == rawEntry.dimensions.x, key .. " dimensions.x mirrors JSON")
		check(entry.dimensions.y == rawEntry.dimensions.y, key .. " dimensions.y mirrors JSON")
		check(entry.dimensions.z == rawEntry.dimensions.z, key .. " dimensions.z mirrors JSON")
		check(arraysEqual(entry.materials, rawEntry.materials), key .. " materials mirror JSON")
		check(type(entry.textures) == "table", key .. " has textures metadata")
		for mapName, paths in pairs(rawEntry.textures) do
			check(arraysEqual(entry.textures[mapName], paths), key .. " texture set mirrors JSON: " .. mapName)
		end
		check(type(entry.lods) == "table", key .. " has lods map")
		for lodId, lodFile in pairs(rawEntry.lods) do
			check(entry.lods[lodId] == lodFile, key .. " lods[" .. tostring(lodId) .. "] mirrors JSON")
		end
		check(entry.templatePath == "ReplicatedStorage.TempestTideAssets.Underwater." .. key, key .. " templatePath uses TempestTideAssets.Underwater.<key>")
		check(Manifest.templatePathFor(key) == entry.templatePath, key .. " templatePathFor matches entry.templatePath")
		local expectedStatus = if rawEntry.assetId ~= nil then "uploaded" else "pending"
		check(entry.status == expectedStatus, key .. " status mirrors assetId (" .. expectedStatus .. ")")
		check(entry.assetId == rawEntry.assetId, key .. " assetId mirrors JSON (null -> nil)")
		-- meshId only when present in manifest, never invented.
		if rawEntry.meshId == nil then
			check(entry.meshId == nil, key .. " has no invented meshId")
		else
			check(entry.meshId == rawEntry.meshId, key .. " meshId mirrors manifest")
		end
		-- Logical vs variant classification.
		if rawEntry.lod == 0 and rawEntry.baseKey == nil then
			check(entry.logical == true, key .. " is flagged logical")
			check(entry.baseKey == nil, key .. " logical key has no baseKey")
		else
			check(entry.logical == false, key .. " variant is not logical")
			check(entry.baseKey == rawEntry.baseKey, key .. " variant baseKey mirrors JSON")
		end
	end
end
for key in pairs(raw.assets) do
	check(moduleKeySet[key] == true, "JSON key present in module Keys: " .. key)
	check(Manifest.Assets[key] ~= nil, "JSON key present in module Assets: " .. key)
end

-- 3. LOD variants resolve back to logical keys -------------------------------
local variantCount = 0
for _, baseKey in ipairs(Manifest.LogicalKeys) do
	local entry = Manifest.Assets[baseKey]
	check(entry ~= nil and entry.logical == true, "logical key entry: " .. baseKey)
	local variants = Manifest.getVariants(baseKey)
	check(type(variants) == "table", "getVariants returns table for " .. baseKey)
	local rawVariantsForBase = {}
	for variantKey, variantEntry in pairs(raw.assets) do
		if variantEntry.baseKey == baseKey then
			rawVariantsForBase[variantKey] = true
		end
	end
	for _, variantKey in ipairs(variants) do
		variantCount += 1
		local variantEntry = Manifest.Assets[variantKey]
		check(variantEntry ~= nil, "variant entry exists: " .. variantKey)
		check(variantEntry ~= nil and variantEntry.baseKey == baseKey, variantKey .. " baseKey -> " .. baseKey)
		check(Manifest.resolveLogicalKey(variantKey) == baseKey, variantKey .. " resolves to logical " .. baseKey)
		check(rawVariantsForBase[variantKey] == true, variantKey .. " is a real JSON variant of " .. baseKey)
		check(variantEntry.templatePath == "ReplicatedStorage.TempestTideAssets.Underwater." .. variantKey, variantKey .. " variant templatePath")
		local expectedVariantStatus = if raw.assets[variantKey].assetId ~= nil then "uploaded" else "pending"
		check(variantEntry.status == expectedVariantStatus, variantKey .. " variant status mirrors assetId")
	end
	local expectedVariants = if type(entry.variantKeys) == "table" then #entry.variantKeys else 0
	check(#variants == expectedVariants, baseKey .. " variantKeys consistent with getVariants")
	if #variants == 0 then
		check(entry.variantKeys == nil, baseKey .. " omits variantKeys when no LOD variant exists")
	end
end
check(variantCount == 19, "all 19 LOD variants reachable from logical keys (got " .. tostring(variantCount) .. ")")

-- Every LOD file path in lods maps to a manifest entry file.
for _, key in ipairs(Manifest.Keys) do
	local entry = Manifest.Assets[key]
	local filesInLods = {}
	for _, lodFile in pairs(entry.lods) do
		filesInLods[lodFile] = true
	end
	check(filesInLods[entry.file] == true, key .. " file is listed in its lods map")
end

-- 4. Aliases / case-insensitive lookups --------------------------------------
local aliases = {
	Anemone_A = "Anemone_Cluster_A",
	Coral_Fan_A = "Coral_SeaFan_A",
	Sponge_Tube_A = "Sponge_TubeCluster_A",
	Wreck_Timber_A = "WreckTimber_A",
	Wreck_Crate_A = "BrokenCrate_A",
	Wreck_Rope_A = "WreckRope_A",
	Fish_Anglerfish_A = "Fish_Angler_A",
}
for alias, target in pairs(aliases) do
	check(Manifest.Assets[target] ~= nil, "alias target is a manifest key: " .. target)
	check(Manifest.resolveKey(alias) == target, "alias " .. alias .. " -> " .. target)
	check(Manifest.resolveLogicalKey(alias) == target, "resolveLogicalKey(alias) " .. alias .. " -> " .. target)
end
check(Manifest.resolveKey("reefrock_shelf_a") == "ReefRock_Shelf_A", "case-insensitive key lookup")
check(Manifest.resolveKey("coral_fan_a") == "Coral_SeaFan_A", "case-insensitive alias lookup")
check(Manifest.resolveKey("Coral_ReefCluster_A") == "Coral_ReefCluster_A", "custom marine hero key is manifested")
check(Manifest.resolveKey("Fish_ReefFish_A") == "Fish_ReefFish_A", "custom marine reef fish key is manifested")
check(Manifest.resolveKey("Fish_Koi_A") == "Fish_Koi_A", "custom marine koi key is manifested")
check(Manifest.resolveKey("Fish_LongBass_A") == "Fish_LongBass_A", "custom marine long bass key is manifested")
check(Manifest.resolveKey("Fish_LargemouthBass_A") == "Fish_LargemouthBass_A", "custom marine largemouth bass key is manifested")
check(Manifest.resolveKey("FishingRod_Basic_A") == "FishingRod_Basic_A", "custom marine fishing rod key is manifested")
check(Manifest.resolveKey("Not_A_Real_Key") == nil, "unknown key resolves nil")
check(Manifest.resolveKey(nil) == nil, "nil key resolves nil")
check(Manifest.resolveKey("") == nil, "empty key resolves nil")

-- 5. Asset IDs never mix model and mesh --------------------------------------
local idCount = 0
for _, key in ipairs(Manifest.Keys) do
	local entry = Manifest.Assets[key]
	if entry.assetId ~= nil then
		idCount += 1
		check(entry.assetId == raw.assets[key].assetId, key .. " assetId only mirrors manifest")
	end
	if entry.meshId ~= nil then
		idCount += 1
		check(entry.meshId == raw.assets[key].meshId, key .. " meshId only mirrors manifest")
		check(entry.assetId ~= entry.meshId, key .. " assetId and meshId are distinct fields")
	end
end
check(idCount == 1, "exactly the one known uploaded ID is present (got " .. tostring(idCount) .. ")")
check(Manifest.Assets.FishingRod_Basic_A.assetId == 81466539814810, "FishingRod_Basic_A mirrors known Model assetId 81466539814810")
check(raw.assets.FishingRod_Basic_A.assetId == 81466539814810, "JSON manifest holds the known fishing rod Model assetId")
check(Manifest.Assets.FishingRod_Basic_A.meshId == nil, "Model assetId is not mixed into meshId on the rod entry")
check(Manifest.Assets.FishingRod_Basic_A_LOD1.assetId == nil, "FishingRod_Basic_A_LOD1 stays null/pending (no invented ID)")
for _, key in ipairs(Manifest.LogicalKeys) do
	if key ~= "FishingRod_Basic_A" then
		check(Manifest.Assets[key].assetId == nil, key .. " assetId stays null/pending")
	end
end

-- FishSchool only accepts explicit meshId for MeshParts; model assetId is never
-- converted into a MeshId.
check(FishSchool.meshIdFromEntry({ assetId = 123456 }) == nil, "model assetId is not reused as meshId")
check(FishSchool.meshIdFromEntry({ assetId = "rbxassetid://123456" }) == nil, "string model assetId is not reused as meshId")
check(FishSchool.meshIdFromEntry({ meshId = 789 }) == "rbxassetid://789", "explicit numeric meshId becomes rbxassetid string")
check(FishSchool.meshIdFromEntry({ meshId = "rbxassetid://321" }) == "rbxassetid://321", "explicit string meshId preserved")
check(FishSchool.meshIdFromEntry({ meshId = "444" }) == "rbxassetid://444", "digits-only meshId normalised")
check(FishSchool.meshIdFromEntry(Manifest.Assets.Fish_Cod_A) == nil, "pending manifest fish entry has no meshId")
check(FishSchool.meshIdFromEntry(nil) == nil, "nil entry has no meshId")

-- Builder manifest normalisation keeps null assetId null even if a meshId exists.
local mixedResolved = Builder.resolveAssets({
	manifest = { assets = { ReefRock_Shelf_A = { assetId = nil, meshId = 555, file = "reef/ReefRock_Shelf_A.glb" } } },
})
check(mixedResolved.Assets.ReefRock_Shelf_A.AssetId == nil, "builder ignores meshId when resolving model assetId")
check(mixedResolved.Assets.ReefRock_Shelf_A.File == "reef/ReefRock_Shelf_A.glb", "builder keeps file metadata for mixed entry")

-- 6. Template candidate order + LOD preference -------------------------------
local desktopCands = Builder.getTemplateCandidates("ReefRock_Arch_A", "desktop")
check(desktopCands[1] == "ReefRock_Arch_A", "desktop candidates prefer base key first")
check(desktopCands[2] == "ReefRock_Arch_A_LOD1", "desktop candidates include LOD1 after base")
local mobileCands = Builder.getTemplateCandidates("ReefRock_Arch_A", "mobile")
check(mobileCands[1] == "ReefRock_Arch_A_LOD1", "mobile candidates prefer LOD1 first")
check(mobileCands[2] == "ReefRock_Arch_A", "mobile candidates fall back to base")
local aliasCands = Builder.getTemplateCandidates("Coral_Fan_A", "desktop")
check(aliasCands[1] == "Coral_SeaFan_A", "alias candidates resolve canonical manifest key first")
check(table.find(aliasCands, "Coral_Fan_A") ~= nil, "alias candidates keep raw key fallback")
local heroCands = Builder.getTemplateCandidates("Coral_ReefCluster_A", "desktop")
check(heroCands[1] == "Coral_ReefCluster_A", "manifested hero key resolves directly")
check(heroCands[2] == "Coral_ReefCluster_A_LOD1", "manifested hero key offers LOD1 variant")
check(#heroCands == 2, "manifested hero key has no phantom LOD2 sibling (got " .. tostring(#heroCands) .. ")")
local heroMobileCands = Builder.getTemplateCandidates("Coral_ReefCluster_A", "mobile")
check(heroMobileCands[1] == "Coral_ReefCluster_A_LOD1", "mobile manifested hero key prefers LOD1 first")
check(heroMobileCands[2] == "Coral_ReefCluster_A", "mobile manifested hero key falls back to base")
check(Manifest.resolveLogicalKey("Coral_ReefCluster_A_LOD2") == "Coral_ReefCluster_A", "LOD2 suffix still resolves to base key")
check(Manifest.resolveLogicalKey("Fish_Koi_A_LOD1") == "Fish_Koi_A", "manifested fish LOD1 resolves to base key")

check(Builder.pickTemplateKey("ReefRock_Arch_A", { ReefRock_Arch_A = true }, "desktop") == "ReefRock_Arch_A", "pick base template when present")
check(Builder.pickTemplateKey("ReefRock_Arch_A", { ReefRock_Arch_A = true, ReefRock_Arch_A_LOD1 = true }, "desktop") == "ReefRock_Arch_A", "desktop picks base over LOD1")
check(Builder.pickTemplateKey("ReefRock_Arch_A", { ReefRock_Arch_A = true, ReefRock_Arch_A_LOD1 = true }, "mobile") == "ReefRock_Arch_A_LOD1", "mobile picks LOD1 over base")
check(Builder.pickTemplateKey("ReefRock_Arch_A", { ReefRock_Arch_A_LOD1 = true }, "desktop") == "ReefRock_Arch_A_LOD1", "desktop falls back to LOD1 when base missing")
check(Builder.pickTemplateKey("Coral_Fan_A", { Coral_SeaFan_A = true }, "desktop") == "Coral_SeaFan_A", "alias key picks canonical template")
check(Builder.pickTemplateKey("Coral_Fan_A", { Coral_Fan_A = true }, "desktop") == "Coral_Fan_A", "alias key picks raw-named template fallback")
check(Builder.pickTemplateKey("Coral_ReefCluster_A", { Coral_ReefCluster_A = true }, "desktop") == "Coral_ReefCluster_A", "manifested hero key picks direct template")
check(Builder.pickTemplateKey("Coral_ReefCluster_A", { Coral_ReefCluster_A_LOD1 = true }, "mobile") == "Coral_ReefCluster_A_LOD1", "manifested hero key picks LOD1 template on mobile")
check(Builder.pickTemplateKey("Kelp_Cluster_A", {}, "desktop") == nil, "missing template returns nil")
check(Builder.pickTemplateKey("Kelp_Cluster_A", nil, "desktop") == nil, "nil availability returns nil")

-- 7. Builder picks a template for every placed prop when templates exist -----
local layoutDesktop = Builder.computeLayout({ seed = 424242, tier = "desktop" })
local layoutMobile = Builder.computeLayout({ seed = 424242, tier = "mobile" })
local propKeys = {}
local propKeyList = {}
for _, layout in ipairs({ layoutDesktop, layoutMobile }) do
	for _, zone in ipairs(layout.Zones) do
		for _, prop in ipairs(zone.Props) do
			if propKeys[prop.AssetKey] == nil then
				propKeys[prop.AssetKey] = true
				propKeyList[#propKeyList + 1] = prop.AssetKey
			end
			check(prop.AssetKey ~= nil and prop.AssetKey ~= "", "prop has asset key in " .. zone.ZoneId)
		end
	end
end
check(#propKeyList > 0, "layout produced prop keys")

-- Full pre-import availability: every manifest key plus the Rev3 hero reef file.
local allAvailable = {}
for _, key in ipairs(Manifest.Keys) do
	allAvailable[key] = true
end
allAvailable.Coral_ReefCluster_A = true
allAvailable.Coral_ReefCluster_A_LOD1 = true

local planDesktop = Builder.resolveTemplatePlan(propKeyList, allAvailable, "desktop")
local planMobile = Builder.resolveTemplatePlan(propKeyList, allAvailable, "mobile")
for _, key in ipairs(propKeyList) do
	check(planDesktop[key] ~= false and planDesktop[key] ~= nil, "desktop plan picks template for prop key " .. key)
	check(planMobile[key] ~= false and planMobile[key] ~= nil, "mobile plan picks template for prop key " .. key)
end
-- Alias + hero keys specifically resolve to the right physical template.
check(planDesktop.Coral_Fan_A == "Coral_SeaFan_A", "plan maps Coral_Fan_A prop to Coral_SeaFan_A template")
check(planDesktop.Anemone_A == "Anemone_Cluster_A", "plan maps Anemone_A prop to Anemone_Cluster_A template")
check(planDesktop.Sponge_Tube_A == "Sponge_TubeCluster_A", "plan maps Sponge_Tube_A prop to Sponge_TubeCluster_A template")
check(planDesktop.Wreck_Timber_A == "WreckTimber_A", "plan maps Wreck_Timber_A prop to WreckTimber_A template")
check(planDesktop.Wreck_Crate_A == "BrokenCrate_A", "plan maps Wreck_Crate_A prop to BrokenCrate_A template")
check(planDesktop.Wreck_Rope_A == "WreckRope_A", "plan maps Wreck_Rope_A prop to WreckRope_A template")
check(planDesktop.Coral_ReefCluster_A == "Coral_ReefCluster_A", "plan uses direct hero reef template")
-- Mobile prefers LOD1 where a variant exists.
if propKeys.ReefRock_Arch_A or propKeys.ReefRock_Shelf_A or propKeys.ReefRock_Boulder_A then
	local arch = propKeys.ReefRock_Arch_A and planMobile.ReefRock_Arch_A
		or propKeys.ReefRock_Shelf_A and planMobile.ReefRock_Shelf_A
		or planMobile.ReefRock_Boulder_A
	check(arch ~= nil and string.sub(arch, -5) == "_LOD1", "mobile plan prefers LOD1 variant for reef rocks (got " .. tostring(arch) .. ")")
end

-- Partial availability: present keys pick templates, absent keys fall back.
local partial = { ReefRock_Shelf_A = true, Coral_SeaFan_A = true, Coral_ReefCluster_A = true }
local partialPlan = Builder.resolveTemplatePlan({ "ReefRock_Shelf_A", "Coral_Fan_A", "Kelp_Cluster_A", "Coral_ReefCluster_A" }, partial, "desktop")
check(partialPlan.ReefRock_Shelf_A == "ReefRock_Shelf_A", "partial plan picks present rock template")
check(partialPlan.Coral_Fan_A == "Coral_SeaFan_A", "partial plan picks present alias template")
check(partialPlan.Kelp_Cluster_A == false, "partial plan marks missing kelp template false (procedural fallback)")
check(partialPlan.Coral_ReefCluster_A == "Coral_ReefCluster_A", "partial plan picks present hero template")

-- Layout is still deterministic and independent of asset availability.
local layoutDesktop2 = Builder.computeLayout({ seed = 424242, tier = "desktop" })
check(layoutDesktop2.Counts.Props == layoutDesktop.Counts.Props, "layout prop count unchanged by manifest helpers")
local firstA, firstB = layoutDesktop.Zones[1].Props[1], layoutDesktop2.Zones[1].Props[1]
check(firstA.AssetKey == firstB.AssetKey and firstA.X == firstB.X, "layout remains deterministic")

-- 6b. Template collection from a ReplicatedStorage-like folder ---------------
local function collectTemplateClones(root)
	local counts = {}
	for _, desc in ipairs(root:GetDescendants()) do
		local templateKey = desc:GetAttribute("TemplateKey")
		if type(templateKey) == "string" then
			counts[templateKey] = (counts[templateKey] or 0) + 1
		end
	end
	return counts
end

local fakeFolder = Instance.new("Folder")
fakeFolder.Name = "Underwater"
local fakeRock = Instance.new("Model")
fakeRock.Name = "ReefRock_Shelf_A"
local fakeRockPart = Instance.new("Part")
fakeRockPart.Name = "Body"
fakeRockPart.Parent = fakeRock
fakeRock.Parent = fakeFolder
local fakeFan = Instance.new("MeshPart")
fakeFan.Name = "Coral_SeaFan_A"
fakeFan.Parent = fakeFolder
local fakeKelp = Instance.new("Model")
fakeKelp.Name = "Kelp_Model"
local fakeKelpPart = Instance.new("Part")
fakeKelpPart.Name = "Blade"
fakeKelpPart.Parent = fakeKelp
fakeKelp:SetAttribute("AssetKey", "Kelp_Cluster_A")
fakeKelp.Parent = fakeFolder
local fakeJunk = Instance.new("Folder")
fakeJunk.Name = "NotATemplate"
fakeJunk.Parent = fakeFolder

local collected = Manifest.collectTemplates(fakeFolder)
check(collected.ReefRock_Shelf_A == fakeRock, "collectTemplates indexes Model by child name")
check(collected.Coral_SeaFan_A == fakeFan, "collectTemplates indexes MeshPart by child name")
check(collected.Kelp_Cluster_A == fakeKelp, "collectTemplates honours AssetKey attribute")
check(collected.NotATemplate == nil, "collectTemplates ignores non-template folders")
check(Manifest.countTemplates(collected) == 3, "countTemplates counts real template instances")

local lodTable = Instance.new("Model")
lodTable.Name = "LODHolder"
local collectedLod = Manifest.collectTemplates({
	ReefRock_Shelf_A = { template = fakeRock, lods = { [1] = lodTable } },
})
check(collectedLod.ReefRock_Shelf_A == fakeRock, "collectTemplates accepts { template } map")
check(collectedLod.ReefRock_Shelf_A_LOD1 == lodTable, "collectTemplates expands lods table to _LOD1 key")

local resolvedTemplates, resolvedFolder = Manifest.resolveTemplates({
	assetFolder = fakeFolder,
	assetTemplates = { Override_Model = fakeRock },
	autoDiscover = false,
})
check(resolvedFolder == fakeFolder, "resolveTemplates returns the resolved folder")
check(resolvedTemplates.ReefRock_Shelf_A == fakeRock, "resolveTemplates merges folder templates")
check(resolvedTemplates.Override_Model == fakeRock, "resolveTemplates merges explicit templates")

local folderBuildWs = Instance.new("Workspace")
local folderBuild = Builder.build(folderBuildWs, {
	parent = folderBuildWs,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "desktop",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = collected,
	assetFolder = fakeFolder,
})
local folderClones = collectTemplateClones(folderBuild)
check((folderClones.ReefRock_Shelf_A or 0) > 0, "builder clones template collected from folder")
check((folderClones.Coral_SeaFan_A or 0) > 0, "builder clones MeshPart template collected from folder")
check(folderBuild:GetAttribute("AssetReady_ReefRock_Shelf_A") == true, "folder template publishes AssetReady")
check(folderBuild:GetAttribute("AssetMissing_Kelp_Cluster_A") == false, "folder template satisfies alias kelp key")

-- Legacy-named template child (Coral_Fan_A) still satisfies the canonical key.
local legacyFolder = Instance.new("Folder")
legacyFolder.Name = "Underwater"
local legacyFan = fakeFan:Clone()
legacyFan.Name = "Coral_Fan_A"
legacyFan.Parent = legacyFolder
local legacyWs = Instance.new("Workspace")
local legacyBuild = Builder.build(legacyWs, {
	parent = legacyWs,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "desktop",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = {},
	assetFolder = legacyFolder,
})
local legacyClones = collectTemplateClones(legacyBuild)
check((legacyClones.Coral_Fan_A or 0) > 0, "builder clones legacy-named Coral_Fan_A template when canonical missing")
check(legacyBuild:GetAttribute("AssetReady_Coral_SeaFan_A") == true, "legacy-named template marks canonical AssetReady")
check(legacyBuild:GetAttribute("AssetMissing_Coral_SeaFan_A") == false, "legacy-named template clears canonical AssetMissing")

-- 7b. Real builder materialisation with pre-imported Model/MeshPart templates -
-- Uses @lune/roblox Instance to exercise UnderwaterHabitatBuilder.build:
--   * present templates are cloned instead of procedural clusters,
--   * clones are forced decorative (Anchored, no collision/query/touch),
--   * aliases resolve to canonical manifest template names,
--   * mobile uses the LOD1 variant while desktop uses the base template,
--   * missing templates fall back to procedural and publish AssetMissing_<key>.
local function makeRockTemplate(name)
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "RockBody"
	part.Anchored = false
	part.CanCollide = true
	part.CanTouch = true
	part.CanQuery = true
	part.CastShadow = true
	part.Massless = false
	part.Parent = model
	return model
end

local function assertDecorativeClone(propInst, label)
	local body = propInst
	if not propInst:IsA("BasePart") then
		body = propInst:FindFirstChildWhichIsA("BasePart", true)
	end
	check(body ~= nil, label .. " clone contains a BasePart")
	if body ~= nil then
		check(body.Anchored == true, label .. " clone Anchored")
		check(body.CanCollide == false, label .. " clone CanCollide=false")
		check(body.CanTouch == false, label .. " clone CanTouch=false")
		check(body.CanQuery == false, label .. " clone CanQuery=false")
		check(body.CastShadow == false, label .. " clone CastShadow=false")
		check(body.Massless == true, label .. " clone Massless=true")
		check(body:GetAttribute("Decorative") == true, label .. " BasePart Decorative attr")
	end
	check(propInst:GetAttribute("Decorative") == true, label .. " root Decorative attr")
end

local buildWorkspace = Instance.new("Workspace")
local templateFolder = Instance.new("Folder")
templateFolder.Name = "Underwater"

local rockBase = makeRockTemplate("ReefRock_Shelf_A")
local rockLod = makeRockTemplate("ReefRock_Shelf_A_LOD1")
local fanTemplate = Instance.new("MeshPart")
fanTemplate.Name = "Coral_SeaFan_A"

local desktopTemplates = {
	ReefRock_Shelf_A = rockBase,
	ReefRock_Shelf_A_LOD1 = rockLod,
	Coral_SeaFan_A = fanTemplate,
}
local desktopBuild = Builder.build(buildWorkspace, {
	parent = buildWorkspace,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "desktop",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = desktopTemplates,
	assetFolder = templateFolder,
})
check(desktopBuild ~= nil, "builder returns habitat model with templates present")
check(desktopBuild:GetAttribute("HabitatSource") == "mixed", "builder reports mixed source when some templates missing")
check((desktopBuild:GetAttribute("HabitatAssetProps") or 0) > 0, "builder clones pre-imported templates")
check((desktopBuild:GetAttribute("HabitatFallbackProps") or 0) > 0, "missing templates fall back to procedural clusters")
check(desktopBuild:GetAttribute("AssetReady_ReefRock_Shelf_A") == true, "AssetReady_ReefRock_Shelf_A true when template present")
check(desktopBuild:GetAttribute("AssetMissing_ReefRock_Shelf_A") == false, "AssetMissing_ReefRock_Shelf_A false when template present")
check(desktopBuild:GetAttribute("AssetReady_Coral_SeaFan_A") == true, "AssetReady_Coral_SeaFan_A true for alias template")
check(desktopBuild:GetAttribute("AssetReady_Kelp_Cluster_A") == false, "AssetReady_Kelp_Cluster_A false when absent")
check(desktopBuild:GetAttribute("AssetMissing_Kelp_Cluster_A") == true, "AssetMissing_Kelp_Cluster_A true when absent")
check(desktopBuild:GetAttribute("AssetReady_ReefRock_Shelf_A_LOD1") == true, "AssetReady LOD1 template reported separately")
check(buildWorkspace:GetAttribute("UnderwaterHabitatsBuilt") == true, "workspace built attr set")
check((buildWorkspace:GetAttribute("UnderwaterHabitatsTemplates") or 0) > 0, "workspace template usage attr set")

local desktopClones = collectTemplateClones(desktopBuild)
check((desktopClones.ReefRock_Shelf_A or 0) > 0, "desktop build clones base reef template")
check((desktopClones.Coral_SeaFan_A or 0) > 0, "desktop build clones alias coral template")
check((desktopClones.ReefRock_Shelf_A_LOD1 or 0) == 0, "desktop build does not use LOD1 when base exists")

local clonedProps = 0
for _, desc in ipairs(desktopBuild:GetDescendants()) do
	if desc:GetAttribute("TemplateKey") ~= nil and desc.Parent ~= nil and desc.Parent.Name == "Props" then
		clonedProps += 1
		assertDecorativeClone(desc, "desktop " .. desc.Name)
	end
end
check(clonedProps == (desktopBuild:GetAttribute("HabitatAssetProps") or 0), "all template props are decorative clones")

-- Mobile prefers LOD1 variant for the same pre-imported templates.
local mobileWorkspace = Instance.new("Workspace")
local mobileBuild = Builder.build(mobileWorkspace, {
	parent = mobileWorkspace,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "mobile",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = desktopTemplates,
	assetFolder = templateFolder,
})
check(mobileBuild ~= nil, "builder returns mobile habitat model")
local mobileClones = collectTemplateClones(mobileBuild)
check((mobileClones.ReefRock_Shelf_A_LOD1 or 0) > 0, "mobile build clones LOD1 variant for reef shelf")
check((mobileClones.ReefRock_Shelf_A or 0) == 0, "mobile build does not clone base when LOD1 exists")
check((mobileClones.Coral_SeaFan_A or 0) > 0, "mobile build still uses non-LOD coral template")
check((mobileBuild:GetAttribute("HabitatAssetLODVariants") or 0) > 0, "builder reports LOD variant usage")

-- Only LOD1 available: desktop still picks LOD1 as a fallback and marks base ready.
local lodOnlyWorkspace = Instance.new("Workspace")
local lodOnlyBuild = Builder.build(lodOnlyWorkspace, {
	parent = lodOnlyWorkspace,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "desktop",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = { ReefRock_Shelf_A_LOD1 = rockLod },
	assetFolder = templateFolder,
})
local lodOnlyClones = collectTemplateClones(lodOnlyBuild)
check((lodOnlyClones.ReefRock_Shelf_A_LOD1 or 0) > 0, "desktop falls back to LOD1 template when base missing")
check(lodOnlyBuild:GetAttribute("AssetReady_ReefRock_Shelf_A") == true, "base key ready when only LOD1 template exists")
check(lodOnlyBuild:GetAttribute("AssetReady_ReefRock_Shelf_A_LOD1") == true, "LOD1 key ready when only LOD1 template exists")
check(lodOnlyBuild:GetAttribute("AssetMissing_ReefRock_Shelf_A") == false, "base key not missing when LOD1 template covers it")

-- Procedural-only build (no templates) remains deterministic and marks all missing.
local procWorkspace = Instance.new("Workspace")
local procBuild = Builder.build(procWorkspace, {
	parent = procWorkspace,
	name = "Habitats",
	replace = true,
	seed = 424242,
	tier = "desktop",
	floorY = -150,
	meanWaterLevel = 0,
	manifest = Manifest,
	assetTemplates = {},
	assetFolder = templateFolder,
	autoDiscoverTemplates = false,
})
check(procBuild ~= nil, "procedural build succeeds without templates")
check(procBuild:GetAttribute("HabitatSource") == "procedural", "procedural fallback source reported")
check(procBuild:GetAttribute("HabitatAssetProps") == 0, "procedural build clones no templates")
check(procBuild:GetAttribute("AssetMissing_ReefRock_Shelf_A") == true, "procedural build publishes AssetMissing")
check(procBuild:GetAttribute("AssetReady_ReefRock_Shelf_A") == false, "procedural build publishes AssetReady=false")
check(procBuild:GetAttribute("PartCount") == desktopBuild:GetAttribute("PartCount") or procBuild:GetAttribute("PartCount") > 0, "procedural build still materialises parts")
check(procBuild:GetAttribute("RockCount") == desktopBuild:GetAttribute("RockCount"), "templates do not change deterministic layout counts")

-- 8. FishSchool template selection + LOD (pure) -------------------------------
local herringSp = FishSchool.Species.Herring
local codSp = FishSchool.Species.Cod
local anglerSp = FishSchool.Species.Angler
local allergen = { Fish_Herring_A = "tpl", Fish_Cod_A_LOD1 = "tpl", Fish_Angler_A = "tpl" }
local keyH, tplH = FishSchool.pickSpeciesTemplate(allergen, herringSp, 0)
check(keyH == "Fish_Herring_A" and tplH == "tpl", "fish template picks base model")
local keyC, tplC = FishSchool.pickSpeciesTemplate(allergen, codSp, 1)
check(keyC == "Fish_Cod_A_LOD1" and tplC == "tpl", "mobile fish template picks LOD1 variant")
local keyC2, tplC2 = FishSchool.pickSpeciesTemplate(allergen, codSp, 0)
check(keyC2 == "Fish_Cod_A_LOD1" and tplC2 == "tpl", "desktop fish template falls back to LOD1 when base missing")
local keyA, tplA = FishSchool.pickSpeciesTemplate(allergen, anglerSp, 0)
check(keyA == "Fish_Angler_A" and tplA == "tpl", "angler alias resolves Fish_Angler_A template")
local keyMissing, tplMissing = FishSchool.pickSpeciesTemplate({}, herringSp, 0)
check(keyMissing == nil and tplMissing == nil, "missing fish template returns nil (procedural fallback)")
local keyUnknown, tplUnknown = FishSchool.pickSpeciesTemplate({ Fish_ReefFish_A = "tpl" }, FishSchool.Species.ReefFish, 0)
check(keyUnknown == "Fish_ReefFish_A" and tplUnknown == "tpl", "manifested reef species picks direct template")

local fishCandidatesDesktop = FishSchool.getTemplateCandidates("Fish_Ling_A", 0)
check(fishCandidatesDesktop[1] == "Fish_Ling_A" and fishCandidatesDesktop[2] == "Fish_Ling_A_LOD1", "fish desktop candidates base then LOD1")
local fishCandidatesMobile = FishSchool.getTemplateCandidates("Fish_Ling_A", 1)
check(fishCandidatesMobile[1] == "Fish_Ling_A_LOD1" and fishCandidatesMobile[2] == "Fish_Ling_A", "fish mobile candidates LOD1 then base")

-- 8b. FishSchool.buildVisual with a pre-imported fish Model template ----------
local schoolParent = Instance.new("Folder")
local fishTemplate = Instance.new("Model")
fishTemplate.Name = "Fish_Herring_A"
local fishBody = Instance.new("Part")
fishBody.Name = "Body"
fishBody.Anchored = false
fishBody.CanCollide = true
fishBody.Parent = fishTemplate

local templateSchool = FishSchool.new({ species = "Herring", seed = 77, count = 3, home = Vector3.new(0, -20, 0) })
local templateVisual = templateSchool:buildVisual(schoolParent, Manifest, nil, { Fish_Herring_A = fishTemplate }, { tier = "Desktop" })
check(templateVisual ~= nil and templateVisual.mode == "Template", "fish buildVisual uses pre-imported Model template")
check(templateVisual.usedTemplate == 3 and #templateVisual.parts == 3, "fish buildVisual clones one template per fish")
check(templateVisual.templateKey == "Fish_Herring_A" and templateVisual.assetKey == "Fish_Herring_A", "fish visual records template + manifest key")
check(templateVisual.assetReady == true, "fish visual reports template ready")
check(templateVisual.parts[1]:IsA("Model"), "fish template clone stays a Model")
check(templateVisual.parts[1]:GetAttribute("Decorative") == true, "fish template clone root Decorative attr")
local fishCloneBody = templateVisual.parts[1]:FindFirstChildWhichIsA("BasePart", true)
check(fishCloneBody ~= nil, "fish template clone contains BasePart")
if fishCloneBody ~= nil then
	check(fishCloneBody.Anchored == true and fishCloneBody.CanCollide == false, "fish template body forced decorative + anchored")
	check(fishCloneBody.CanTouch == false and fishCloneBody.CanQuery == false and fishCloneBody.CastShadow == false, "fish template body non-interactive")
end
templateSchool:destroyVisual(nil)
check(#schoolParent:GetChildren() == 0, "fish destroyVisual cleans up template clones")

-- Mobile LOD1 preference for fish templates.
local lodSchool = FishSchool.new({ species = "Cod", seed = 78, count = 2, home = Vector3.new(0, -30, 0) })
local lodTemplate = Instance.new("Model")
lodTemplate.Name = "Fish_Cod_A_LOD1"
local lodBody = Instance.new("Part")
lodBody.Parent = lodTemplate
local lodVisual = lodSchool:buildVisual(schoolParent, Manifest, nil, { Fish_Cod_A = fishTemplate, Fish_Cod_A_LOD1 = lodTemplate }, { tier = "Mobile" })
check(lodVisual ~= nil and lodVisual.templateKey == "Fish_Cod_A_LOD1", "mobile fish visual prefers LOD1 template")
check(lodVisual.assetKey == "Fish_Cod_A", "LOD1 fish visual reports base logical key for QA")
lodSchool:destroyVisual(nil)

-- Missing fish template falls back to procedural wedge and reports not ready.
local procSchool = FishSchool.new({ species = "Cod", seed = 79, count = 2, home = Vector3.new(0, -30, 0) })
local procVisual = procSchool:buildVisual(schoolParent, Manifest, nil, {}, { tier = "Desktop" })
check(procVisual ~= nil and procVisual.mode == "ProceduralWedge", "missing fish template uses procedural wedge fallback")
check(procVisual.assetReady == false and procVisual.assetKey == "Fish_Cod_A", "procedural fish visual reports missing asset key")
check(procVisual.parts[1]:IsA("Part"), "procedural fish visual is a Part")
procSchool.Visible = true
procSchool:updateVisual(1.0)
check(procVisual.parts[1].CFrame ~= nil, "procedural fish updateVisual moves parts")
procSchool:destroyVisual(nil)

-- 9. Config keys all map to known manifest logical keys ----------------------
local customMarineKeys = {
	Coral_ReefCluster_A = true,
	Fish_ReefFish_A = true,
	Fish_LongBass_A = true,
	Fish_LargemouthBass_A = true,
	Fish_Koi_A = true,
}
for _, key in ipairs(Config.allAssetKeys()) do
	local resolved = Manifest.resolveKey(key)
	check(resolved ~= nil, "config key " .. key .. " resolves to a manifest key")
	if resolved ~= nil then
		check(Manifest.Assets[resolved].logical == true, "config key " .. key .. " resolves to logical manifest key " .. resolved)
	end
end
for key in pairs(customMarineKeys) do
	check(Manifest.resolveKey(key) == key, "custom marine key is manifested: " .. key)
	check(Manifest.Assets[key].logical == true, "custom marine key is logical: " .. key)
end
check(Manifest.Assets.Coral_ReefCluster_A.category == "coral", "Coral_ReefCluster_A is coral")
check(Manifest.Assets.Fish_ReefFish_A.category == "fauna", "Fish_ReefFish_A is fauna")
check(Manifest.Assets.Fish_Koi_A.category == "fauna", "Fish_Koi_A is fauna")
check(Manifest.Assets.Fish_LongBass_A.category == "fauna", "Fish_LongBass_A is fauna")
check(Manifest.Assets.Fish_LargemouthBass_A.category == "fauna", "Fish_LargemouthBass_A is fauna")
check(Manifest.Assets.FishingRod_Basic_A ~= nil and Manifest.Assets.FishingRod_Basic_A.category == "equipment", "FishingRod_Basic_A is equipment")
for _, baseKey in ipairs({ "Coral_ReefCluster_A", "Fish_Koi_A", "Fish_LongBass_A", "Fish_LargemouthBass_A", "Fish_ReefFish_A", "FishingRod_Basic_A" }) do
	local variants = Manifest.getVariants(baseKey)
	check(#variants > 0, "custom marine key exposes LOD variants: " .. baseKey)
	check(Manifest.getTemplateCandidates(baseKey, "mobile")[1] == variants[#variants], "mobile prefers highest LOD template for " .. baseKey)
	check(Manifest.getTemplateCandidates(baseKey, "desktop")[1] == baseKey, "desktop prefers base template for " .. baseKey)
end
check(#Manifest.getVariants("Fish_Koi_A") == 2, "Fish_Koi_A has LOD1 + LOD2")
check(#Manifest.getVariants("Fish_LongBass_A") == 2, "Fish_LongBass_A has LOD1 + LOD2")
check(#Manifest.getVariants("Fish_LargemouthBass_A") == 2, "Fish_LargemouthBass_A has LOD1 + LOD2")
check(#Manifest.getVariants("Fish_ReefFish_A") == 2, "Fish_ReefFish_A has LOD1 + LOD2")
check(#Manifest.getVariants("Coral_ReefCluster_A") == 1, "Coral_ReefCluster_A has LOD1")
check(#Manifest.getVariants("FishingRod_Basic_A") == 1, "FishingRod_Basic_A has LOD1")

print(string.format("Underwater manifest checks: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d underwater manifest check(s) failed", failed))
end
print("\nALL UNDERWATER MANIFEST CHECKS PASSED")
