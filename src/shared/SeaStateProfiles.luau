--!strict
--[[
SeaStateProfiles - shared sea-state profile table for the storm ocean.

Values follow the Tempest Tide sea-state guide (section 33.7) and are used as
layer multipliers against the calibrated VeryRough baseline.  HsMinMeters /
HsMaxMeters are Douglas reference bands (metadata); SteepnessBudget is the
global Gerstner foldover guard sum(Q*k*A) and MaxComponentSteepness is the
per-component guard for the current state.

The Small / Moderate / VeryHuge / Phenomenal layer multipliers were tuned so
the non-packet persistent background Hs (StormWaveSet.baseHs, anchored to the
VeryRough band midpoint) lands inside every declared Douglas band; VeryRough /
Rough / Huge keep the original guide multipliers so the calibrated playable
baseline and foldover budgets are unchanged.
]]

local SeaStateProfiles = {
	Small = {
		HsMinMeters = 0.5,
		HsMaxMeters = 1.25,
		LongSwell = 0.19,
		CrossSwell = 0.065,
		WindSea = 0.10,
		Chop = 0.065,
		Foam = 0.25,
		BreakThreshold = 0.92,
		WindMultiplier = 0.35,
		SteepnessBudget = 0.30,
		MaxComponentSteepness = 0.35,
	},

	Moderate = {
		HsMinMeters = 1.25,
		HsMaxMeters = 2.5,
		LongSwell = 0.36,
		CrossSwell = 0.14,
		WindSea = 0.20,
		Chop = 0.11,
		Foam = 0.45,
		BreakThreshold = 0.86,
		WindMultiplier = 0.55,
		SteepnessBudget = 0.42,
		MaxComponentSteepness = 0.45,
	},

	Rough = {
		HsMinMeters = 2.5,
		HsMaxMeters = 4.0,
		LongSwell = 0.82,
		CrossSwell = 0.36,
		WindSea = 0.53,
		Chop = 0.24,
		Foam = 0.70,
		BreakThreshold = 0.80,
		WindMultiplier = 0.72,
		SteepnessBudget = 0.55,
		MaxComponentSteepness = 0.55,
	},

	VeryRough = {
		HsMinMeters = 4.0,
		HsMaxMeters = 6.0,
		LongSwell = 1.00,
		CrossSwell = 0.48,
		WindSea = 0.70,
		Chop = 0.28,
		Foam = 1.00,
		BreakThreshold = 0.74,
		WindMultiplier = 0.90,
		SteepnessBudget = 0.68,
		MaxComponentSteepness = 0.68,
	},

	Huge = {
		HsMinMeters = 6.0,
		HsMaxMeters = 9.0,
		LongSwell = 1.22,
		CrossSwell = 0.62,
		WindSea = 0.82,
		Chop = 0.32,
		Foam = 1.30,
		BreakThreshold = 0.69,
		WindMultiplier = 1.05,
		SteepnessBudget = 0.78,
		MaxComponentSteepness = 0.78,
	},

	VeryHuge = {
		HsMinMeters = 9.0,
		HsMaxMeters = 14.0,
		LongSwell = 1.99,
		CrossSwell = 0.99,
		WindSea = 1.30,
		Chop = 0.49,
		Foam = 1.65,
		BreakThreshold = 0.64,
		WindMultiplier = 1.18,
		SteepnessBudget = 0.82,
		MaxComponentSteepness = 0.82,
	},

	Phenomenal = {
		HsMinMeters = 14.0,
		HsMaxMeters = 18.0,
		LongSwell = 2.94,
		CrossSwell = 1.46,
		WindSea = 1.87,
		Chop = 0.71,
		Foam = 2.00,
		BreakThreshold = 0.60,
		WindMultiplier = 1.30,
		SteepnessBudget = 0.85,
		MaxComponentSteepness = 0.85,
	},
}

return SeaStateProfiles
