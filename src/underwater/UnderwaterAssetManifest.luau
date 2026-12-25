--!nonstrict
--[[
	UnderwaterAssetManifest
	Generated from assets/models/underwater/asset_manifest.json (31 logical keys / 50 GLBs).
	DO NOT hand-edit metadata; regenerate from the JSON manifest.

	Faithful runtime view of the manifest:
	  - Every manifest key (logical keys + LOD variants) maps to its metadata.
	  - templatePath points at the pre-imported Model/MeshPart template under
	    ReplicatedStorage.TempestTideAssets.Underwater.<key>.
	  - assetId mirrors the manifest (null -> nil, status = "pending"); an entry
	    with a real uploaded Model id reports status = "uploaded".
	  - meshId is only emitted when the source manifest provides one (never
	    invented; assetId and meshId are never mixed).

	Helper functions are safe to require from pure Lune tests: no Roblox
	globals are touched until findTemplateFolder / resolveTemplates is called.
]]

local UnderwaterAssetManifest = {}

UnderwaterAssetManifest.SourceManifest = "assets/models/underwater/asset_manifest.json"
UnderwaterAssetManifest.Generator = "blender/underwater/build_underwater_assets.py"
UnderwaterAssetManifest.GeneratedUtc = "2026-12-23T15:19:43Z"
UnderwaterAssetManifest.Units = "studs"
UnderwaterAssetManifest.LogicalKeyCount = 31
UnderwaterAssetManifest.FileCount = 50
UnderwaterAssetManifest.UploadedAssetIdsAvailable = true
UnderwaterAssetManifest.UploadedAssetIdCount = 1
UnderwaterAssetManifest.Status = "partial"
UnderwaterAssetManifest.TemplateRoot = "ReplicatedStorage.TempestTideAssets.Underwater"
UnderwaterAssetManifest.TemplateRootParts = { "ReplicatedStorage", "TempestTideAssets", "Underwater" }
UnderwaterAssetManifest.Categories = { "reef", "coral", "kelp", "fauna", "wreck", "equipment" }
UnderwaterAssetManifest.Pivots = {
	base = "grounded on min Y = 0, XY bbox centred on origin",
	centre = "bbox centred on origin",
}

UnderwaterAssetManifest.LogicalKeys = {
	"Anemone_Cluster_A",
	"BrokenCrate_A",
	"Coral_Branching_A",
	"Coral_Branching_B",
	"Coral_Mound_A",
	"Coral_ReefCluster_A",
	"Coral_SeaFan_A",
	"Crab_A",
	"Fish_Angler_A",
	"Fish_Cod_A",
	"Fish_Herring_A",
	"Fish_Koi_A",
	"Fish_LargemouthBass_A",
	"Fish_Ling_A",
	"Fish_LongBass_A",
	"Fish_Mackerel_A",
	"Fish_ReefFish_A",
	"FishingRod_Basic_A",
	"Kelp_Blade_Single",
	"Kelp_Cluster_A",
	"Kelp_Cluster_B",
	"Lobster_A",
	"ReefRock_Arch_A",
	"ReefRock_Boulder_A",
	"ReefRock_Shelf_A",
	"ReefRock_Shelf_B",
	"ShellCluster_A",
	"Sponge_TubeCluster_A",
	"Urchin_Cluster_A",
	"WreckRope_A",
	"WreckTimber_A",
}
UnderwaterAssetManifest.VariantKeys = {
	"Coral_ReefCluster_A_LOD1",
	"Fish_Angler_A_LOD1",
	"Fish_Cod_A_LOD1",
	"Fish_Herring_A_LOD1",
	"Fish_Koi_A_LOD1",
	"Fish_Koi_A_LOD2",
	"Fish_LargemouthBass_A_LOD1",
	"Fish_LargemouthBass_A_LOD2",
	"Fish_Ling_A_LOD1",
	"Fish_LongBass_A_LOD1",
	"Fish_LongBass_A_LOD2",
	"Fish_Mackerel_A_LOD1",
	"Fish_ReefFish_A_LOD1",
	"Fish_ReefFish_A_LOD2",
	"FishingRod_Basic_A_LOD1",
	"ReefRock_Arch_A_LOD1",
	"ReefRock_Boulder_A_LOD1",
	"ReefRock_Shelf_A_LOD1",
	"ReefRock_Shelf_B_LOD1",
}
UnderwaterAssetManifest.Keys = {
	"Anemone_Cluster_A",
	"BrokenCrate_A",
	"Coral_Branching_A",
	"Coral_Branching_B",
	"Coral_Mound_A",
	"Coral_ReefCluster_A",
	"Coral_ReefCluster_A_LOD1",
	"Coral_SeaFan_A",
	"Crab_A",
	"Fish_Angler_A",
	"Fish_Angler_A_LOD1",
	"Fish_Cod_A",
	"Fish_Cod_A_LOD1",
	"Fish_Herring_A",
	"Fish_Herring_A_LOD1",
	"Fish_Koi_A",
	"Fish_Koi_A_LOD1",
	"Fish_Koi_A_LOD2",
	"Fish_LargemouthBass_A",
	"Fish_LargemouthBass_A_LOD1",
	"Fish_LargemouthBass_A_LOD2",
	"Fish_Ling_A",
	"Fish_Ling_A_LOD1",
	"Fish_LongBass_A",
	"Fish_LongBass_A_LOD1",
	"Fish_LongBass_A_LOD2",
	"Fish_Mackerel_A",
	"Fish_Mackerel_A_LOD1",
	"Fish_ReefFish_A",
	"Fish_ReefFish_A_LOD1",
	"Fish_ReefFish_A_LOD2",
	"FishingRod_Basic_A",
	"FishingRod_Basic_A_LOD1",
	"Kelp_Blade_Single",
	"Kelp_Cluster_A",
	"Kelp_Cluster_B",
	"Lobster_A",
	"ReefRock_Arch_A",
	"ReefRock_Arch_A_LOD1",
	"ReefRock_Boulder_A",
	"ReefRock_Boulder_A_LOD1",
	"ReefRock_Shelf_A",
	"ReefRock_Shelf_A_LOD1",
	"ReefRock_Shelf_B",
	"ReefRock_Shelf_B_LOD1",
	"ShellCluster_A",
	"Sponge_TubeCluster_A",
	"Urchin_Cluster_A",
	"WreckRope_A",
	"WreckTimber_A",
}

-- Legacy logical-key aliases used by UnderwaterConfig/UnderwaterFishSchool and
-- the existing names in docs. They only redirect lookups; no IDs are invented.
UnderwaterAssetManifest.Aliases = {
	Anemone_A = "Anemone_Cluster_A",
	Coral_Fan_A = "Coral_SeaFan_A",
	Sponge_Tube_A = "Sponge_TubeCluster_A",
	Wreck_Timber_A = "WreckTimber_A",
	Wreck_Crate_A = "BrokenCrate_A",
	Wreck_Rope_A = "WreckRope_A",
	Fish_Anglerfish_A = "Fish_Angler_A",
}

-- Keys with a real uploaded Roblox Model assetId in the manifest.
UnderwaterAssetManifest.UploadedAssetIds = {
	FishingRod_Basic_A = 81466539814810,
}

UnderwaterAssetManifest.Assets = {
	Anemone_Cluster_A = {
		key = "Anemone_Cluster_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Anemone_Cluster_A.glb",
		dimensions = {
			x = 3.504,
			y = 2.05,
			z = 2.711,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "anemone" },
		textures = {
			albedo = { "textures/anemone_albedo.png" },
			normal = { "textures/anemone_normal.png" },
			roughness = { "textures/anemone_roughness.png" },
		},
		triangles = 2640,
		vertices = 1410,
		glbBytes = 250368,
		sha256 = "df0ff66deeec6bbf",
		assetId = nil,
		lods = {
			["0"] = "coral/Anemone_Cluster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Anemone_Cluster_A",
		status = "pending",
	},
	BrokenCrate_A = {
		key = "BrokenCrate_A",
		lod = 0,
		logical = true,
		category = "wreck",
		file = "wreck/BrokenCrate_A.glb",
		dimensions = {
			x = 3.429,
			y = 2.807,
			z = 3.761,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "crate" },
		textures = {
			albedo = { "textures/crate_albedo.png" },
			normal = { "textures/crate_normal.png" },
			roughness = { "textures/crate_roughness.png" },
		},
		triangles = 616,
		vertices = 336,
		glbBytes = 262300,
		sha256 = "eaa45f5fe32567bf",
		assetId = nil,
		lods = {
			["0"] = "wreck/BrokenCrate_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.BrokenCrate_A",
		status = "pending",
	},
	Coral_Branching_A = {
		key = "Coral_Branching_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Coral_Branching_A.glb",
		dimensions = {
			x = 2.808,
			y = 3.331,
			z = 2.943,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_branch" },
		textures = {
			albedo = { "textures/coral_branch_albedo.png" },
			normal = { "textures/coral_branch_normal.png" },
			roughness = { "textures/coral_branch_roughness.png" },
		},
		triangles = 968,
		vertices = 554,
		glbBytes = 299636,
		sha256 = "5ba902d7e6121aa2",
		assetId = nil,
		lods = {
			["0"] = "coral/Coral_Branching_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_Branching_A",
		status = "pending",
	},
	Coral_Branching_B = {
		key = "Coral_Branching_B",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Coral_Branching_B.glb",
		dimensions = {
			x = 3.832,
			y = 3.711,
			z = 4.404,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_branch" },
		textures = {
			albedo = { "textures/coral_branch_albedo.png" },
			normal = { "textures/coral_branch_normal.png" },
			roughness = { "textures/coral_branch_roughness.png" },
		},
		triangles = 1256,
		vertices = 720,
		glbBytes = 313556,
		sha256 = "66398f1b14f995e0",
		assetId = nil,
		lods = {
			["0"] = "coral/Coral_Branching_B.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_Branching_B",
		status = "pending",
	},
	Coral_Mound_A = {
		key = "Coral_Mound_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Coral_Mound_A.glb",
		dimensions = {
			x = 5.473,
			y = 3.019,
			z = 4.602,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_mound" },
		textures = {
			albedo = { "textures/coral_mound_albedo.png" },
			normal = { "textures/coral_mound_normal.png" },
			roughness = { "textures/coral_mound_roughness.png" },
		},
		triangles = 480,
		vertices = 246,
		glbBytes = 222800,
		sha256 = "3a06a779a27ab4b7",
		assetId = nil,
		lods = {
			["0"] = "coral/Coral_Mound_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_Mound_A",
		status = "pending",
	},
	Coral_ReefCluster_A = {
		key = "Coral_ReefCluster_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Coral_ReefCluster_A.glb",
		dimensions = {
			x = 14.404,
			y = 16.16,
			z = 12.38,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_reefcluster" },
		textures = {
			albedo = { "textures/custom/coral_reefcluster_a_albedo.jpg" },
			normal = { "textures/custom/coral_reefcluster_a_normal.png" },
		},
		triangles = 5200,
		vertices = 9766,
		glbBytes = 2498292,
		sha256 = "9680a855316e5cd6",
		assetId = nil,
		lod1File = "coral/Coral_ReefCluster_A_LOD1.glb",
		lods = {
			["0"] = "coral/Coral_ReefCluster_A.glb",
			["1"] = "coral/Coral_ReefCluster_A_LOD1.glb",
		},
		variantKeys = { "Coral_ReefCluster_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_ReefCluster_A",
		status = "pending",
	},
	Coral_ReefCluster_A_LOD1 = {
		key = "Coral_ReefCluster_A_LOD1",
		lod = 1,
		baseKey = "Coral_ReefCluster_A",
		logical = false,
		category = "coral",
		file = "coral/Coral_ReefCluster_A_LOD1.glb",
		dimensions = {
			x = 14.404,
			y = 15.655,
			z = 12.118,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_reefcluster" },
		textures = {
			albedo = { "textures/custom/coral_reefcluster_a_lod1_albedo.jpg" },
			normal = { "textures/custom/coral_reefcluster_a_lod1_normal.png" },
		},
		triangles = 1600,
		vertices = 3181,
		glbBytes = 742112,
		sha256 = "58e8871c4c419029",
		assetId = nil,
		lods = {
			["0"] = "coral/Coral_ReefCluster_A.glb",
			["1"] = "coral/Coral_ReefCluster_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_ReefCluster_A_LOD1",
		status = "pending",
	},
	Coral_SeaFan_A = {
		key = "Coral_SeaFan_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Coral_SeaFan_A.glb",
		dimensions = {
			x = 5.142,
			y = 5.27,
			z = 0.898,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "coral_fan" },
		textures = {
			albedo = { "textures/coral_fan_albedo.png" },
			normal = { "textures/coral_fan_normal.png" },
			roughness = { "textures/coral_fan_roughness.png" },
		},
		triangles = 1832,
		vertices = 1058,
		glbBytes = 293424,
		sha256 = "1180dec79718df8e",
		assetId = nil,
		lods = {
			["0"] = "coral/Coral_SeaFan_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Coral_SeaFan_A",
		status = "pending",
	},
	Crab_A = {
		key = "Crab_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Crab_A.glb",
		dimensions = {
			x = 3.183,
			y = 1.058,
			z = 2.27,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "chitin_crab", "eye" },
		textures = {
			albedo = { "textures/chitin_crab_albedo.png" },
			normal = { "textures/chitin_crab_normal.png" },
			roughness = { "textures/chitin_crab_roughness.png" },
		},
		triangles = 1484,
		vertices = 776,
		glbBytes = 244496,
		sha256 = "e30424850f8f9d19",
		assetId = nil,
		lods = {
			["0"] = "fauna/Crab_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Crab_A",
		status = "pending",
	},
	Fish_Angler_A = {
		key = "Fish_Angler_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Angler_A.glb",
		dimensions = {
			x = 1.486,
			y = 1.484,
			z = 2.306,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_angler", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_angler_albedo.png" },
			normal = { "textures/fish_angler_normal.png" },
			roughness = { "textures/fish_angler_roughness.png" },
		},
		triangles = 424,
		vertices = 236,
		glbBytes = 190564,
		sha256 = "a551c13abb3afbae",
		assetId = nil,
		lod1File = "fauna/Fish_Angler_A_LOD1.glb",
		lods = {
			["0"] = "fauna/Fish_Angler_A.glb",
			["1"] = "fauna/Fish_Angler_A_LOD1.glb",
		},
		variantKeys = { "Fish_Angler_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Angler_A",
		status = "pending",
	},
	Fish_Angler_A_LOD1 = {
		key = "Fish_Angler_A_LOD1",
		lod = 1,
		baseKey = "Fish_Angler_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Angler_A_LOD1.glb",
		dimensions = {
			x = 0.695,
			y = 1.153,
			z = 2.2,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_angler", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_angler_albedo.png" },
			normal = { "textures/fish_angler_normal.png" },
			roughness = { "textures/fish_angler_roughness.png" },
		},
		triangles = 104,
		vertices = 62,
		glbBytes = 175920,
		sha256 = "f849b1814fed3af6",
		assetId = nil,
		lods = {
			["1"] = "fauna/Fish_Angler_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Angler_A_LOD1",
		status = "pending",
	},
	Fish_Cod_A = {
		key = "Fish_Cod_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Cod_A.glb",
		dimensions = {
			x = 1.54,
			y = 1.254,
			z = 2.6,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_cod", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_cod_albedo.png" },
			normal = { "textures/fish_cod_normal.png" },
			roughness = { "textures/fish_cod_roughness.png" },
		},
		triangles = 360,
		vertices = 204,
		glbBytes = 200020,
		sha256 = "806255f26b20e5af",
		assetId = nil,
		lod1File = "fauna/Fish_Cod_A_LOD1.glb",
		lods = {
			["0"] = "fauna/Fish_Cod_A.glb",
			["1"] = "fauna/Fish_Cod_A_LOD1.glb",
		},
		variantKeys = { "Fish_Cod_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Cod_A",
		status = "pending",
	},
	Fish_Cod_A_LOD1 = {
		key = "Fish_Cod_A_LOD1",
		lod = 1,
		baseKey = "Fish_Cod_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Cod_A_LOD1.glb",
		dimensions = {
			x = 0.606,
			y = 1.254,
			z = 2.6,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_cod", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_cod_albedo.png" },
			normal = { "textures/fish_cod_normal.png" },
			roughness = { "textures/fish_cod_roughness.png" },
		},
		triangles = 120,
		vertices = 74,
		glbBytes = 190308,
		sha256 = "dd53556426a1a733",
		assetId = nil,
		lods = {
			["1"] = "fauna/Fish_Cod_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Cod_A_LOD1",
		status = "pending",
	},
	Fish_Herring_A = {
		key = "Fish_Herring_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Herring_A.glb",
		dimensions = {
			x = 0.831,
			y = 0.646,
			z = 1.6,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_herring", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_herring_albedo.png" },
			normal = { "textures/fish_herring_normal.png" },
			roughness = { "textures/fish_herring_roughness.png" },
		},
		triangles = 320,
		vertices = 178,
		glbBytes = 238632,
		sha256 = "16fa62790cae0e25",
		assetId = nil,
		lod1File = "fauna/Fish_Herring_A_LOD1.glb",
		lods = {
			["0"] = "fauna/Fish_Herring_A.glb",
			["1"] = "fauna/Fish_Herring_A_LOD1.glb",
		},
		variantKeys = { "Fish_Herring_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Herring_A",
		status = "pending",
	},
	Fish_Herring_A_LOD1 = {
		key = "Fish_Herring_A_LOD1",
		lod = 1,
		baseKey = "Fish_Herring_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Herring_A_LOD1.glb",
		dimensions = {
			x = 0.23,
			y = 0.646,
			z = 1.6,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_herring", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_herring_albedo.png" },
			normal = { "textures/fish_herring_normal.png" },
			roughness = { "textures/fish_herring_roughness.png" },
		},
		triangles = 104,
		vertices = 62,
		glbBytes = 229772,
		sha256 = "f2a05b89120e1580",
		assetId = nil,
		lods = {
			["1"] = "fauna/Fish_Herring_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Herring_A_LOD1",
		status = "pending",
	},
	Fish_Koi_A = {
		key = "Fish_Koi_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Koi_A.glb",
		dimensions = {
			x = 1.969,
			y = 3.881,
			z = 3.004,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_koi" },
		textures = {
			albedo = { "textures/custom/fish_koi_a_albedo.jpg" },
			normal = { "textures/custom/fish_koi_a_normal.png" },
		},
		triangles = 3400,
		vertices = 6312,
		glbBytes = 1923892,
		sha256 = "b9f96ccdb0c35022",
		assetId = nil,
		lod1File = "fauna/Fish_Koi_A_LOD1.glb",
		lod2File = "fauna/Fish_Koi_A_LOD2.glb",
		lods = {
			["0"] = "fauna/Fish_Koi_A.glb",
			["1"] = "fauna/Fish_Koi_A_LOD1.glb",
			["2"] = "fauna/Fish_Koi_A_LOD2.glb",
		},
		variantKeys = { "Fish_Koi_A_LOD1", "Fish_Koi_A_LOD2" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Koi_A",
		status = "pending",
	},
	Fish_Koi_A_LOD1 = {
		key = "Fish_Koi_A_LOD1",
		lod = 1,
		baseKey = "Fish_Koi_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Koi_A_LOD1.glb",
		dimensions = {
			x = 2.101,
			y = 3.849,
			z = 3.033,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_koi" },
		textures = {
			albedo = { "textures/custom/fish_koi_a_lod1_albedo.jpg" },
			normal = { "textures/custom/fish_koi_a_lod1_normal.png" },
		},
		triangles = 1000,
		vertices = 1971,
		glbBytes = 577864,
		sha256 = "61c7388869b75b52",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_Koi_A.glb",
			["1"] = "fauna/Fish_Koi_A_LOD1.glb",
			["2"] = "fauna/Fish_Koi_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Koi_A_LOD1",
		status = "pending",
	},
	Fish_Koi_A_LOD2 = {
		key = "Fish_Koi_A_LOD2",
		lod = 2,
		baseKey = "Fish_Koi_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Koi_A_LOD2.glb",
		dimensions = {
			x = 1.967,
			y = 4.002,
			z = 2.883,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_koi" },
		textures = {
			albedo = { "textures/custom/fish_koi_a_lod2_albedo.jpg" },
			normal = { "textures/custom/fish_koi_a_lod2_normal.png" },
		},
		triangles = 240,
		vertices = 524,
		glbBytes = 170792,
		sha256 = "a4bbc21e91267446",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_Koi_A.glb",
			["1"] = "fauna/Fish_Koi_A_LOD1.glb",
			["2"] = "fauna/Fish_Koi_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Koi_A_LOD2",
		status = "pending",
	},
	Fish_LargemouthBass_A = {
		key = "Fish_LargemouthBass_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_LargemouthBass_A.glb",
		dimensions = {
			x = 1.678,
			y = 2.106,
			z = 4.204,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_largemouthbass" },
		textures = {
			albedo = { "textures/custom/fish_largemouthbass_a_albedo.jpg" },
			normal = { "textures/custom/fish_largemouthbass_a_normal.png" },
		},
		triangles = 4200,
		vertices = 5881,
		glbBytes = 2253636,
		sha256 = "28c5145fe366bddf",
		assetId = nil,
		lod1File = "fauna/Fish_LargemouthBass_A_LOD1.glb",
		lod2File = "fauna/Fish_LargemouthBass_A_LOD2.glb",
		lods = {
			["0"] = "fauna/Fish_LargemouthBass_A.glb",
			["1"] = "fauna/Fish_LargemouthBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LargemouthBass_A_LOD2.glb",
		},
		variantKeys = { "Fish_LargemouthBass_A_LOD1", "Fish_LargemouthBass_A_LOD2" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LargemouthBass_A",
		status = "pending",
	},
	Fish_LargemouthBass_A_LOD1 = {
		key = "Fish_LargemouthBass_A_LOD1",
		lod = 1,
		baseKey = "Fish_LargemouthBass_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_LargemouthBass_A_LOD1.glb",
		dimensions = {
			x = 1.663,
			y = 2.099,
			z = 3.99,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_largemouthbass" },
		textures = {
			albedo = { "textures/custom/fish_largemouthbass_a_lod1_albedo.jpg" },
			normal = { "textures/custom/fish_largemouthbass_a_lod1_normal.png" },
		},
		triangles = 1100,
		vertices = 1656,
		glbBytes = 662208,
		sha256 = "557cfcb7e389de65",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_LargemouthBass_A.glb",
			["1"] = "fauna/Fish_LargemouthBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LargemouthBass_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LargemouthBass_A_LOD1",
		status = "pending",
	},
	Fish_LargemouthBass_A_LOD2 = {
		key = "Fish_LargemouthBass_A_LOD2",
		lod = 2,
		baseKey = "Fish_LargemouthBass_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_LargemouthBass_A_LOD2.glb",
		dimensions = {
			x = 1.608,
			y = 2.017,
			z = 3.878,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_largemouthbass" },
		textures = {
			albedo = { "textures/custom/fish_largemouthbass_a_lod2_albedo.jpg" },
			normal = { "textures/custom/fish_largemouthbass_a_lod2_normal.png" },
		},
		triangles = 279,
		vertices = 595,
		glbBytes = 193188,
		sha256 = "4107686d8bbbcd01",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_LargemouthBass_A.glb",
			["1"] = "fauna/Fish_LargemouthBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LargemouthBass_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LargemouthBass_A_LOD2",
		status = "pending",
	},
	Fish_Ling_A = {
		key = "Fish_Ling_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Ling_A.glb",
		dimensions = {
			x = 1.744,
			y = 1.06,
			z = 3.2,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_ling", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_ling_albedo.png" },
			normal = { "textures/fish_ling_normal.png" },
			roughness = { "textures/fish_ling_roughness.png" },
		},
		triangles = 328,
		vertices = 184,
		glbBytes = 200796,
		sha256 = "dad42596ebbfcec4",
		assetId = nil,
		lod1File = "fauna/Fish_Ling_A_LOD1.glb",
		lods = {
			["0"] = "fauna/Fish_Ling_A.glb",
			["1"] = "fauna/Fish_Ling_A_LOD1.glb",
		},
		variantKeys = { "Fish_Ling_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Ling_A",
		status = "pending",
	},
	Fish_Ling_A_LOD1 = {
		key = "Fish_Ling_A_LOD1",
		lod = 1,
		baseKey = "Fish_Ling_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Ling_A_LOD1.glb",
		dimensions = {
			x = 0.53,
			y = 1.025,
			z = 3.2,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_ling", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_ling_albedo.png" },
			normal = { "textures/fish_ling_normal.png" },
			roughness = { "textures/fish_ling_roughness.png" },
		},
		triangles = 112,
		vertices = 68,
		glbBytes = 191932,
		sha256 = "073d8724b7ff53c8",
		assetId = nil,
		lods = {
			["1"] = "fauna/Fish_Ling_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Ling_A_LOD1",
		status = "pending",
	},
	Fish_LongBass_A = {
		key = "Fish_LongBass_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_LongBass_A.glb",
		dimensions = {
			x = 1.143,
			y = 2.549,
			z = 4.499,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_longbass" },
		textures = {
			albedo = { "textures/custom/fish_longbass_a_albedo.jpg" },
			normal = { "textures/custom/fish_longbass_a_normal.png" },
		},
		triangles = 3600,
		vertices = 4938,
		glbBytes = 2104384,
		sha256 = "e5707b84325d097f",
		assetId = nil,
		lod1File = "fauna/Fish_LongBass_A_LOD1.glb",
		lod2File = "fauna/Fish_LongBass_A_LOD2.glb",
		lods = {
			["0"] = "fauna/Fish_LongBass_A.glb",
			["1"] = "fauna/Fish_LongBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LongBass_A_LOD2.glb",
		},
		variantKeys = { "Fish_LongBass_A_LOD1", "Fish_LongBass_A_LOD2" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LongBass_A",
		status = "pending",
	},
	Fish_LongBass_A_LOD1 = {
		key = "Fish_LongBass_A_LOD1",
		lod = 1,
		baseKey = "Fish_LongBass_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_LongBass_A_LOD1.glb",
		dimensions = {
			x = 1.153,
			y = 2.516,
			z = 4.327,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_longbass" },
		textures = {
			albedo = { "textures/custom/fish_longbass_a_lod1_albedo.jpg" },
			normal = { "textures/custom/fish_longbass_a_lod1_normal.png" },
		},
		triangles = 1000,
		vertices = 1422,
		glbBytes = 626584,
		sha256 = "2dea8bdf9dfb678e",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_LongBass_A.glb",
			["1"] = "fauna/Fish_LongBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LongBass_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LongBass_A_LOD1",
		status = "pending",
	},
	Fish_LongBass_A_LOD2 = {
		key = "Fish_LongBass_A_LOD2",
		lod = 2,
		baseKey = "Fish_LongBass_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_LongBass_A_LOD2.glb",
		dimensions = {
			x = 1.233,
			y = 2.473,
			z = 3.861,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_longbass" },
		textures = {
			albedo = { "textures/custom/fish_longbass_a_lod2_albedo.jpg" },
			normal = { "textures/custom/fish_longbass_a_lod2_normal.png" },
		},
		triangles = 260,
		vertices = 528,
		glbBytes = 184776,
		sha256 = "7046680af79307eb",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_LongBass_A.glb",
			["1"] = "fauna/Fish_LongBass_A_LOD1.glb",
			["2"] = "fauna/Fish_LongBass_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_LongBass_A_LOD2",
		status = "pending",
	},
	Fish_Mackerel_A = {
		key = "Fish_Mackerel_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_Mackerel_A.glb",
		dimensions = {
			x = 0.905,
			y = 0.651,
			z = 1.8,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_mackerel", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_mackerel_albedo.png" },
			normal = { "textures/fish_mackerel_normal.png" },
			roughness = { "textures/fish_mackerel_roughness.png" },
		},
		triangles = 328,
		vertices = 184,
		glbBytes = 163576,
		sha256 = "1077b60f5d9fd65d",
		assetId = nil,
		lod1File = "fauna/Fish_Mackerel_A_LOD1.glb",
		lods = {
			["0"] = "fauna/Fish_Mackerel_A.glb",
			["1"] = "fauna/Fish_Mackerel_A_LOD1.glb",
		},
		variantKeys = { "Fish_Mackerel_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Mackerel_A",
		status = "pending",
	},
	Fish_Mackerel_A_LOD1 = {
		key = "Fish_Mackerel_A_LOD1",
		lod = 1,
		baseKey = "Fish_Mackerel_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_Mackerel_A_LOD1.glb",
		dimensions = {
			x = 0.221,
			y = 0.651,
			z = 1.8,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_mackerel", "eye", "lure" },
		textures = {
			albedo = { "textures/fish_mackerel_albedo.png" },
			normal = { "textures/fish_mackerel_normal.png" },
			roughness = { "textures/fish_mackerel_roughness.png" },
		},
		triangles = 112,
		vertices = 68,
		glbBytes = 154712,
		sha256 = "aac8d2a47d7eed7b",
		assetId = nil,
		lods = {
			["1"] = "fauna/Fish_Mackerel_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_Mackerel_A_LOD1",
		status = "pending",
	},
	Fish_ReefFish_A = {
		key = "Fish_ReefFish_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Fish_ReefFish_A.glb",
		dimensions = {
			x = 1.28,
			y = 0.747,
			z = 2.613,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_reeffish" },
		textures = {
			albedo = { "textures/custom/fish_reeffish_a_albedo.jpg" },
			normal = { "textures/custom/fish_reeffish_a_normal.png" },
			orm = { "textures/custom/fish_reeffish_a_orm.png" },
		},
		triangles = 4200,
		vertices = 7459,
		glbBytes = 2576804,
		sha256 = "83d6040fcbdef6c4",
		assetId = nil,
		lod1File = "fauna/Fish_ReefFish_A_LOD1.glb",
		lod2File = "fauna/Fish_ReefFish_A_LOD2.glb",
		lods = {
			["0"] = "fauna/Fish_ReefFish_A.glb",
			["1"] = "fauna/Fish_ReefFish_A_LOD1.glb",
			["2"] = "fauna/Fish_ReefFish_A_LOD2.glb",
		},
		variantKeys = { "Fish_ReefFish_A_LOD1", "Fish_ReefFish_A_LOD2" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_ReefFish_A",
		status = "pending",
	},
	Fish_ReefFish_A_LOD1 = {
		key = "Fish_ReefFish_A_LOD1",
		lod = 1,
		baseKey = "Fish_ReefFish_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_ReefFish_A_LOD1.glb",
		dimensions = {
			x = 1.281,
			y = 0.741,
			z = 2.593,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_reeffish" },
		textures = {
			albedo = { "textures/custom/fish_reeffish_a_lod1_albedo.jpg" },
			normal = { "textures/custom/fish_reeffish_a_lod1_normal.png" },
		},
		triangles = 1100,
		vertices = 2145,
		glbBytes = 570948,
		sha256 = "0ac0df9876e3868a",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_ReefFish_A.glb",
			["1"] = "fauna/Fish_ReefFish_A_LOD1.glb",
			["2"] = "fauna/Fish_ReefFish_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_ReefFish_A_LOD1",
		status = "pending",
	},
	Fish_ReefFish_A_LOD2 = {
		key = "Fish_ReefFish_A_LOD2",
		lod = 2,
		baseKey = "Fish_ReefFish_A",
		logical = false,
		category = "fauna",
		file = "fauna/Fish_ReefFish_A_LOD2.glb",
		dimensions = {
			x = 1.284,
			y = 0.703,
			z = 2.573,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "fish_reeffish" },
		textures = {
			albedo = { "textures/custom/fish_reeffish_a_lod2_albedo.jpg" },
			normal = { "textures/custom/fish_reeffish_a_lod2_normal.png" },
		},
		triangles = 300,
		vertices = 718,
		glbBytes = 169656,
		sha256 = "2daff9944ee94f1d",
		assetId = nil,
		lods = {
			["0"] = "fauna/Fish_ReefFish_A.glb",
			["1"] = "fauna/Fish_ReefFish_A_LOD1.glb",
			["2"] = "fauna/Fish_ReefFish_A_LOD2.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Fish_ReefFish_A_LOD2",
		status = "pending",
	},
	FishingRod_Basic_A = {
		key = "FishingRod_Basic_A",
		lod = 0,
		logical = true,
		category = "equipment",
		file = "equipment/FishingRod_Basic_A.glb",
		dimensions = {
			x = 1.405,
			y = 4.594,
			z = 6.565,
		},
		pivot = "grip",
		front = "-Z",
		up = "+Y",
		materials = { "fishingrod_basic" },
		textures = {
			albedo = { "textures/custom/fishingrod_basic_a_albedo.jpg" },
			normal = { "textures/custom/fishingrod_basic_a_normal.png" },
			orm = { "textures/custom/fishingrod_basic_a_orm.png" },
		},
		triangles = 5000,
		vertices = 7820,
		glbBytes = 2974116,
		sha256 = "99b51c13ed881f42",
		assetId = 81466539814810,
		lod1File = "equipment/FishingRod_Basic_A_LOD1.glb",
		lods = {
			["0"] = "equipment/FishingRod_Basic_A.glb",
			["1"] = "equipment/FishingRod_Basic_A_LOD1.glb",
		},
		variantKeys = { "FishingRod_Basic_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.FishingRod_Basic_A",
		status = "uploaded",
	},
	FishingRod_Basic_A_LOD1 = {
		key = "FishingRod_Basic_A_LOD1",
		lod = 1,
		baseKey = "FishingRod_Basic_A",
		logical = false,
		category = "equipment",
		file = "equipment/FishingRod_Basic_A_LOD1.glb",
		dimensions = {
			x = 1.416,
			y = 4.54,
			z = 6.546,
		},
		pivot = "grip",
		front = "-Z",
		up = "+Y",
		materials = { "fishingrod_basic" },
		textures = {
			albedo = { "textures/custom/fishingrod_basic_a_lod1_albedo.jpg" },
			normal = { "textures/custom/fishingrod_basic_a_lod1_normal.png" },
		},
		triangles = 2000,
		vertices = 2892,
		glbBytes = 604300,
		sha256 = "931fd9347b26a8ac",
		assetId = nil,
		lods = {
			["0"] = "equipment/FishingRod_Basic_A.glb",
			["1"] = "equipment/FishingRod_Basic_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.FishingRod_Basic_A_LOD1",
		status = "pending",
	},
	Kelp_Blade_Single = {
		key = "Kelp_Blade_Single",
		lod = 0,
		logical = true,
		category = "kelp",
		file = "kelp/Kelp_Blade_Single.glb",
		dimensions = {
			x = 1.154,
			y = 11.581,
			z = 0.984,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "kelp" },
		textures = {
			albedo = { "textures/kelp_albedo.png" },
			normal = { "textures/kelp_normal.png" },
			roughness = { "textures/kelp_roughness.png" },
		},
		triangles = 172,
		vertices = 90,
		glbBytes = 136980,
		sha256 = "cac4c24d424cd6b0",
		assetId = nil,
		lods = {
			["0"] = "kelp/Kelp_Blade_Single.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Kelp_Blade_Single",
		status = "pending",
	},
	Kelp_Cluster_A = {
		key = "Kelp_Cluster_A",
		lod = 0,
		logical = true,
		category = "kelp",
		file = "kelp/Kelp_Cluster_A.glb",
		dimensions = {
			x = 3.228,
			y = 15.574,
			z = 2.987,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "kelp" },
		textures = {
			albedo = { "textures/kelp_albedo.png" },
			normal = { "textures/kelp_normal.png" },
			roughness = { "textures/kelp_roughness.png" },
		},
		triangles = 612,
		vertices = 322,
		glbBytes = 155872,
		sha256 = "5aa5d091202fd1e1",
		assetId = nil,
		lods = {
			["0"] = "kelp/Kelp_Cluster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Kelp_Cluster_A",
		status = "pending",
	},
	Kelp_Cluster_B = {
		key = "Kelp_Cluster_B",
		lod = 0,
		logical = true,
		category = "kelp",
		file = "kelp/Kelp_Cluster_B.glb",
		dimensions = {
			x = 4.83,
			y = 11.886,
			z = 4.599,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "kelp" },
		textures = {
			albedo = { "textures/kelp_albedo.png" },
			normal = { "textures/kelp_normal.png" },
			roughness = { "textures/kelp_roughness.png" },
		},
		triangles = 764,
		vertices = 402,
		glbBytes = 162320,
		sha256 = "10adfa83718b909a",
		assetId = nil,
		lods = {
			["0"] = "kelp/Kelp_Cluster_B.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Kelp_Cluster_B",
		status = "pending",
	},
	Lobster_A = {
		key = "Lobster_A",
		lod = 0,
		logical = true,
		category = "fauna",
		file = "fauna/Lobster_A.glb",
		dimensions = {
			x = 1.689,
			y = 0.814,
			z = 3.821,
		},
		pivot = "centre",
		front = "-Z",
		up = "+Y",
		materials = { "chitin_lobster", "eye" },
		textures = {
			albedo = { "textures/chitin_lobster_albedo.png" },
			normal = { "textures/chitin_lobster_normal.png" },
			roughness = { "textures/chitin_lobster_roughness.png" },
		},
		triangles = 2240,
		vertices = 1178,
		glbBytes = 258252,
		sha256 = "ecdbff7b3f867adf",
		assetId = nil,
		lods = {
			["0"] = "fauna/Lobster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Lobster_A",
		status = "pending",
	},
	ReefRock_Arch_A = {
		key = "ReefRock_Arch_A",
		lod = 0,
		logical = true,
		category = "reef",
		file = "reef/ReefRock_Arch_A.glb",
		dimensions = {
			x = 15.411,
			y = 10.235,
			z = 8.215,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 1200,
		vertices = 612,
		glbBytes = 417640,
		sha256 = "70f107e5572b57b9",
		assetId = nil,
		lod1File = "reef/ReefRock_Arch_A_LOD1.glb",
		lods = {
			["0"] = "reef/ReefRock_Arch_A.glb",
			["1"] = "reef/ReefRock_Arch_A_LOD1.glb",
		},
		variantKeys = { "ReefRock_Arch_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Arch_A",
		status = "pending",
	},
	ReefRock_Arch_A_LOD1 = {
		key = "ReefRock_Arch_A_LOD1",
		lod = 1,
		baseKey = "ReefRock_Arch_A",
		logical = false,
		category = "reef",
		file = "reef/ReefRock_Arch_A_LOD1.glb",
		dimensions = {
			x = 14.13,
			y = 9.855,
			z = 4.826,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 240,
		vertices = 126,
		glbBytes = 319652,
		sha256 = "a1eb6963fc08ae0f",
		assetId = nil,
		lods = {
			["1"] = "reef/ReefRock_Arch_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Arch_A_LOD1",
		status = "pending",
	},
	ReefRock_Boulder_A = {
		key = "ReefRock_Boulder_A",
		lod = 0,
		logical = true,
		category = "reef",
		file = "reef/ReefRock_Boulder_A.glb",
		dimensions = {
			x = 8.206,
			y = 6.578,
			z = 6.836,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 480,
		vertices = 246,
		glbBytes = 344200,
		sha256 = "36d330523bbe0d1e",
		assetId = nil,
		lod1File = "reef/ReefRock_Boulder_A_LOD1.glb",
		lods = {
			["0"] = "reef/ReefRock_Boulder_A.glb",
			["1"] = "reef/ReefRock_Boulder_A_LOD1.glb",
		},
		variantKeys = { "ReefRock_Boulder_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Boulder_A",
		status = "pending",
	},
	ReefRock_Boulder_A_LOD1 = {
		key = "ReefRock_Boulder_A_LOD1",
		lod = 1,
		baseKey = "ReefRock_Boulder_A",
		logical = false,
		category = "reef",
		file = "reef/ReefRock_Boulder_A_LOD1.glb",
		dimensions = {
			x = 7.702,
			y = 6.418,
			z = 6.102,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 160,
		vertices = 84,
		glbBytes = 311564,
		sha256 = "903c7ef32dae6892",
		assetId = nil,
		lods = {
			["1"] = "reef/ReefRock_Boulder_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Boulder_A_LOD1",
		status = "pending",
	},
	ReefRock_Shelf_A = {
		key = "ReefRock_Shelf_A",
		lod = 0,
		logical = true,
		category = "reef",
		file = "reef/ReefRock_Shelf_A.glb",
		dimensions = {
			x = 17.357,
			y = 6.099,
			z = 11.13,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 1040,
		vertices = 528,
		glbBytes = 401316,
		sha256 = "0b722509bae3c8ed",
		assetId = nil,
		lod1File = "reef/ReefRock_Shelf_A_LOD1.glb",
		lods = {
			["0"] = "reef/ReefRock_Shelf_A.glb",
			["1"] = "reef/ReefRock_Shelf_A_LOD1.glb",
		},
		variantKeys = { "ReefRock_Shelf_A_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Shelf_A",
		status = "pending",
	},
	ReefRock_Shelf_A_LOD1 = {
		key = "ReefRock_Shelf_A_LOD1",
		lod = 1,
		baseKey = "ReefRock_Shelf_A",
		logical = false,
		category = "reef",
		file = "reef/ReefRock_Shelf_A_LOD1.glb",
		dimensions = {
			x = 15.504,
			y = 5.628,
			z = 9.7,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 160,
		vertices = 84,
		glbBytes = 311556,
		sha256 = "87d87152ee0f6d67",
		assetId = nil,
		lods = {
			["1"] = "reef/ReefRock_Shelf_A_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Shelf_A_LOD1",
		status = "pending",
	},
	ReefRock_Shelf_B = {
		key = "ReefRock_Shelf_B",
		lod = 0,
		logical = true,
		category = "reef",
		file = "reef/ReefRock_Shelf_B.glb",
		dimensions = {
			x = 13.393,
			y = 8.105,
			z = 14.727,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 800,
		vertices = 408,
		glbBytes = 376836,
		sha256 = "5c1b1a9a8cb86029",
		assetId = nil,
		lod1File = "reef/ReefRock_Shelf_B_LOD1.glb",
		lods = {
			["0"] = "reef/ReefRock_Shelf_B.glb",
			["1"] = "reef/ReefRock_Shelf_B_LOD1.glb",
		},
		variantKeys = { "ReefRock_Shelf_B_LOD1" },
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Shelf_B",
		status = "pending",
	},
	ReefRock_Shelf_B_LOD1 = {
		key = "ReefRock_Shelf_B_LOD1",
		lod = 1,
		baseKey = "ReefRock_Shelf_B",
		logical = false,
		category = "reef",
		file = "reef/ReefRock_Shelf_B_LOD1.glb",
		dimensions = {
			x = 12.982,
			y = 6.727,
			z = 14.458,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rock" },
		textures = {
			albedo = { "textures/rock_albedo.png" },
			normal = { "textures/rock_normal.png" },
			roughness = { "textures/rock_roughness.png" },
		},
		triangles = 160,
		vertices = 84,
		glbBytes = 311556,
		sha256 = "f116a4aac2c2edec",
		assetId = nil,
		lods = {
			["1"] = "reef/ReefRock_Shelf_B_LOD1.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ReefRock_Shelf_B_LOD1",
		status = "pending",
	},
	ShellCluster_A = {
		key = "ShellCluster_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/ShellCluster_A.glb",
		dimensions = {
			x = 2.575,
			y = 0.848,
			z = 2.204,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "shell", "rock" },
		textures = {
			albedo = { "textures/shell_albedo.png", "textures/rock_albedo.png" },
			normal = { "textures/shell_normal.png", "textures/rock_normal.png" },
			roughness = { "textures/shell_roughness.png", "textures/rock_roughness.png" },
		},
		triangles = 1860,
		vertices = 942,
		glbBytes = 534876,
		sha256 = "42afc3223f22c4f7",
		assetId = nil,
		lods = {
			["0"] = "coral/ShellCluster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.ShellCluster_A",
		status = "pending",
	},
	Sponge_TubeCluster_A = {
		key = "Sponge_TubeCluster_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Sponge_TubeCluster_A.glb",
		dimensions = {
			x = 3.62,
			y = 4.5,
			z = 3.73,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "sponge" },
		textures = {
			albedo = { "textures/sponge_albedo.png" },
			normal = { "textures/sponge_normal.png" },
			roughness = { "textures/sponge_roughness.png" },
		},
		triangles = 480,
		vertices = 252,
		glbBytes = 248028,
		sha256 = "7006cf90128ae96c",
		assetId = nil,
		lods = {
			["0"] = "coral/Sponge_TubeCluster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Sponge_TubeCluster_A",
		status = "pending",
	},
	Urchin_Cluster_A = {
		key = "Urchin_Cluster_A",
		lod = 0,
		logical = true,
		category = "coral",
		file = "coral/Urchin_Cluster_A.glb",
		dimensions = {
			x = 3.215,
			y = 1.687,
			z = 2.68,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "urchin", "rock" },
		textures = {
			albedo = { "textures/urchin_albedo.png", "textures/rock_albedo.png" },
			normal = { "textures/urchin_normal.png", "textures/rock_normal.png" },
			roughness = { "textures/urchin_roughness.png", "textures/rock_roughness.png" },
		},
		triangles = 2192,
		vertices = 1218,
		glbBytes = 524696,
		sha256 = "7535490e126c96b1",
		assetId = nil,
		lods = {
			["0"] = "coral/Urchin_Cluster_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.Urchin_Cluster_A",
		status = "pending",
	},
	WreckRope_A = {
		key = "WreckRope_A",
		lod = 0,
		logical = true,
		category = "wreck",
		file = "wreck/WreckRope_A.glb",
		dimensions = {
			x = 2.598,
			y = 0.546,
			z = 2.563,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "rope" },
		textures = {
			albedo = { "textures/rope_albedo.png" },
			normal = { "textures/rope_normal.png" },
			roughness = { "textures/rope_roughness.png" },
		},
		triangles = 1248,
		vertices = 628,
		glbBytes = 211468,
		sha256 = "dbd32d85e0e44e69",
		assetId = nil,
		lods = {
			["0"] = "wreck/WreckRope_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.WreckRope_A",
		status = "pending",
	},
	WreckTimber_A = {
		key = "WreckTimber_A",
		lod = 0,
		logical = true,
		category = "wreck",
		file = "wreck/WreckTimber_A.glb",
		dimensions = {
			x = 11.077,
			y = 2.394,
			z = 5.207,
		},
		pivot = "base",
		front = "-Z",
		up = "+Y",
		materials = { "wood" },
		textures = {
			albedo = { "textures/wood_albedo.png" },
			normal = { "textures/wood_normal.png" },
			roughness = { "textures/wood_roughness.png" },
		},
		triangles = 764,
		vertices = 400,
		glbBytes = 259204,
		sha256 = "302b99c0cabd4c10",
		assetId = nil,
		lods = {
			["0"] = "wreck/WreckTimber_A.glb",
		},
		templatePath = "ReplicatedStorage.TempestTideAssets.Underwater.WreckTimber_A",
		status = "pending",
	},
}

-- ---------------------------------------------------------------------------
-- Metadata helpers (pure)
-- ---------------------------------------------------------------------------

function UnderwaterAssetManifest.templatePathFor(key)
	if type(key) ~= "string" or key == "" then
		return nil
	end
	return UnderwaterAssetManifest.TemplateRoot .. "." .. key
end

-- Resolve a key to a manifest key: exact, legacy alias, then case-insensitive.
function UnderwaterAssetManifest.resolveKey(key)
	if type(key) ~= "string" or key == "" then
		return nil
	end
	if UnderwaterAssetManifest.Assets[key] ~= nil then
		return key
	end
	local alias = UnderwaterAssetManifest.Aliases[key]
	if type(alias) == "string" and UnderwaterAssetManifest.Assets[alias] ~= nil then
		return alias
	end
	local lower = string.lower(key)
	for _, candidate in ipairs(UnderwaterAssetManifest.Keys) do
		if string.lower(candidate) == lower then
			return candidate
		end
	end
	for aliasKey, target in pairs(UnderwaterAssetManifest.Aliases) do
		if string.lower(aliasKey) == lower and UnderwaterAssetManifest.Assets[target] ~= nil then
			return target
		end
	end
	return nil
end

-- Resolve to the base logical key (LOD variants map back to their baseKey).
function UnderwaterAssetManifest.resolveLogicalKey(key)
	local resolved = UnderwaterAssetManifest.resolveKey(key) or key
	if type(resolved) ~= "string" then
		return nil
	end
	local entry = UnderwaterAssetManifest.Assets[resolved]
	if entry ~= nil and type(entry.baseKey) == "string" then
		return entry.baseKey
	end
	if type(resolved) == "string" then
		local baseFromSuffix = string.match(resolved, "^(.*)_LOD%d+$")
		if baseFromSuffix ~= nil and baseFromSuffix ~= "" then
			return baseFromSuffix
		end
	end
	return resolved
end

-- Ordered LOD variant keys for a base key (ascending LOD: LOD1, LOD2, ...).
function UnderwaterAssetManifest.getVariants(key)
	local baseKey = UnderwaterAssetManifest.resolveLogicalKey(key)
	local out = {}
	if baseKey == nil then
		return out
	end
	local entry = UnderwaterAssetManifest.Assets[baseKey]
	if entry ~= nil and type(entry.variantKeys) == "table" then
		for _, variantKey in ipairs(entry.variantKeys) do
			out[#out + 1] = variantKey
		end
		return out
	end
	for _, variantKey in ipairs(UnderwaterAssetManifest.VariantKeys) do
		local variant = UnderwaterAssetManifest.Assets[variantKey]
		if variant ~= nil and variant.baseKey == baseKey then
			out[#out + 1] = variantKey
		end
	end
	return out
end

-- Candidate template keys in preference order.
-- preferredLod may be 1/"mobile" (prefer LOD variants first) or 0/"desktop".
-- Unmanifested asset files (e.g. hero reef models) still resolve by direct name
-- so pre-imported templates work even when the JSON manifest predates them.
function UnderwaterAssetManifest.getTemplateCandidates(key, preferredLod)
	local out = {}
	local seen = {}
	local function add(candidate)
		if type(candidate) == "string" and candidate ~= "" and not seen[candidate] then
			seen[candidate] = true
			out[#out + 1] = candidate
		end
	end
	if type(key) ~= "string" or key == "" then
		return out
	end
	local canonical = UnderwaterAssetManifest.resolveKey(key)
	local rawEntry = UnderwaterAssetManifest.Assets[key]
	local baseKey
	if canonical ~= nil then
		baseKey = UnderwaterAssetManifest.resolveLogicalKey(canonical)
	elseif rawEntry ~= nil then
		baseKey = UnderwaterAssetManifest.resolveLogicalKey(key)
	else
		baseKey = key
	end
	local variants = UnderwaterAssetManifest.getVariants(baseKey)
	local preferVariant = preferredLod == 1
		or preferredLod == "mobile"
		or preferredLod == "Mobile"
		or preferredLod == "lod1"
		or preferredLod == true
	if preferVariant then
		for i = #variants, 1, -1 do
			add(variants[i])
		end
		if canonical ~= nil and canonical ~= baseKey then
			add(canonical)
		end
		if rawEntry == nil and canonical == nil and #variants == 0 then
			-- Unmanifested Rev3 file on disk: allow LOD2/LOD1 siblings.
			add(key .. "_LOD2")
			add(key .. "_LOD1")
		end
		add(baseKey)
	else
		add(baseKey)
		for i = 1, #variants do
			add(variants[i])
		end
		if canonical ~= nil and canonical ~= baseKey then
			add(canonical)
		end
		if rawEntry == nil and canonical == nil and #variants == 0 then
			add(key .. "_LOD1")
			add(key .. "_LOD2")
		end
	end
	-- Preserve the caller's original key (legacy alias / unmanifested file) last.
	add(key)
	return out
end

-- Pick the first available template key from an availability map (key -> true/Instance).
function UnderwaterAssetManifest.pickTemplateKey(key, available, preferredLod)
	if type(available) ~= "table" then
		return nil
	end
	for _, candidate in ipairs(UnderwaterAssetManifest.getTemplateCandidates(key, preferredLod)) do
		if available[candidate] ~= nil then
			return candidate
		end
	end
	return nil
end

-- Pick the template Instance itself.
function UnderwaterAssetManifest.pickTemplate(key, templates, preferredLod)
	if type(templates) ~= "table" then
		return nil, nil
	end
	local picked = UnderwaterAssetManifest.pickTemplateKey(key, templates, preferredLod)
	if picked == nil then
		return nil, nil
	end
	return picked, templates[picked]
end

-- ---------------------------------------------------------------------------
-- Runtime template resolution (ReplicatedStorage.TempestTideAssets.Underwater)
-- ---------------------------------------------------------------------------

local function isInstance(value)
	return typeof(value) == "Instance"
end

local function isTemplateInstance(inst)
	if not isInstance(inst) then
		return false
	end
	local ok, isTemplate = pcall(function()
		return inst:IsA("Model") or inst:IsA("MeshPart") or inst:IsA("BasePart")
	end)
	return ok and isTemplate == true
end

-- Collect pre-imported template instances keyed by asset key.
-- Accepts an Instance folder/container or a key -> Instance map. Tables of the
-- shape { template = Instance, lods = { [1] = Instance } } are also accepted.
function UnderwaterAssetManifest.collectTemplates(source, into)
	into = into or {}
	if source == nil then
		return into
	end
	if isInstance(source) then
		local ok, children = pcall(function()
			return source:GetChildren()
		end)
		if ok and type(children) == "table" then
			for i = 1, #children do
				local child = children[i]
				if isTemplateInstance(child) then
					local key = nil
					pcall(function()
						key = child:GetAttribute("AssetKey") or child:GetAttribute("Key") or child.Name
					end)
					if type(key) ~= "string" or key == "" then
						key = child.Name
					end
					if type(key) == "string" and into[key] == nil then
						into[key] = child
					end
				end
			end
		end
		return into
	end
	if type(source) == "table" then
		for key, value in pairs(source) do
			if type(key) == "string" and key ~= "" then
				if isTemplateInstance(value) then
					into[key] = value
				elseif type(value) == "table" then
					local template = value.template or value.Template or value.model or value.Model or value.instance or value.Instance
					if isTemplateInstance(template) then
						into[key] = template
					end
					local lods = value.lods or value.Lods or value.lodTemplates or value.LodTemplates
					if type(lods) == "table" then
						for lod, inst in pairs(lods) do
							if isTemplateInstance(inst) then
								local lodKey = key .. "_LOD" .. tostring(lod)
								if into[lodKey] == nil then
									into[lodKey] = inst
								end
							end
						end
					end
				end
			end
		end
	end
	return into
end

-- Locate ReplicatedStorage.TempestTideAssets.Underwater, if present.
function UnderwaterAssetManifest.findTemplateFolder()
	if game == nil then
		return nil
	end
	local ok, folder = pcall(function()
		local replicatedStorage = game:GetService("ReplicatedStorage")
		if replicatedStorage == nil then
			return nil
		end
		local root = replicatedStorage:FindFirstChild("TempestTideAssets")
		if root == nil then
			return nil
		end
		return root:FindFirstChild("Underwater")
	end)
	if ok and isInstance(folder) then
		return folder
	end
	return nil
end

-- Merge explicit assetTemplates/assetFolder options with the pre-imported folder.
-- opts:
--   assetTemplates (map or Instance), assetFolder (Instance),
--   autoDiscover (boolean, default true when no explicit map/folder given)
function UnderwaterAssetManifest.resolveTemplates(opts)
	opts = opts or {}
	local templates = {}
	local folder = opts.assetFolder or opts.assetsFolder
	if not isInstance(folder) then
		folder = nil
	end
	local explicit = opts.assetTemplates or opts.templates
	if folder == nil and explicit == nil and opts.autoDiscover ~= false then
		folder = UnderwaterAssetManifest.findTemplateFolder()
	end
	if folder ~= nil then
		UnderwaterAssetManifest.collectTemplates(folder, templates)
	end
	if explicit ~= nil then
		UnderwaterAssetManifest.collectTemplates(explicit, templates)
	end
	return templates, folder
end

function UnderwaterAssetManifest.countTemplates(templates)
	local count = 0
	if type(templates) == "table" then
		for key, value in pairs(templates) do
			if type(key) == "string" and isTemplateInstance(value) then
				count += 1
			end
		end
	end
	return count
end

return UnderwaterAssetManifest
