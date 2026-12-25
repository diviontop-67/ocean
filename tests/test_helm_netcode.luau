-- Pure Lune tests for ShipInputLease (helm input epoch/sequence/lease safety).
-- Run: lune run tests/test_helm_netcode.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local ShipInputLease = require("../src/ship/ShipInputLease")
local ShipInputValidator = require("../src/ship/ShipInputValidator")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function payload(epoch, sequence, overrides)
	local p = {
		InputEpoch = epoch,
		Sequence = sequence,
		Throttle = 0.7,
		Rudder = -0.15,
		SailTrim = 0.2,
		Brake = 0.0,
		Mode = "Assist",
	}
	if overrides ~= nil then
		for k, v in pairs(overrides) do
			p[k] = v
		end
	end
	return p
end

-- Sanitizer baseline ----------------------------------------------------------
local clean = ShipInputValidator.sanitize(payload(1, 1))
check(clean ~= nil and clean.Throttle == 0.7 and clean.Mode == "Assist", "validator sanitizes basic payload")
check(ShipInputValidator.sanitize(payload(1, 1, { Throttle = 0 / 0 })) == nil, "validator rejects NaN throttle")
check(ShipInputValidator.sanitize(payload(1, 1, { Mode = "Hacked" })) == nil, "validator rejects unknown mode")

-- Epoch / helm authority ------------------------------------------------------
local lease = ShipInputLease.new({ maxRate = 25, leaseSeconds = 0.35 })
check(lease:getCurrentHelm() == nil and lease:getEpoch() == 0, "lease starts with no helm/epoch 0")
local e1 = lease:setHelm("P1")
check(e1 == 1 and lease:isCurrent("P1"), "setHelm issues first epoch")
local eSame = lease:setHelm("P1")
check(eSame == 1, "same helm keeps epoch")
local e2 = lease:setHelm("P2")
check(e2 == 2 and not lease:isCurrent("P1") and lease:isCurrent("P2"), "helm transfer bumps epoch")

-- Accept / ordering -----------------------------------------------------------
local ok, reason, out = lease:accept("P2", payload(e2, 1), true, 10.0)
check(ok and reason == "Ok" and out ~= nil and out.Throttle == 0.7, "valid sample accepted")
check(lease:getSequence() == 1, "accepted sequence recorded")
ok, reason = lease:accept("P2", payload(e2, 1), true, 10.02)
check(not ok and reason == "StaleSequence", "duplicate sequence rejected")
ok, reason = lease:accept("P2", payload(e2, 0), true, 10.03)
check(not ok and reason == "StaleSequence", "older sequence rejected")
ok, reason = lease:accept("P2", payload(e2, 2), true, 10.04)
check(ok and lease:getSequence() == 2, "newer sequence accepted")
ok, reason = lease:accept("P1", payload(e2, 3), true, 10.05)
check(not ok and reason == "NotHelm", "non-helm player rejected")
ok, reason = lease:accept("P2", payload(e2, 3), false, 10.06)
check(not ok and reason == "InvalidContext", "invalid seat/session context rejected")
ok, reason = lease:accept("P2", payload(e2 + 1, 3), true, 10.07)
check(not ok and reason == "StaleEpoch", "wrong epoch rejected")
ok, reason = lease:accept("P2", payload(e2, 3, { Mode = "Bad" }), true, 10.08)
check(not ok and reason == "InvalidPayload", "invalid mode rejected")
ok, reason = lease:accept("P2", payload(e2, 3, { Rudder = 0 / 0 }), true, 10.09)
check(not ok and reason == "InvalidPayload", "NaN request rejected")
ok, reason = lease:accept("P2", payload(e2, 3), true, 10.10)
check(ok and lease:getSequence() == 3, "sequence continues after rejected packets")

-- Non-integer / negative sequence rejection
for _, bad in ipairs({ -1, 1.5, 4294967296, 0 / 0, math.huge }) do
	ok, reason = lease:accept("P2", payload(e2, bad), true, 10.11)
	check(not ok, "invalid sequence rejected: " .. tostring(bad))
end

-- Wrap-around sequence --------------------------------------------------------
local wrapLease = ShipInputLease.new({ maxRate = 25, leaseSeconds = 0.35 })
local we = wrapLease:setHelm("P1")
ok = wrapLease:accept("P1", payload(we, 4294967295), true, 1.0)
check(ok, "accept max sequence baseline")
ok, reason = wrapLease:accept("P1", payload(we, 0), true, 1.1)
check(ok and wrapLease:getSequence() == 0, "wrap sequence 0 after max accepted")
ok, reason = wrapLease:accept("P1", payload(we, 4294967295), true, 1.2)
check(not ok and reason == "StaleSequence", "wrapped old max rejected after 0")

-- Rate limiting ---------------------------------------------------------------
local flood = ShipInputLease.new({ maxRate = 3, leaseSeconds = 0.35 })
local fe = flood:setHelm("P1")
for i = 1, 3 do
	ok = flood:accept("P1", payload(fe, i), true, 5.0 + i * 0.01)
	check(ok, "flood sample within quota accepted #" .. i)
end
ok, reason = flood:accept("P1", payload(fe, 4), true, 5.05)
check(not ok and reason == "RateLimited", "over-rate packet rejected")
ok = flood:accept("P1", payload(fe, 4), true, 6.05)
check(ok, "rate window resets after 1 second")

-- Lease expiry / dead-man -----------------------------------------------------
local deadLease = ShipInputLease.new({ maxRate = 25, leaseSeconds = 0.35 })
local de = deadLease:setHelm("P1")
ok = deadLease:accept("P1", payload(de, 1, { Throttle = 0.9, Rudder = -0.4 }), true, 100.0)
check(ok, "pre-expiry throttle accepted")
local expired, who, newEpoch = deadLease:tick(100.2)
check(not expired, "lease still valid before timeout")
expired, who, newEpoch = deadLease:tick(100.4)
check(expired and who == "P1" and newEpoch == de + 1, "lease expiry bumps epoch")
check(deadLease:getSequence() == nil, "lease expiry clears accepted sequence")
check(ShipInputLease.neutral().Throttle == 0 and ShipInputLease.neutral().Rudder == 0,
	"neutral controls available")
ok, reason = deadLease:accept("P1", payload(de, 2, { Throttle = 0.9 }), true, 100.45)
check(not ok and reason == "StaleEpoch", "late packet from expired epoch rejected")
ok = deadLease:accept("P1", payload(newEpoch, 1, { Throttle = 0.5 }), true, 100.5)
check(ok and deadLease:getSequence() == 1, "fresh epoch resets sequence baseline")
expired = deadLease:tick(100.6)
check(not expired, "fresh sample renews lease")

-- Explicit release ------------------------------------------------------------
local relLease = ShipInputLease.new({ leaseSeconds = 0.35 })
local re = relLease:setHelm("P1")
ok = relLease:accept("P1", payload(re, 1, { Throttle = 1 }), true, 200.0)
check(ok, "release setup accepted")
local relOk, relReason, nextEpoch = relLease:release("P1", re)
check(relOk and relReason == "Released" and nextEpoch == re + 1, "release bumps epoch")
check(relLease:getSequence() == nil, "release clears sequence")
ok, reason = relLease:accept("P1", payload(re, 2, { Throttle = 1 }), true, 200.1)
check(not ok and reason == "StaleEpoch", "in-flight packet after release rejected")
local relOk2, relReason2 = relLease:release("P1", re)
check(not relOk2 and relReason2 == "StaleEpoch", "stale release rejected")
local relOk3, relReason3 = relLease:release("P2", nextEpoch)
check(not relOk3 and relReason3 == "NotHelm", "non-helm release rejected")
ok = relLease:accept("P1", payload(nextEpoch, 1), true, 200.2)
check(ok, "new epoch fresh sequence arms controls again")

-- Remove player / clear helm --------------------------------------------------
local rmLease = ShipInputLease.new({ leaseSeconds = 0.35 })
local rme = rmLease:setHelm("P1")
ok = rmLease:accept("P1", payload(rme, 1), true, 300.0)
check(ok, "remove setup accepted")
check(rmLease:removePlayer("P1") == true, "removePlayer clears current helm")
check(rmLease:getCurrentHelm() == nil, "helm cleared")
local postEpoch = rmLease:getEpoch()
check(postEpoch == rme + 1, "disconnect bumps epoch")
ok, reason = rmLease:accept("P1", payload(rme, 2), true, 300.1)
check(not ok and reason == "NotHelm", "old helm rejected after disconnect")
local newHelmEpoch = rmLease:setHelm("P2")
check(newHelmEpoch == postEpoch + 1, "new helm after disconnect gets fresh epoch")

-- Neutral is a fresh copy -----------------------------------------------------
local n = ShipInputLease.neutral()
n.Throttle = 1
check(ShipInputLease.neutral().Throttle == 0, "neutral copy mutation isolated")

-- Stats ----------------------------------------------------------------------
local stats = lease:getStats()
check(stats.Accepted >= 3 and stats.Rejected >= 6 and stats.StaleEpoch >= 1
	and stats.StaleSequence >= 2 and stats.NotHelm >= 1,
	"stats track accepted/rejected categories")

print(string.format("test_helm_netcode: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d checks failed", failed))
end
