--!nonstrict
--[[
FishingMath - pure, deterministic fishing fight simulation + payload validation.

Everything here is server-authoritative logic with no Instance access:
  * FishingMath.step(state, input, spec, dt) advances one fight tick; it never
    mutates its arguments and always returns a fresh state table with finite,
    clamped numbers.
  * validateActionPayload / validateHookTiming / validateSteer /
    validateInventory / validateCatchId guard client input and saved data.
  * The client never supplies a species, weight, progress, tension or reward;
    species comes from FishCatalog and weights come from the server roll.

Fight loop shape:
  Reel  -> tension rises (faster during surges / while mis-steered), progress
           advances, stamina drains.
  Ease  -> tension falls, progress decays slightly, fish recovers slowly.
  Idle  -> fish keeps pulling tension up slowly; slack line decays progress.
  Tension >= rod.MaxTension -> Snapped.  Progress >= 1 -> Caught.
  TimeLeft <= 0 -> Escaped.  Stamina <= 0 -> Exhausted (easier to land).
]]

local function requireSibling(name)
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return script.Parent:FindFirstChild(name)
		end
		return nil
	end)
	if ok and mod ~= nil then
		local okReq, required = pcall(require, mod)
		if okReq and required ~= nil then
			return required
		end
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 and mod2 ~= nil then
		return mod2
	end
	local ok3, mod3 = pcall(function()
		return require("./" .. name .. ".luau")
	end)
	if ok3 and mod3 ~= nil then
		return mod3
	end
	return nil
end

local FishingConfig = requireSibling("FishingConfig")
local FishCatalog = requireSibling("FishCatalog")

local FishingMath = {}

local SESSION_ID_MIN_LENGTH = 8
local CATCH_ID_MIN_LENGTH = 6
local RNG_MODULUS = 4294967296

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

FishingMath.isFinite = isFiniteNumber

local function clampFinite(value, min, max, fallback)
	if not isFiniteNumber(value) then
		return fallback or min
	end
	if value < min then
		return min
	end
	if value > max then
		return max
	end
	return value
end

local function shallowCopy(source)
	local out = {}
	for key, value in pairs(source) do
		out[key] = value
	end
	return out
end

local fishCatalogNextRandom = FishCatalog and FishCatalog.nextRandom or nil

local function nextRandom(rng)
	if fishCatalogNextRandom ~= nil then
		return fishCatalogNextRandom(rng)
	end
	return nil
end

-- Deterministic 32-bit LCG ------------------------------------------------------

local function nextRng(state)
	local nextState = (state * 1664525 + 1013904223) % RNG_MODULUS
	return nextState, nextState / RNG_MODULUS
end

local function seedFromText(text, salt)
	local hash = 2166136261 + (salt or 0)
	for index = 1, #text do
		hash = (hash * 31 + string.byte(text, index)) % RNG_MODULUS
	end
	hash = (hash + 0x9E3779B9) % RNG_MODULUS
	if hash == 0 then
		hash = 1
	end
	return hash
end

FishingMath.NEW_FIGHT_SEED = 0x9E3779B9

-- Validation --------------------------------------------------------------------

--- True when value is a non-empty string matching the session id format.
function FishingMath.isValidSessionId(value)
	if type(value) ~= "string" then
		return false
	end
	local maxLength = (FishingConfig and FishingConfig.Limits.MaxSessionIdLength) or 64
	if #value < SESSION_ID_MIN_LENGTH or #value > maxLength then
		return false
	end
	return string.match(value, "^[%w_%-]+$") ~= nil
end

--- True when value looks like a persisted CatchId.
function FishingMath.isValidCatchId(value)
	if type(value) ~= "string" then
		return false
	end
	local maxLength = (FishingConfig and FishingConfig.Limits.MaxCatchIdLength) or 48
	if #value < CATCH_ID_MIN_LENGTH or #value > maxLength then
		return false
	end
	return string.match(value, "^[%w_%-]+$") ~= nil
end

-- Validate/clamp a steer value. Non-finite or non-numeric input becomes 0 and
-- reports valid=false; finite values are clamped to [-1, 1].
function FishingMath.validateSteer(value)
	if not isFiniteNumber(value) then
		return 0, false
	end
	return clampFinite(value, -1, 1, 0), true
end

--- Validate a client action payload. Returns (ok, sanitizedTable) on success or
-- (false, reasonString) on failure. Unknown/extra fields are rejected so a
-- client can never smuggle species/weight/progress/reward keys through.
function FishingMath.validateActionPayload(payload, expectedSessionId)
	if type(payload) ~= "table" then
		return false, "payload_not_table"
	end
	local fields = (FishingConfig and FishingConfig.ClientPayloadFields) or { SessionId = true, Action = true, Steer = true }
	for key in pairs(payload) do
		if not fields[key] then
			return false, "unexpected_field:" .. tostring(key)
		end
	end
	local sessionId = payload.SessionId
	if not FishingMath.isValidSessionId(sessionId) then
		return false, "invalid_session_id"
	end
	if expectedSessionId ~= nil and sessionId ~= expectedSessionId then
		return false, "session_mismatch"
	end
	local action = payload.Action
	if type(action) ~= "string" or not FishingConfig.ActionWhitelist[action] then
		return false, "invalid_action"
	end
	local steer = payload.Steer
	if steer == nil then
		steer = 0
	elseif not isFiniteNumber(steer) then
		return false, "invalid_steer"
	else
		steer = clampFinite(steer, -1, 1, 0)
	end
	return true, {
		SessionId = sessionId,
		Action = action,
		Steer = steer,
	}
end

--- Validate hook timing against the server biteAt timestamp.
-- Window is [biteAt, biteAt + window + grace]; grace is capped at HookGrace
-- (0.15s). Returns (ok, reason) where reason is "ok"|"early"|"late"|"invalid".
function FishingMath.validateHookTiming(now, biteAt, window, grace)
	if not isFiniteNumber(now) or not isFiniteNumber(biteAt) then
		return false, "invalid"
	end
	local limits = FishingConfig and FishingConfig.Limits or {}
	local windowSeconds = window
	if not isFiniteNumber(windowSeconds) or windowSeconds < 0 then
		windowSeconds = limits.HookWindow or 0.85
	end
	local maxGrace = limits.HookGrace or 0.15
	local graceSeconds = grace
	if not isFiniteNumber(graceSeconds) or graceSeconds < 0 then
		graceSeconds = maxGrace
	end
	if graceSeconds > maxGrace then
		graceSeconds = maxGrace
	end
	if now < biteAt then
		return false, "early"
	end
	if now > biteAt + windowSeconds + graceSeconds then
		return false, "late"
	end
	return true, "ok"
end

--- Structural validation for a schema-Version-1 inventory table.
-- Returns (ok, reason). Migration is handled by FishingInventory.migrate.
function FishingMath.validateInventory(inv, maxItems, catalog)
	local limits = FishingConfig and FishingConfig.Limits or {}
	local limit = maxItems
	if not isFiniteNumber(limit) or limit < 0 then
		limit = limits.MaxInventoryItems or 60
	end
	if type(inv) ~= "table" then
		return false, "inventory_not_table"
	end
	if inv.Version ~= (FishingConfig and FishingConfig.Version or 1) then
		return false, "invalid_version"
	end
	local catches = inv.Catches
	if type(catches) ~= "table" then
		return false, "invalid_catches"
	end
	if #catches > limit then
		return false, "inventory_full"
	end
	local maxWeight = limits.MaxWeightKg or 50
	local catalogRef = catalog or FishCatalog
	for index, entry in ipairs(catches) do
		if type(entry) ~= "table" then
			return false, "invalid_catch:" .. tostring(index)
		end
		if not FishingMath.isValidCatchId(entry.CatchId) then
			return false, "invalid_catch_id:" .. tostring(index)
		end
		if catalogRef == nil or catalogRef.Get(entry.Species) == nil then
			return false, "invalid_species:" .. tostring(index)
		end
		if not isFiniteNumber(entry.Weight) or entry.Weight <= 0 or entry.Weight > maxWeight then
			return false, "invalid_weight:" .. tostring(index)
		end
		if not isFiniteNumber(entry.CaughtAt) or entry.CaughtAt < 0 then
			return false, "invalid_caught_at:" .. tostring(index)
		end
		if entry.Quality ~= nil and type(entry.Quality) ~= "string" then
			return false, "invalid_quality:" .. tostring(index)
		end
		if entry.Rod ~= nil and not FishingConfig.isValidRod(entry.Rod) then
			return false, "invalid_rod:" .. tostring(index)
		end
		if entry.Bait ~= nil and not FishingConfig.isValidBait(entry.Bait) then
			return false, "invalid_bait:" .. tostring(index)
		end
	end
	if type(inv.Best) ~= "table" then
		return false, "invalid_best"
	end
	for speciesKey, best in pairs(inv.Best) do
		if catalogRef == nil or catalogRef.Get(speciesKey) == nil then
			return false, "invalid_best_species:" .. tostring(speciesKey)
		end
		if type(best) ~= "table" or not isFiniteNumber(best.Weight) or best.Weight <= 0 or best.Weight > maxWeight then
			return false, "invalid_best_weight:" .. tostring(speciesKey)
		end
	end
	if type(inv.Baits) ~= "table" then
		return false, "invalid_baits"
	end
	for baitKey, count in pairs(inv.Baits) do
		if not FishingConfig.isValidBait(baitKey) then
			return false, "invalid_bait_key:" .. tostring(baitKey)
		end
		if not isFiniteNumber(count) or count < 0 or count ~= math.floor(count) then
			return false, "invalid_bait_count:" .. tostring(baitKey)
		end
	end
	if type(inv.RodsOwned) ~= "table" then
		return false, "invalid_rods"
	end
	local hasOwnedRod = false
	for rodKey, owned in pairs(inv.RodsOwned) do
		if not FishingConfig.isValidRod(rodKey) then
			return false, "invalid_rod_key:" .. tostring(rodKey)
		end
		if type(owned) ~= "boolean" then
			return false, "invalid_rod_flag:" .. tostring(rodKey)
		end
		if owned then
			hasOwnedRod = true
		end
	end
	if not hasOwnedRod then
		return false, "no_owned_rod"
	end
	if not FishingConfig.isValidRod(inv.EquippedRod) then
		return false, "invalid_equipped_rod"
	end
	if inv.RodsOwned[inv.EquippedRod] ~= true then
		return false, "equipped_rod_not_owned"
	end
	if inv.EquippedBait ~= nil and not FishingConfig.isValidBait(inv.EquippedBait) then
		return false, "invalid_equipped_bait"
	end
	if type(inv.Stats) ~= "table" then
		return false, "invalid_stats"
	end
	if not isFiniteNumber(inv.Stats.TotalCatches) or inv.Stats.TotalCatches < 0 then
		return false, "invalid_total_catches"
	end
	if not isFiniteNumber(inv.Stats.TotalWeight) or inv.Stats.TotalWeight < 0 then
		return false, "invalid_total_weight"
	end
	return true, "ok"
end

FishingMath.isValidInventory = FishingMath.validateInventory

-- Fight spec / state -------------------------------------------------------------

--- Build a server-side FishSpec from catalog species + server weight roll + rod.
-- Weight is clamped to the species range so a forged weight can never inflate
-- pull/stamina. Returns nil for unknown species/rod or non-finite weight.
function FishingMath.buildFishSpec(speciesKey, weight, rodKey, rng, opts)
	if FishingConfig == nil or FishCatalog == nil then
		return nil
	end
	local species = FishCatalog.Get(speciesKey)
	if species == nil then
		return nil
	end
	local rod = FishingConfig.Rods[rodKey]
	if rod == nil then
		return nil
	end
	if not isFiniteNumber(weight) then
		return nil
	end
	local clampedWeight = clampFinite(weight, species.WeightMin, species.WeightMax, species.WeightMin)
	local span = species.WeightMax - species.WeightMin
	local ratio = 0
	if span > 0 then
		ratio = clampFinite((clampedWeight - species.WeightMin) / span, 0, 1, 0)
	end
	local fight = FishingConfig.Fight
	local weightFactor = fight.WeightFactorMin + fight.WeightFactorRange * ratio
	local pull = species.Pull * weightFactor
	local stamina = species.Stamina * (0.9 + 0.2 * ratio)
	local escapeSeconds = species.EscapeSeconds * (0.95 + 0.15 * ratio)

	local rngState = seedFromText(species.Key .. ":" .. rodKey, math.floor(clampedWeight * 100 + 0.5))
	local rollValue = nextRandom(rng)
	if rollValue ~= nil then
		rngState = (rngState + math.floor(rollValue * RNG_MODULUS)) % RNG_MODULUS
		if rngState == 0 then
			rngState = 1
		end
	end
	local afterSeed, firstRoll = nextRng(rngState)
	local _, secondRoll = nextRng(afterSeed)
	local dirSpan = fight.DirectionChangeMax - fight.DirectionChangeMin
	local surgeSpan = fight.SurgeIntervalMax - fight.SurgeIntervalMin
	local nextDirectionChange = fight.DirectionChangeMin + firstRoll * dirSpan
	local nextSurge = fight.SurgeIntervalMin + secondRoll * surgeSpan

	return {
		SpeciesKey = species.Key,
		DisplayName = species.DisplayName,
		Rarity = species.Rarity,
		ModelKey = species.ModelKey,
		Weight = clampedWeight,
		RodKey = rodKey,
		Rod = rod,
		MaxTension = rod.MaxTension,
		ProgressRate = rod.ProgressRate,
		Stamina = stamina,
		Pull = pull,
		EscapeSeconds = escapeSeconds,
		SurgeIntervalMin = fight.SurgeIntervalMin,
		SurgeIntervalMax = fight.SurgeIntervalMax,
		SurgeDuration = fight.SurgeDuration,
		DirectionChangeMin = fight.DirectionChangeMin,
		DirectionChangeMax = fight.DirectionChangeMax,
		InitialNextDirectionChange = nextDirectionChange,
		InitialNextSurge = nextSurge,
		RngState = rngState,
		Opts = opts,
	}
end

--- Create the initial fight state for a FishSpec. `now` is optional server time
-- recorded as StartedAt. Pure: the returned table is fresh.
function FishingMath.newFightState(spec, now)
	local rngState = (spec and spec.RngState) or FishingMath.NEW_FIGHT_SEED
	if rngState == 0 then
		rngState = 1
	end
	return {
		SpeciesKey = spec and spec.SpeciesKey or nil,
		RodKey = spec and spec.RodKey or nil,
		Progress = 0,
		Tension = 0,
		Stamina = spec and spec.Stamina or 0,
		MaxStamina = spec and spec.Stamina or 0,
		MaxTension = spec and spec.MaxTension or 0,
		TimeLeft = spec and spec.EscapeSeconds or 0,
		Elapsed = 0,
		StartedAt = isFiniteNumber(now) and now or 0,
		FishDirection = 0,
		DirectionTarget = 0,
		DirectionChangeTimer = spec and spec.InitialNextDirectionChange or 2.5,
		SurgeTimer = spec and spec.InitialNextSurge or 5,
		SurgeLeft = 0,
		Exhausted = false,
		Snapped = false,
		Caught = false,
		Escaped = false,
		Status = "Fighting",
		RngState = rngState,
		Spec = spec,
	}
end

function FishingMath.isTerminal(state)
	if type(state) ~= "table" then
		return true
	end
	return state.Snapped == true or state.Caught == true or state.Escaped == true
end

--- Advance the fight by one tick. Pure and deterministic: never mutates
-- `state` or `input`, returns a fresh state table with all numbers finite and
-- clamped. `dt` is clamped to [0, Limits.FightMaxStepDt]; non-finite dt or
-- malformed input are safely ignored (treated as Idle/steer 0).
function FishingMath.step(state, input, spec, dt)
	if type(state) ~= "table" then
		return nil
	end
	local s = shallowCopy(state)
	local activeSpec = spec or s.Spec
	if activeSpec == nil then
		return s
	end
	if s.Snapped == true or s.Caught == true or s.Escaped == true then
		return s
	end

	local limits = (FishingConfig and FishingConfig.Limits) or {}
	local maxDt = limits.FightMaxStepDt or 0.25
	if not isFiniteNumber(dt) or dt <= 0 then
		return s
	end
	local stepDt = math.min(dt, maxDt)
	local fight = (FishingConfig and FishingConfig.Fight) or {}
	local rod = activeSpec.Rod or (FishingConfig and FishingConfig.Rods[activeSpec.RodKey])
	if rod == nil then
		return s
	end

	local action = "Idle"
	local steer = 0
	if type(input) == "table" then
		if type(input.Action) == "string" and FishingConfig.ActionWhitelist[input.Action] then
			action = input.Action
		end
		steer = (FishingMath.validateSteer(input.Steer))
	end

	-- Clamp carried-over state so a corrupted state can never propagate NaN.
	local progress = clampFinite(s.Progress, fight.ProgressMin or 0, fight.ProgressMax or 1, 0)
	local maxTension = clampFinite(activeSpec.MaxTension, 0, math.huge, 0)
	local tension = clampFinite(s.Tension, 0, maxTension, 0)
	local maxStamina = clampFinite(activeSpec.Stamina, 0, math.huge, 0)
	local stamina = clampFinite(s.Stamina, 0, maxStamina, maxStamina)
	local timeLeft = clampFinite(s.TimeLeft, 0, math.huge, activeSpec.EscapeSeconds or 0)
	local elapsed = clampFinite(s.Elapsed, 0, math.huge, 0)
	local fishDirection = clampFinite(s.FishDirection, -1, 1, 0)
	local directionTarget = clampFinite(s.DirectionTarget, -1, 1, 0)
	local directionTimer = clampFinite(s.DirectionChangeTimer, 0, math.huge, 0)
	local surgeTimer = clampFinite(s.SurgeTimer, 0, math.huge, 0)
	local surgeLeft = clampFinite(s.SurgeLeft, 0, math.huge, 0)
	local exhausted = s.Exhausted == true
	local rngState = s.RngState
	if not isFiniteNumber(rngState) or rngState < 0 then
		rngState = FishingMath.NEW_FIGHT_SEED
	end
	rngState = rngState % RNG_MODULUS

	elapsed += stepDt
	timeLeft -= stepDt
	if timeLeft < 0 then
		timeLeft = 0
	end

	-- Fish direction schedule -------------------------------------------------
	directionTimer -= stepDt
	if directionTimer <= 0 then
		local nextState, roll = nextRng(rngState)
		rngState = nextState
		directionTarget = -1 + 2 * roll
		local minChange = activeSpec.DirectionChangeMin or fight.DirectionChangeMin or 1.8
		local maxChange = activeSpec.DirectionChangeMax or fight.DirectionChangeMax or 4.2
		directionTimer = minChange + roll * math.max(0, maxChange - minChange)
	end
	surgeTimer -= stepDt
	if surgeTimer <= 0 then
		local nextState, roll = nextRng(rngState)
		rngState = nextState
		surgeLeft = activeSpec.SurgeDuration or fight.SurgeDuration or 1.6
		local minInterval = activeSpec.SurgeIntervalMin or fight.SurgeIntervalMin or 4.5
		local maxInterval = activeSpec.SurgeIntervalMax or fight.SurgeIntervalMax or 8.5
		surgeTimer = minInterval + roll * math.max(0, maxInterval - minInterval)
	end
	local surgeActive = surgeLeft > 0
	if surgeActive then
		surgeLeft = math.max(0, surgeLeft - stepDt)
	end
	-- Fish swims toward its current direction target; surges lock direction.
	if not (surgeActive and fight.SurgeDirectionLock ~= false) then
		local turnRate = 2.6
		local delta = directionTarget - fishDirection
		local maxTurn = turnRate * stepDt
		if delta > maxTurn then
			fishDirection += maxTurn
		elseif delta < -maxTurn then
			fishDirection -= maxTurn
		else
			fishDirection = directionTarget
		end
	end
	fishDirection = clampFinite(fishDirection, -1, 1, 0)

	-- Pull / alignment --------------------------------------------------------
	if stamina <= 0 then
		exhausted = true
	end
	local pullMultiplier = 1
	if surgeActive then
		pullMultiplier = fight.SurgePullMultiplier or 1.65
	end
	if exhausted then
		pullMultiplier *= fight.ExhaustedPullMultiplier or 0.55
	end
	local fishPull = clampFinite(activeSpec.Pull, 0, math.huge, 0) * pullMultiplier
	local alignment = clampFinite(1 - math.abs(steer - fishDirection) / 2, 0, 1, 0)
	-- Rod control response scales how much good steering relieves tension.
	local rodControl = clampFinite((rod.ControlResponse or 5) / 5, 0.5, 2, 1)
	local base = fight.ReelAlignmentBase or 1.15
	local spanReel = fight.ReelAlignmentSpan or 0.45
	local reelFactor = math.max(0.1, base - spanReel * alignment * rodControl)

	if action == "Reel" then
		tension += rod.ReelTensionRate * fishPull * reelFactor * stepDt
		local progressFactor = 0.7 + 0.5 * alignment
		if exhausted then
			progressFactor *= fight.ExhaustedProgressBonus or 1.4
		end
		progress += rod.ProgressRate * progressFactor * stepDt
		local drain = (fight.StaminaAlignmentBase or 0.8) + (fight.StaminaAlignmentSpan or 0.4) * alignment
		stamina -= rod.StaminaDrain * drain * stepDt
	elseif action == "Ease" then
		tension -= rod.EaseRecoveryRate * rodControl * stepDt
		progress -= (fight.EaseProgressDecay or 0.02) * stepDt
		stamina -= (fight.EaseStaminaDrain or 0.1) * stepDt
	else
		tension += rod.IdleTensionRate * fishPull * stepDt
		if maxTension > 0 and tension / maxTension < (fight.SlackTensionThreshold or 0.08) then
			progress -= (fight.SlackIdleProgressDecay or 0.005) * stepDt
		end
		if exhausted then
			stamina -= 0.05 * stepDt
		end
	end

	-- Clamp + finite guard ----------------------------------------------------
	progress = clampFinite(progress, fight.ProgressMin or 0, fight.ProgressMax or 1, 0)
	tension = clampFinite(tension, 0, maxTension, 0)
	stamina = clampFinite(stamina, 0, maxStamina, 0)
	timeLeft = clampFinite(timeLeft, 0, math.huge, 0)
	elapsed = clampFinite(elapsed, 0, math.huge, 0)
	surgeLeft = clampFinite(surgeLeft, 0, math.huge, 0)
	if stamina <= 0 then
		stamina = 0
		exhausted = true
	end

	local snapped = false
	local caught = false
	local escaped = false
	local status = "Fighting"
	if maxTension > 0 and tension >= maxTension then
		snapped = true
		tension = maxTension
		status = "LineSnapped"
	elseif progress >= 1 then
		caught = true
		progress = 1
		status = "Caught"
	elseif timeLeft <= 0 then
		escaped = true
		status = "Escaped"
	end

	s.Progress = progress
	s.Tension = tension
	s.Stamina = stamina
	s.MaxStamina = maxStamina
	s.MaxTension = maxTension
	s.TimeLeft = timeLeft
	s.Elapsed = elapsed
	s.FishDirection = fishDirection
	s.DirectionTarget = directionTarget
	s.DirectionChangeTimer = directionTimer
	s.SurgeTimer = surgeTimer
	s.SurgeLeft = surgeLeft
	s.Exhausted = exhausted
	s.Snapped = snapped or s.Snapped == true
	s.Caught = caught or s.Caught == true
	s.Escaped = escaped or s.Escaped == true
	s.Status = status
	s.RngState = rngState
	s.Spec = activeSpec
	return s
end

return FishingMath
