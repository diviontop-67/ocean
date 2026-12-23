--!nonstrict
--[[
FishingConfig - single source of truth for TEMPEST TIDE fishing tuning.

Pure data + pure helper functions (no Instance access, no globals) so it can be
required both on server/client from ReplicatedStorage.FishingShared and from
Lune tests.

Server is authoritative: rods/baits are validated against the tables here,
species are always chosen server-side from FishCatalog, and only the values
listed in ClientPayloadFields are ever read from client payloads.
]]

local FishingConfig = {}

FishingConfig.Version = 1
FishingConfig.DataStoreName = "TempestTideFishing_v1"

FishingConfig.Limits = {
	MaxInventoryItems = 60,
	MaxCastDistance = 95,
	MaxCastOriginDistance = 14,
	BasicCastMaxShipSpeed = 8,
	CastCooldown = 2.5,
	HookWindow = 0.85,
	HookGrace = 0.15,
	MaxSimultaneousSessions = 1,
	FightTickRate = 10,
	MaxActionRequestsPerSecond = 12,
	MaxCastRequestsPerSecond = 2,
	MaxHookRequestsPerSecond = 4,
	MaxSessionIdLength = 64,
	MaxCatchIdLength = 48,
	SaveRetries = 3,
	SaveRetryBackoff = 1.5,
	FightMaxStepDt = 0.25,
	MaxWeightKg = 50,
}

FishingConfig.Actions = { "Reel", "Ease", "Idle" }

FishingConfig.ActionWhitelist = {
	Reel = true,
	Ease = true,
	Idle = true,
}

-- Only these keys are legal on client -> server action payloads.
FishingConfig.ClientPayloadFields = {
	SessionId = true,
	Action = true,
	Steer = true,
}

FishingConfig.States = {
	Idle = "Idle",
	Casting = "Casting",
	Waiting = "Waiting",
	BiteWindow = "BiteWindow",
	Fighting = "Fighting",
	Caught = "Caught",
	Escaped = "Escaped",
	LineSnapped = "LineSnapped",
}

FishingConfig.StateWhitelist = {
	Idle = true,
	Casting = true,
	Waiting = true,
	BiteWindow = true,
	Fighting = true,
	Caught = true,
	Escaped = true,
	LineSnapped = true,
}

FishingConfig.Rods = {
	Basic = {
		DisplayName = "Basic Rod",
		MaxCast = 95,
		MaxTension = 100,
		ReelTensionRate = 20,
		EaseRecoveryRate = 34,
		IdleTensionRate = 3,
		ControlResponse = 5,
		ProgressRate = 0.075,
		StaminaDrain = 1.0,
	},
	Reinforced = {
		DisplayName = "Reinforced Rod",
		MaxCast = 130,
		MaxTension = 125,
		ReelTensionRate = 19,
		EaseRecoveryRate = 38,
		IdleTensionRate = 2.5,
		ControlResponse = 7,
		ProgressRate = 0.085,
		StaminaDrain = 1.15,
	},
	Stormbound = {
		DisplayName = "Stormbound Rod",
		MaxCast = 165,
		MaxTension = 150,
		ReelTensionRate = 18,
		EaseRecoveryRate = 42,
		IdleTensionRate = 2,
		ControlResponse = 9,
		ProgressRate = 0.1,
		StaminaDrain = 1.3,
	},
}

FishingConfig.RodOrder = { "Basic", "Reinforced", "Stormbound" }

FishingConfig.Baits = {
	Worm = {
		DisplayName = "Worm",
		Tags = { "Bottom", "Scavenger" },
	},
	Herring = {
		DisplayName = "Herring Bait",
		Tags = { "Baitfish", "Pelagic" },
	},
	Squid = {
		DisplayName = "Squid",
		Tags = { "Deep", "Predator" },
	},
}

FishingConfig.BaitOrder = { "Worm", "Herring", "Squid" }

-- Bait granted to a brand new profile (server grants; pure default inventory).
FishingConfig.StarterBaits = {
	Worm = 5,
	Herring = 2,
	Squid = 0,
}

FishingConfig.Zones = {
	ShallowKelp = {
		DisplayName = "Shallow Kelp Edge",
		MinDepth = 0,
		MaxDepth = 30,
	},
	RockyReef = {
		DisplayName = "Rocky Reef Shelf",
		MinDepth = 30,
		MaxDepth = 60,
	},
	DeepWreck = {
		DisplayName = "Deep Wreck Pocket",
		MinDepth = 60,
		MaxDepth = 140,
	},
}

FishingConfig.ZoneOrder = { "ShallowKelp", "RockyReef", "DeepWreck" }

FishingConfig.CaveFishingAllowed = false

FishingConfig.Fight = {
	ProgressMin = 0,
	ProgressMax = 1,
	StaminaMin = 0,
	TensionMin = 0,
	-- Safe landing band shown on the client tension lane (percentage of MaxTension).
	SafeBandMin = 0.25,
	SafeBandMax = 0.78,
	SurgeIntervalMin = 4.5,
	SurgeIntervalMax = 8.5,
	SurgeDuration = 1.6,
	SurgePullMultiplier = 1.65,
	WeightFactorMin = 0.85,
	WeightFactorRange = 0.3,
	ExhaustedPullMultiplier = 0.55,
	ExhaustedProgressBonus = 1.4,
	EaseProgressDecay = 0.02,
	SlackIdleProgressDecay = 0.005,
	SlackTensionThreshold = 0.08,
	DirectionChangeMin = 1.8,
	DirectionChangeMax = 4.2,
	ReelAlignmentBase = 1.15,
	ReelAlignmentSpan = 0.45,
	EaseStaminaDrain = 0.1,
	StaminaAlignmentBase = 0.8,
	StaminaAlignmentSpan = 0.4,
	SurgeDirectionLock = true,
}

FishingConfig.Remotes = {
	CastRequest = "FishingCastRequest",
	HookRequest = "FishingHookRequest",
	Action = "FishingAction",
	Cancel = "FishingCancel",
	State = "FishingState",
	FightUpdate = "FishingFightUpdate",
	CatchResult = "FishingCatchResult",
}

-- Alias kept for callers that read the uppercase key.
FishingConfig.REMOTES = FishingConfig.Remotes

FishingConfig.RemotesRoot = {
	Service = "ReplicatedStorage",
	Root = "TempestTide",
	Folder = "Remotes",
	SharedFolder = "FishingShared",
}

FishingConfig.ClientToServerRemotes = {
	"FishingCastRequest",
	"FishingHookRequest",
	"FishingAction",
	"FishingCancel",
}

FishingConfig.ServerToClientRemotes = {
	"FishingState",
	"FishingFightUpdate",
	"FishingCatchResult",
	"FishingCancel",
}

--- Returns true when key is a known rod key.
function FishingConfig.isValidRod(key)
	return type(key) == "string" and FishingConfig.Rods[key] ~= nil
end

--- Returns true when key is a known bait key.
function FishingConfig.isValidBait(key)
	return type(key) == "string" and FishingConfig.Baits[key] ~= nil
end

--- Returns true when key is a known zone key.
function FishingConfig.isValidZone(key)
	return type(key) == "string" and FishingConfig.Zones[key] ~= nil
end

return FishingConfig
