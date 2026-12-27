--!nonstrict
-- Server-authoritative, normalized hold/release timing challenge. This is an
-- original virtual aquarium game mechanic, not a physical-device model. Only
-- trusted server clock ticks accumulate progress. No client dt/position/score.
local Skill={}
local STEP=1/60
local MAX_STEPS=15 -- no progress for skipped time during a server hitch
local HOLD_LEASE=.42
local TAU=math.pi*2
local Catalog=if script and script.Parent then require(script.Parent:WaitForChild("CreatureCatalog"))else require("./CreatureCatalog")
local DurationByRarity=table.freeze({Common=10,Uncommon=12.5,Rare=15})
local Profiles={
 PEBBLEFIN={Width=.36,Speed=.62,Period=4.9,Amplitude=.35,Ripple=.018,Second=2,Need=.56,Drain=.22},
 DARTFIN={Width=.34,Speed=.65,Period=4.2,Amplitude=.32,Ripple=.030,Second=3,Need=.60,Drain=.24},
 BRISTLEBACK={Width=.30,Speed=.59,Period=5.1,Amplitude=.33,Ripple=.040,Second=2,Need=.63,Drain=.28},
 NEEDLEFIN={Width=.30,Speed=.60,Period=4.9,Amplitude=.32,Ripple=.017,Second=3,Need=.63,Drain=.27},
 ANCHORJAW={Width=.30,Speed=.56,Period=5.4,Amplitude=.34,Ripple=.040,Second=2,Need=.64,Drain=.30},
 GLOWGILL={Width=.30,Speed=.59,Period=5.0,Amplitude=.32,Ripple=.027,Second=2,Need=.62,Drain=.28},
 ZEBRAANGELFISH={Width=.34,Speed=.61,Period=4.7,Amplitude=.31,Ripple=.014,Second=2,Need=.60,Drain=.22},
}
-- Ordinary difficulty uses the canonical creature rarity, never a client
-- value. Boss containment remains its distinct authoritative mechanic.
for id,p in pairs(Profiles)do
 local species=assert(Catalog.Get(id));p.Duration=assert(DurationByRarity[species.Rarity]);table.freeze(p)
end
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<1e13 end
local function validId(x) return type(x)=="string" and #x>0 and #x<=128 end
local function phase(seed,stream)
	return ((math.floor(math.abs(seed))*48271+7919*stream)%104729)/104729*TAU
end
local function targetAt(s,t)
	local p=s.Profile
	local x=TAU*t/p.Period+s.Offset
	-- The six original profiles differ in cadence, breadth and reversals.
	-- Continuous bounded sweeps guarantee the marker remains readable.
	local fundamental=math.sin(x)
	if s.SpeciesId=="NEEDLEFIN" then fundamental=math.asin(math.clamp(fundamental,-.97,.97))/math.asin(.97)
	end
	return math.clamp(.5+p.Amplitude*fundamental+p.Ripple*math.sin(x*p.Second+s.RippleOffset),.07,.93)
end
function Skill.Profile(speciesId)
	local p=Profiles[speciesId]
	return p and table.clone(p) or nil
end
function Skill.Begin(speciesId,id,seed,now)
	local profile=Profiles[speciesId]
	if not profile or not validId(id) or not finite(seed) or not finite(now) then return nil end
	local s={Id=id,SpeciesId=speciesId,Profile=profile,StartedAt=now,EndsAt=now+profile.Duration,
		LastAt=now,Tick=0,Center=.5,Progress=0,Held=false,HoldUntil=now,Velocity=0,Offset=phase(seed,1),RippleOffset=phase(seed,2)}
	s.Target=targetAt(s,0)
	return s
end
function Skill.Advance(s,now)
	if not s or not finite(now) or now<s.LastAt then return s and s.Outcome or nil end
	if s.Outcome then return s.Outcome end
	local p=s.Profile
	local endTick=math.floor((math.min(now,s.EndsAt)-s.StartedAt+1e-7)/STEP)
	-- Do not simulate or award a long unseen interval. Use an absolute tick
	-- index so heartbeat/request frequency cannot change the integration rate.
	local first=math.max(s.Tick+1,endTick-MAX_STEPS+1)
	for tick=first,endTick do
		local t=tick*STEP; local at=s.StartedAt+t
		local held=s.Held and at<=s.HoldUntil+1e-7
		local wanted=held and p.Speed or -p.Speed
		s.Velocity=s.Velocity+(wanted-s.Velocity)*math.min(1,STEP*10)
		local half=p.Width*.5
		s.Center=math.clamp(s.Center+s.Velocity*STEP,half,1-half)
		s.Target=targetAt(s,t)
		if t>.22 then
			local inBand=math.abs(s.Target-s.Center)<=half
			local rate=1/(p.Duration*p.Need)
			s.Progress=math.clamp(s.Progress+STEP*rate*(inBand and 1 or -p.Drain),0,1)
			if s.Progress>=1-1e-9 then s.Progress=1;s.Outcome="Complete";s.CompletedAt=at;break end
		end
	end
	s.Tick=endTick;s.LastAt=now
	if now>=s.EndsAt and not s.Outcome then s.Outcome="SkillFailed" end
	if now>s.HoldUntil then s.Held=false end
	return s.Outcome
end
function Skill.SetHeld(s,held,now)
	if not s or type(held)~="boolean" or not finite(now) or now<s.LastAt then return false end
	-- Advance using the previous lease BEFORE accepting the new intention.
	-- A late or duplicate request cannot backdate a held input.
	if Skill.Advance(s,now) then return false end
	s.Held=held;s.HoldUntil=held and math.min(s.EndsAt,now+HOLD_LEASE) or now
	return true
end
function Skill.Snapshot(s,now)
	if not s or not finite(now) then return nil end
	return {Id=s.Id,Target01=s.Target,BandCenter01=s.Center,BandWidth01=s.Profile.Width,
		Progress01=s.Progress,TimeLeft01=math.clamp((s.EndsAt-now)/s.Profile.Duration,0,1),
		Held=s.Held and now<=s.HoldUntil and not s.Outcome or false,StartedAt=s.StartedAt,EndsAt=s.EndsAt,ServerTime=now}
end
return Skill
