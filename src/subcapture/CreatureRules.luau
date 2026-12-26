--!nonstrict
-- Compact, deterministic *fictional arcade* encounters. All time is server
-- time. No life/death HP: Guard is defense, Stagger is interruption only.
local Catalog = if script then require(script.Parent.CreatureCatalog) else require("./CreatureCatalog")
local Capture = if script then require(script.Parent.CaptureRules) else require("./CaptureRules")
local V = if script then Vector3 else require("@lune/roblox").Vector3
local function vec(x,y,z) return V.new(x,y,z) end
local ZERO=vec(0,0,0)
local function unit(v)
	return v.Magnitude>1e-5 and v.Unit or vec(0,0,-1)
end
local function bounded(seed,stream)
	return ((seed*(48271+stream*173)+stream*7919)%2147483647)%65521/65521
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<1e12 end
local function state(e,name,now,duration)
	e.State=name;e.StateSince=now;e.StateEndsAt=now+(duration or 0)
end
local function clearAttack(e)
	e.Telegraph=nil;e.HitConsumed=false;e.TargetUserId=nil
end
local Rules={}
function Rules.New(spec,now)
	local species=Catalog.Get(spec.SpeciesId)
	assert(species and Capture.FiniteVector(spec.Center) and Capture.FiniteVector(spec.HalfExtents),"Invalid creature spec")
	assert(type(spec.Id)=="string" and #spec.Id>0 and #spec.Id<=128,"Invalid creature ID")
	assert(finite(now) and finite(spec.Seed),"Invalid creature timing/seed")
	assert(spec.HalfExtents.X>0 and spec.HalfExtents.Y>0 and spec.HalfExtents.Z>0,"Invalid habitat bounds")
	assert(Catalog.InZone(spec.SpeciesId,spec.ZoneId,species.WaterType),"Incompatible species zone")
	local seed=math.floor(math.abs(spec.Seed))%104729
	local size=spec.SizeClass or (bounded(seed,3)<.18 and "Small" or bounded(seed,3)>.84 and "Large" or "Standard")
	assert(Catalog.ValidSize(size),"Invalid size")
	local center=spec.Center
	local shift=vec((bounded(seed,1)-.5)*math.min(8,spec.HalfExtents.X),(bounded(seed,2)-.5)*math.min(4,spec.HalfExtents.Y),(bounded(seed,4)-.5)*math.min(8,spec.HalfExtents.Z))
	local position=spec.Position or center+shift
	assert(Capture.FiniteVector(position),"Invalid creature position")
	return {Id=spec.Id,SpeciesId=spec.SpeciesId,ZoneId=spec.ZoneId,WaterType=species.WaterType,
		Seed=seed,SizeClass=size,SchoolId=spec.SchoolId,PrivateOwner=spec.PrivateOwner,
		Center=center,HalfExtents=spec.HalfExtents,HabitatCenter=spec.HabitatCenter or center,HabitatHalfExtents=spec.HabitatHalfExtents or spec.HalfExtents,Position=position,Velocity=ZERO,
		Heading=vec(0,0,-1),State="CRUISE",StateSince=now,StateEndsAt=0,LastAt=now,
		Guard=species.Guard,GuardMax=species.Guard,Stagger=0,ResistanceUntil=0,NextAttackAt=now+2.5+bounded(seed,5)*2,
		Phase=spec.Phase or bounded(seed,6)*math.pi*2,AttackCount=0,BossProgress=0}
end
function Rules.Snapshot(e)
	local s=Catalog.Get(e.SpeciesId)
	return {Id=e.Id,SpeciesId=e.SpeciesId,Name=s.Name,Rarity=s.Rarity,WaterType=s.WaterType,
		ZoneId=e.ZoneId,SizeClass=e.SizeClass,Position=e.Position,Velocity=e.Velocity,Heading=e.Heading,
		Length=s.Length*Catalog.Scale(e.SizeClass),Guard=e.Guard,GuardMax=e.GuardMax,Stagger=e.Stagger,
		StaggerThreshold=s.StaggerThreshold,State=e.State,StateSince=e.StateSince,StateEndsAt=e.StateEndsAt,
		StunnedUntil=e.State=="STUNNED" and e.StateEndsAt or 0,RecoverUntil=e.State=="RECOVERY" and e.StateEndsAt or 0,
		ResistanceUntil=e.ResistanceUntil,Telegraph=e.Telegraph and table.clone(e.Telegraph) or nil,
		SchoolId=e.SchoolId,Claimed=e.Claim~=nil,BossProgress=e.BossProgress}
end
function Rules.ApplyControl(e, now, guardReduction, staggerGain)
	-- Only trusted, validated server effect callers reach this method. A control
	-- effect changes defensive state; it cannot grant a specimen.
	if not finite(now) or not finite(guardReduction) or not finite(staggerGain) or guardReduction<0 or staggerGain<0 then return false,"InvalidEffect" end
	if e.Claim or e.State=="CAPTURED" or (e.State=="STUNNED" or e.State=="RESTRAINED") then return false,"Unavailable" end
	if now<e.ResistanceUntil then return false,"Resistant" end
	local s=Catalog.Get(e.SpeciesId)
	e.Guard=math.max(0,e.Guard-math.min(s.Guard,guardReduction))
	e.Stagger=math.min(s.StaggerThreshold,e.Stagger+math.min(s.StaggerThreshold,staggerGain))
	if e.Guard<=0 then
		state(e,"STUNNED",now,s.StunDuration);clearAttack(e);e.Stagger=0
		return true,"Exposed"
	end
	if e.Stagger>=s.StaggerThreshold then
		e.Stagger=0;e.ResistanceUntil=now+.8
		if e.State=="TELL" or (s.Behavior=="Hold" and e.State=="ACTIVE") then
			state(e,"RECOVERY",now,1.3);clearAttack(e)
			return true,"Interrupted"
		end
		return true,"Flinch"
	end
	return true,"Guard"
end
function Rules.Claim(e, token)
	if e.Claim or e.State=="CAPTURED" or type(token)~="string" then return false end
	e.Claim=token;e.PreClaimState=e.State;e.PreClaimEnds=e.StateEndsAt
	e.Velocity=ZERO;clearAttack(e)
	return true
end
function Rules.Release(e, token, now)
	if e.Claim~=token then return false end
	e.Claim=nil;e.PreClaimState=nil
	-- Release after failed award grants a non-attacking recovery; no instant
	-- punitive hit on a player who correctly grabbed a fish.
	state(e,"RECOVERY",now,2.0);e.NextAttackAt=now+3.0;clearAttack(e)
	return true
end
function Rules.Secure(e, token, now)
	if e.Claim~=token then return false end
	e.Claim=nil;state(e,"CAPTURED",now,0);e.Velocity=ZERO;clearAttack(e)
	return true
end
local function inBounds(e,p)
	local x,y,z=e.HabitatCenter.X,e.HabitatCenter.Y,e.HabitatCenter.Z
	local h=e.HabitatHalfExtents
	return vec(math.clamp(p.X,x-h.X,x+h.X),math.clamp(p.Y,y-h.Y,y+h.Y),math.clamp(p.Z,z-h.Z,z+h.Z))
end
local function distanceToSegment(p,a,b)
	local d=b-a;local den=d:Dot(d)
	if den<1e-6 then return (p-a).Magnitude end
	return (p-(a+d*math.clamp((p-a):Dot(d)/den,0,1))).Magnitude
end
local function validVictim(e,t)
	return t and t.Position and t.WaterType==e.WaterType and t.ZoneId==e.ZoneId and
		(not e.PrivateOwner or t.UserId==e.PrivateOwner)
end
local function startTell(e,s,t,now)
	e.AttackCount+=1
	local behavior=s.Behavior
	if s.Boss then behavior=({"Sweep","Burst","Hold"})[(e.AttackCount-1)%3+1] end
	local dir=unit(t.Position-e.Position)
	e.TargetUserId=t.UserId
	e.Telegraph={Kind=behavior,Origin=e.Position,Direction=dir,TargetPoint=t.Position,
		Radius=s.HitRange,StartsAt=now,ActiveAt=now+s.Tell,EndsAt=now+s.Tell+s.Active,TargetUserId=t.UserId}
	e.HitConsumed=false
	state(e,"TELL",now,s.Tell)
end
-- API: nearest is a validated authoritative nearby submarine snapshot; victim
-- resolves the exact original telegraph owner, never another player. callbacks
-- are server-owned line/sweep clearance and shield-first nonlethal damage.
function Rules.Step(e,now,nearest,victim,callbacks)
	if not finite(now) or now<e.LastAt then return end
	local dt=math.clamp(now-e.LastAt,0,.2);e.LastAt=now
	if e.Claim or e.State=="CAPTURED" then return end
	local s=Catalog.Get(e.SpeciesId)
	if e.State~="STUNNED" then e.Stagger=math.max(0,e.Stagger-5*dt) end
	local function clear(a,b) return not callbacks.Clear or callbacks.Clear(a,b) end
	if e.State=="STUNNED" and now>=e.StateEndsAt then
		e.Guard=math.max(1,math.ceil(s.Guard*.52));e.ResistanceUntil=now+2.1
		state(e,"RECOVERY",now,1.45);e.NextAttackAt=now+2.2
	elseif e.State=="RECOVERY" and now>=e.StateEndsAt then
		state(e,"CRUISE",now,0);e.NextAttackAt=math.max(e.NextAttackAt,now+1.1)
	elseif e.State=="ESCAPE" and now>=e.StateEndsAt then
		state(e,"RECOVERY",now,s.Recovery or 2.8)
	end
	if e.State=="TELL" and now>=e.StateEndsAt then
		state(e,e.Telegraph.Kind=="Escape" and "ESCAPE" or "ACTIVE",now,s.Active)
		e.Telegraph.ActiveAt=now;e.Telegraph.EndsAt=now+s.Active;e.LastAttackAlpha=0
	end
	local activeTell=e.State=="ACTIVE" and e.Telegraph or nil
	local activeAlpha=activeTell and math.clamp((now-e.StateSince)/math.max(.01,s.Active),0,1) or 0
	local activePrev=e.LastAttackAlpha or 0
	if e.State=="CRUISE" and now>=e.NextAttackAt and s.ThreatRange and validVictim(e,nearest) and
		(nearest.Position-e.Position).Magnitude<=s.ThreatRange and clear(e.Position,nearest.Position)
	then
		if s.Behavior~="Escape" or nearest.BrightLight==true or (nearest.Speed or 0)>4 then
			startTell(e,s,nearest,now)
		end
	end
	local desired=ZERO
	local p=e.Position
	if e.State=="CRUISE" then
		local a=now*(s.Speed*.095)+e.Phase
		local ext=e.HalfExtents
		local goal=e.Center+vec(math.cos(a)*ext.X*.67,math.sin(a*.73+e.Phase)*ext.Y*.44,math.sin(a)*ext.Z*.67)
		desired=unit(goal-p)*math.min(s.Speed,(goal-p).Magnitude)
		if validVictim(e,nearest) then
			local delta=p-nearest.Position
			local dist=delta.Magnitude
			if s.Behavior=="Ranged" and dist<16 then desired=unit(delta)*s.Speed
			elseif s.Behavior=="Escape" and dist<12 and (nearest.BrightLight or (nearest.Speed or 0)>4) then desired=unit(delta)*s.Speed
			elseif s.Behavior=="School" and dist<2.4 then desired=unit(delta)*s.Speed end
		end
	elseif activeTell and (activeTell.Kind=="Dash" or activeTell.Kind=="Hold") then
		-- Virtual lunge follows the visible telegraph, not an invisible
		-- instantaneous radius check. Real habitat/passage clearance still wins.
		local goal=activeTell.Origin:Lerp(activeTell.TargetPoint,activeAlpha)
		desired=(goal-p)/math.max(dt,.05)
	elseif e.State=="ESCAPE" and e.Telegraph then
		desired=-e.Telegraph.Direction*s.Speed*1.8
	elseif e.State=="RECOVERY" then desired=e.Heading*s.Speed*.24
	elseif e.State=="TELL" then desired=ZERO
	end
	local k=math.min(1,dt*5)
	e.Velocity=e.Velocity:Lerp(desired,k)
	local nextp=inBounds(e,p+e.Velocity*dt)
	if activeTell and (activeTell.Kind=="Dash" or activeTell.Kind=="Hold") then
		nextp=inBounds(e,activeTell.Origin:Lerp(activeTell.TargetPoint,activeAlpha))
		e.Velocity=(nextp-p)/math.max(.05,dt)
	end
	if not clear(p,nextp) or (callbacks.ValidPosition and not callbacks.ValidPosition(nextp)) then
		nextp=p;e.Velocity=ZERO
		-- Offset the analytic route phase to find another way around the root.
		e.Phase=(e.Phase+.28)%(math.pi*2)
	end
	e.Position=nextp
	if activeTell then
		local target=victim and victim(e.TargetUserId) or nil
		if not e.HitConsumed and validVictim(e,target) then
			local kind=activeTell.Kind
			local hit=false
			if kind=="Ranged" then
				local prior=activeTell.Origin:Lerp(activeTell.TargetPoint,activePrev)
				local projectile=activeTell.Origin:Lerp(activeTell.TargetPoint,activeAlpha)
				hit=distanceToSegment(target.Position,prior,projectile)<=activeTell.Radius and clear(activeTell.Origin,projectile) and clear(projectile,target.Position)
			elseif kind=="Dash" or kind=="Hold" then
				hit=distanceToSegment(target.Position,p,nextp)<=activeTell.Radius and clear(nextp,target.Position)
			elseif activeAlpha>=.18 then
				hit=(target.Position-activeTell.Origin).Magnitude<=activeTell.Radius and clear(activeTell.Origin,target.Position)
				if kind=="Sweep" then hit=hit and (target.Position-activeTell.Origin):Dot(activeTell.Direction)>=0 end
				e.HitConsumed=true -- one radial pulse, not damage every frame.
			end
			if hit then
				e.HitConsumed=true
				if callbacks.Damage then callbacks.Damage(target.UserId,s.Damage,kind,e.Id) end
				if kind=="Hold" and callbacks.Hold then callbacks.Hold(target.UserId,now+2.5,e.Id) end
			end
		end
		e.LastAttackAlpha=activeAlpha
		if now>=e.StateEndsAt then state(e,"RECOVERY",now,s.Recovery);clearAttack(e) end
	end
	if e.Velocity.Magnitude>.08 then e.Heading=unit(s.Boss and vec(e.Velocity.X,0,e.Velocity.Z) or e.Velocity)
	elseif e.Telegraph and e.State=="TELL" then e.Heading=unit(s.Boss and vec(e.Telegraph.Direction.X,0,e.Telegraph.Direction.Z) or e.Telegraph.Direction) end
end
return Rules
