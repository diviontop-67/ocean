--!nonstrict
-- Compact, deterministic *fictional arcade* encounters. All time is server
-- time. No life/death HP: Guard is defense, Stagger is interruption only.
local Catalog = if script then require(script.Parent.CreatureCatalog) else require("./CreatureCatalog")
local Capture = if script then require(script.Parent.CaptureRules) else require("./CaptureRules")
local Attack=if script then require(script.Parent.CreatureAttackRules) else require("./CreatureAttackRules")
local Lure=if script then require(script.Parent.CreatureLureRules) else require("./CreatureLureRules")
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
	e.Telegraph=nil;e.HitConsumed=false;e.TargetUserId=nil;e.LastAttackAlpha=nil;e.AttackVictimPosition=nil
	if e.BossBeat and e.BossBeat.Kind=="RushTell" then e.BossBeat=nil end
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
	local size=species.Boss and "Standard" or spec.SizeClass or (bounded(seed,3)<.18 and "Small" or bounded(seed,3)>.84 and "Large" or "Standard")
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
		Phase=spec.Phase or bounded(seed,6)*math.pi*2,AttackCount=0,BossProgress=0,CaptureWindows={},WindowSerial=0}
end
function Rules.Snapshot(e)
	local s=Catalog.Get(e.SpeciesId)
	return {Id=e.Id,SpeciesId=e.SpeciesId,Name=s.Name,Rarity=s.Rarity,WaterType=s.WaterType,
		ZoneId=e.ZoneId,SizeClass=e.SizeClass,Position=e.Position,Velocity=e.Velocity,Heading=e.Heading,
		Length=s.Length*Catalog.Scale(e.SizeClass),Guard=e.Guard,GuardMax=e.GuardMax,Stagger=e.Stagger,
		StaggerThreshold=s.StaggerThreshold,State=e.State,StateSince=e.StateSince,StateEndsAt=e.StateEndsAt,
		StunnedUntil=e.State=="STUNNED" and e.StateEndsAt or 0,RecoverUntil=e.State=="RECOVERY" and e.StateEndsAt or 0,
		ResistanceUntil=e.ResistanceUntil,Telegraph=e.Telegraph and table.clone(e.Telegraph) or nil,BossBeat=e.BossBeat and table.clone(e.BossBeat) or nil,
		SchoolId=e.SchoolId,Claimed=e.Claim~=nil,ClaimOwner=e.ClaimOwner,ClaimStage=e.ClaimStage,ClaimVehicleId=e.ClaimVehicleId,ClaimExpeditionId=e.ClaimExpeditionId,ClaimFrameId=e.ClaimFrameId,ClaimAt=e.ClaimAt,ClaimEndsAt=e.ClaimEndsAt,BossProgress=e.BossProgress,EventCue=e.EventCue,ReactionKind=e.ReactionKind,ReactionUntil=e.ReactionUntil,SlowUntil=e.SlowUntil,FleeUntil=e.TimeoutFleeUntil,Hold=e.HoldOwner and {Owner=e.HoldOwner,EndsAt=e.HoldEndsAt,Progress=e.HoldProgress or 0,ExpectedSide=e.HoldExpectedSide,Id=e.HoldId,VehicleId=e.HoldVehicleId,ExpeditionId=e.HoldExpeditionId} or nil}
end
function Rules.ApplyControl(e, now, guardReduction, staggerGain, kind, slow)
	-- Only trusted, validated server effect callers reach this method. A control
	-- effect changes defensive state; it cannot grant a specimen.
	if not finite(now) or not finite(guardReduction) or not finite(staggerGain) or guardReduction<0 or staggerGain<0 then return false,"InvalidEffect" end
	if e.Claim or e.State=="CAPTURED" or e.State=="QUARANTINED" or (e.State=="STUNNED" or e.State=="RESTRAINED") then return false,"Unavailable" end
	if now<e.ResistanceUntil then return false,"Resistant" end
	local s=Catalog.Get(e.SpeciesId)
	e.ReactionKind=kind or "Guard";e.ReactionUntil=now+.24
	if finite(slow) and slow>0 then e.SlowUntil=now+math.min(2,slow) end
	e.Guard=math.max(0,e.Guard-math.min(s.Guard,guardReduction))
	e.Stagger=math.min(s.StaggerThreshold,e.Stagger+math.min(s.StaggerThreshold,staggerGain))
	if e.Guard<=0 then
		if e.HoldOwner then e.HoldBreakRequested=true end
		state(e,"STUNNED",now,s.StunDuration);clearAttack(e);e.Stagger=0
		return true,"Exposed"
	end
	if e.Stagger>=s.StaggerThreshold then
		e.Stagger=0;e.ResistanceUntil=now+.8;e.ReactionKind="Stagger";e.ReactionUntil=now+.35
		if e.State=="TELL" or e.State=="HOLDING" or (e.Telegraph and e.Telegraph.Kind=="Hold" and e.State=="ACTIVE") then
			if e.HoldOwner then e.HoldBreakRequested=true end
			state(e,"RECOVERY",now,1.3);clearAttack(e)
			return true,"Interrupted"
		end
		return true,"Flinch"
	end
	return true,"Guard"
end
function Rules.Claim(e,token,owner,now,endsAt,stage,vehicleId,expeditionId,frameId)
	stage=stage or "Retrieving"
	if e.Claim or e.State=="CAPTURED" or e.State=="QUARANTINED" or type(token)~="string" or (stage~="Stabilizing" and stage~="Retrieving") then return false end
	e.Claim=token;e.PreClaimState=e.State;e.PreClaimEnds=e.StateEndsAt;e.ClaimOwner=owner;e.ClaimStage=stage
	e.ClaimVehicleId=vehicleId;e.ClaimExpeditionId=expeditionId;e.ClaimFrameId=frameId
	-- Provisional stabilization is exclusive but never authorizes any visual
	-- transfer or secured receipt. Transfer timestamps only exist after win.
	e.ClaimAt=stage=="Retrieving" and now or nil;e.ClaimEndsAt=stage=="Retrieving" and endsAt or nil
	e.Velocity=ZERO;clearAttack(e);e.BossBeat=nil
	return true
end
function Rules.BeginRetrieve(e,token,owner,now,endsAt,vehicleId,expeditionId,frameId)
	if e.Claim~=token or e.ClaimStage~="Stabilizing" or e.ClaimOwner~=owner or e.ClaimVehicleId~=vehicleId or e.ClaimExpeditionId~=expeditionId or e.ClaimFrameId~=frameId or not finite(now) or not finite(endsAt) or endsAt<=now then return false end
	e.ClaimStage="Retrieving";e.ClaimAt=now;e.ClaimEndsAt=endsAt
	return true
end
function Rules.ClearClaim(e)
	e.Claim=nil;e.PreClaimState=nil;e.PreClaimEnds=nil;e.ClaimOwner=nil;e.ClaimAt=nil;e.ClaimEndsAt=nil;e.ClaimStage=nil;e.ClaimVehicleId=nil;e.ClaimExpeditionId=nil;e.ClaimFrameId=nil
end
function Rules.Release(e,token,now)
	if e.Claim~=token then return false end
	Rules.ClearClaim(e)
	-- Match ordinary stun expiry when released from a fully exposed state.
	-- A failed skill cannot leave a hostile with permanent zero Guard.
	local species=Catalog.Get(e.SpeciesId)
	if species and not species.Passive and not species.Boss and e.Guard<=0 then
		e.Guard=math.max(1,math.ceil(species.Guard*.52));e.ResistanceUntil=math.max(e.ResistanceUntil or 0,now+2.1)
	end
	-- Release after failed stabilization or award grants a short non-attacking
	-- recovery; no instant punitive counter-hit on a released target.
	state(e,"RECOVERY",now,2.0);e.NextAttackAt=now+3.0;clearAttack(e)
	return true
end
function Rules.Secure(e,token,now)
	if e.Claim~=token or e.ClaimStage~="Retrieving" then return false end
	Rules.ClearClaim(e);state(e,"CAPTURED",now,0);e.Velocity=ZERO;clearAttack(e)
	return true
end
function Rules.OnMiss(e,actorPosition,now)
	if not e or e.Claim or e.State=="CAPTURED" or e.State=="STUNNED" then return end
	e.ReactionKind="MissEscape";e.ReactionUntil=now+.45
	if e.State=="CRUISE" and Capture.FiniteVector(actorPosition) then
		e.MissDirection=unit(e.Position-actorPosition);e.MissUntil=now+.65
	end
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
	return t and Capture.FiniteVector(t.Position) and t.WaterType==e.WaterType and
		(not e.PrivateOwner or (t.UserId==e.PrivateOwner and (not e.PrivateExpedition or t.ExpeditionId==e.PrivateExpedition)))
end
local function sameTarget(t,tell)
	return t and tell and t.UserId==tell.TargetUserId and t.Generation==tell.TargetGeneration and t.VehicleId==tell.TargetVehicleId and t.ExpeditionId==tell.TargetExpeditionId
end
local function beat(e,kind,at,ends,actor)
	if not actor or not finite(at) or not finite(ends) or ends<=at or not actor.VehicleId or not actor.ExpeditionId then return end
	e.BossBeat={Kind=kind,StartedAt=at,EndsAt=ends,OwnerUserId=actor.UserId,VehicleId=actor.VehicleId,ExpeditionId=actor.ExpeditionId}
end
function Rules.BeginBossOrbit(e,actor,now)
	if e.SpeciesId=="MIREMAW" then beat(e,"AmbushOrbit",now,e.NextAttackAt,actor) end
end
local function beginPulse(e,s,t,now,kind,index,count)
	local dir=unit(t.Position-e.Position)
	local tell=(s.Boss and count==3) and math.max(1.35,s.Tell*.70) or s.Tell
	e.TargetUserId=t.UserId
	e.Telegraph={Kind=kind,AttackId="attack/"..tostring(e.AttackCount).."/"..tostring(index),PulseIndex=index,PulseCount=count,
		Origin=e.Position,Direction=dir,TargetPoint=t.Position,Radius=s.HitRange,StartsAt=now,ActiveAt=now+tell,EndsAt=now+tell+s.Active,
		TargetUserId=t.UserId,TargetGeneration=t.Generation,TargetVehicleId=t.VehicleId,TargetExpeditionId=t.ExpeditionId}
	if kind=="Sweep" then e.Telegraph.VerticalHalf=Attack.SweepVerticalHalf end
	if kind=="MudBurst" then e.Telegraph.FrontRadius=0;e.Telegraph.PriorRadius=0 end
	if s.Boss and kind=="Hold" then beat(e,"RushTell",now,now+tell,t) end
	e.HitConsumed=false;e.LastAttackAlpha=0;e.AttackVictimPosition=t.Position
	state(e,"TELL",now,tell)
end
local function startTell(e,s,t,now)
	e.AttackCount+=1
	local kind,count=s.Behavior,1
	if s.Boss then kind,count=Attack.BossPattern(e.AttackCount,e.BossProgress) end
	beginPulse(e,s,t,now,kind,1,count)
end
local function finishAttack(e,s,now)
	state(e,"RECOVERY",now,s.Recovery);e.NextAttackAt=math.max(e.NextAttackAt or 0,now+s.Recovery+1);clearAttack(e)
end
function Rules.ClearHold(e)
	e.HoldOwner=nil;e.HoldId=nil;e.HoldGeneration=nil;e.HoldVehicleId=nil;e.HoldExpeditionId=nil;e.HoldStartedAt=nil;e.HoldEndsAt=nil;e.HoldBreakRequested=nil;e.HoldProgress=nil;e.HoldExpectedSide=nil;e.HoldSwitched=nil
end
local function releaseHold(e,s,now,callbacks)
	local owner,id,gen,vehicle,trip=e.HoldOwner,e.HoldId,e.HoldGeneration,e.HoldVehicleId,e.HoldExpeditionId
	Rules.ClearHold(e)
	if e.State=="HOLDING" then finishAttack(e,s,now) end
	if s.Boss then beat(e,"Release",now,now+.65,{UserId=owner,VehicleId=vehicle,ExpeditionId=trip}) end
	if callbacks.ReleaseHold then callbacks.ReleaseHold(owner,e.Id,id,gen,trip) end
end
-- API: nearest is a validated authoritative nearby submarine snapshot; victim
-- resolves the exact original telegraph owner, never another player. callbacks
-- are server-owned line/sweep clearance and shield-first nonlethal damage.
function Rules.Step(e,now,nearest,victim,callbacks)
	if not finite(now) or now<e.LastAt then return end
	local rawDt=now-e.LastAt;local dt=math.clamp(rawDt,0,.2);e.LastAt=now
	if e.Claim or e.State=="CAPTURED" then return end
	local s=Catalog.Get(e.SpeciesId)
	if e.State~="STUNNED" then e.Stagger=math.max(0,e.Stagger-5*dt) end
	local function clear(a,b) return not callbacks.Clear or callbacks.Clear(a,b) end
	if e.BossBeat and now>=e.BossBeat.EndsAt then e.BossBeat=nil end
	if e.HoldOwner then
		local held=victim and victim(e.HoldOwner)
		local same=validVictim(e,held) and held.Generation==e.HoldGeneration and held.VehicleId==e.HoldVehicleId and held.ExpeditionId==e.HoldExpeditionId
		local broken=e.HoldBreakRequested or not same or now>=e.HoldEndsAt
		if not broken and callbacks.IsHoldCurrent then broken=callbacks.IsHoldCurrent(e.HoldOwner,e.Id,e.HoldId,e.HoldGeneration,e.HoldExpeditionId)~=true end
		if not broken and ((held.Position-e.Position).Magnitude>(s.Boss and 16 or 10) or not clear(e.Position,held.Position)) then broken=true end
		local intent=not broken and callbacks.ResolveHold and callbacks.ResolveHold(e.HoldOwner,e.Id,e.HoldId,e.HoldGeneration,e.HoldExpeditionId) or nil
		if not broken and intent then
			-- Readable virtual escape: sustained alternating roll+thrust,
			-- not repeated button mashing. Every beat can be escaped early.
			local correct=type(intent.Roll)=="number" and intent.Roll*e.HoldExpectedSide>=.42 and type(intent.Surge)=="number" and math.abs(intent.Surge)>=.30
			if correct then
				e.HoldProgress=math.min(1,e.HoldProgress+dt/1.25)
				if e.HoldProgress>=.5 and not e.HoldSwitched then e.HoldExpectedSide=-e.HoldExpectedSide;e.HoldSwitched=true end
			end
			if intent.ActiveAbility=="AnchorLock" then e.HoldProgress=math.min(1,e.HoldProgress+dt/.9) end
			if e.HoldProgress>=1 then broken=true end
		end
		if not broken and s.Boss then
			local kind,at,endsAt=Attack.HoldBeat(e.HoldStartedAt,now)
			if not kind then broken=true
			elseif not e.BossBeat or e.BossBeat.Kind~=kind then
				-- A beat is presented only if the real current vehicle accepts its
				-- bounded movement modifier, never a pretend pose or forced move.
				local accepted=kind=="Clamp" or (callbacks.HoldMotion and callbacks.HoldMotion(e.HoldOwner,e.Id,e.HoldId,kind,endsAt,e.HoldGeneration,e.HoldExpeditionId)==true)
				if accepted then beat(e,kind,at,endsAt,held) else broken=true end
			end
		end
		if broken then releaseHold(e,s,now,callbacks)
		elseif e.Telegraph then e.Telegraph.TargetPoint=held.Position;e.Telegraph.Origin=e.Position end
	end
	if rawDt>.45 and e.State=="ACTIVE" then finishAttack(e,s,now) end
	if e.State=="STUNNED" and now>=e.StateEndsAt then
		e.Guard=math.max(1,math.ceil(s.Guard*.52));e.ResistanceUntil=now+2.1
		state(e,"RECOVERY",now,1.45);e.NextAttackAt=now+2.2
	elseif e.State=="RECOVERY" and now>=e.StateEndsAt then
		state(e,"CRUISE",now,0);e.NextAttackAt=math.max(e.NextAttackAt,now+1.1)
	elseif e.State=="ESCAPE" and now>=e.StateEndsAt then
		state(e,"RECOVERY",now,s.Recovery or 2.8);clearAttack(e)
	end
	if e.State=="TELL" and now>=e.StateEndsAt then
		local t=e.Telegraph;local target=t and victim and victim(t.TargetUserId)
		if Attack.SkippedTell(t,now,rawDt) or not validVictim(e,target) or not sameTarget(target,t) then finishAttack(e,s,now)
		else
			state(e,t.Kind=="Escape" and "ESCAPE" or "ACTIVE",now,s.Active)
			t.ActiveAt=now;t.EndsAt=now+s.Active;e.LastAttackAlpha=0;e.AttackVictimPosition=target.Position
			if e.BossBeat and e.BossBeat.Kind=="RushTell" then e.BossBeat=nil end
		end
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
		local patrolSpeed=s.Speed*math.clamp(callbacks.Pace or 1,1,1.22)*(now<(e.SlowUntil or 0) and .62 or 1)
		desired=unit(goal-p)*math.min(patrolSpeed,(goal-p).Magnitude)
		if callbacks.Lure then desired=Lure.Bias(callbacks.Lure,e,desired,patrolSpeed,now) end
		if e.MissDirection and now<(e.MissUntil or 0) then desired=e.MissDirection*s.Speed*1.1 end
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
	elseif e.State=="HOLDING" and e.HoldOwner then
		local held=victim and victim(e.HoldOwner)
		if held then
			local goal=held.Position
			if s.Boss and e.BossBeat then
				-- Actual bounded underwater center movement; the certified arena
				-- remains the hard limit and boss heading stays horizontal.
				local kind=e.BossBeat.Kind
				if kind=="Lift" then goal=V.new(goal.X,e.HabitatCenter.Y+e.HabitatHalfExtents.Y*.70,goal.Z)
				elseif kind=="Dive" then goal=V.new(goal.X,e.HabitatCenter.Y-e.HabitatHalfExtents.Y*.70,goal.Z)
				elseif kind=="Roll" then goal=p+Attack.HorizontalDirection(e.Heading):Cross(V.yAxis)*1.8 end
			end
			desired=unit(goal-p)*math.min(s.Speed*.40,(goal-p).Magnitude)
		end
	elseif e.State=="RECOVERY" then desired=e.Heading*s.Speed*.24
	elseif e.State=="TELL" then desired=ZERO
	end
	if e.TimeoutFleeDirection and now<(e.TimeoutFleeUntil or 0) and (e.State=="CRUISE" or e.State=="RECOVERY" or e.State=="ESCAPE") then
		desired=e.TimeoutFleeDirection*s.Speed*2.20
	end
	local k=math.min(1,dt*5)
	e.Velocity=e.Velocity:Lerp(desired,k)
	local nextp=inBounds(e,p+e.Velocity*dt)
	if activeTell and (activeTell.Kind=="Dash" or activeTell.Kind=="Hold") then
		nextp=inBounds(e,activeTell.Origin:Lerp(activeTell.TargetPoint,activeAlpha))
		e.Velocity=(nextp-p)/math.max(.05,dt)
	end
	local moved=(nextp-p).Magnitude>(if callbacks.ValidMove then 0 else .015)
	local blocked=false
	if moved then
		-- The actual world adapter certifies the continuous full body path.
		-- Standalone pure rule fixtures can still use their prior point/ray.
		if callbacks.ValidMove then blocked=callbacks.ValidMove(p,nextp)~=true
		else blocked=not clear(p,nextp)or (callbacks.ValidPosition and not callbacks.ValidPosition(nextp))end
	end
	if blocked then
		nextp=p;e.Velocity=ZERO
		-- Offset the analytic route phase to find another way around the root.
		e.Phase=(e.Phase+.28)%(math.pi*2)
	end
	e.Position=nextp
	if activeTell then
		local target=victim and victim(e.TargetUserId) or nil
		local current=validVictim(e,target) and sameTarget(target,activeTell)
		local kind=activeTell.Kind
		if kind=="MudBurst" then
			activeTell.PriorRadius=Attack.FrontRadius(activeTell.Radius,activePrev)
			activeTell.FrontRadius=Attack.FrontRadius(activeTell.Radius,activeAlpha)
		end
		if not e.HitConsumed and current then
			local hit=false
			if kind=="Ranged" then
				local prior=activeTell.Origin:Lerp(activeTell.TargetPoint,activePrev)
				local projectile=activeTell.Origin:Lerp(activeTell.TargetPoint,activeAlpha)
				hit=distanceToSegment(target.Position,prior,projectile)<=activeTell.Radius and clear(activeTell.Origin,projectile) and clear(projectile,target.Position)
			elseif kind=="Dash" or kind=="Hold" then
				hit=distanceToSegment(target.Position,p,nextp)<=activeTell.Radius and clear(nextp,target.Position)
			elseif kind=="MudBurst" then
				hit=Attack.FrontCrosses(activeTell.Origin,e.AttackVictimPosition or target.Position,target.Position,activeTell.PriorRadius,activeTell.FrontRadius,activeTell.Radius) and clear(activeTell.Origin,target.Position)
			elseif activeAlpha>=.18 then
				if kind=="Sweep" then hit=Attack.SweepContains(activeTell.Origin,activeTell.Direction,target.Position,activeTell.Radius,activeTell.VerticalHalf) and clear(activeTell.Origin,target.Position)
				else hit=(target.Position-activeTell.Origin).Magnitude<=activeTell.Radius and clear(activeTell.Origin,target.Position) end
				e.HitConsumed=true -- one actual radial/arc pulse, never every frame.
			end
			if hit then
				e.HitConsumed=true
				local damage=Attack.PulseDamage(s.Damage,activeTell.PulseIndex or 1,activeTell.PulseCount or 1)
				local alive=callbacks.Damage and callbacks.Damage(target.UserId,damage,kind,e.Id,target.Generation,target.ExpeditionId)==true
				if kind=="Hold" and alive then
					local seconds=s.Boss and Attack.BossHoldSeconds or Attack.OrdinaryHoldSeconds
					local holdEnd=now+seconds;local holdId=activeTell.AttackId
					local accepted=callbacks.Hold and callbacks.Hold(target.UserId,holdEnd,e.Id,holdId,s.Boss and "Clamp" or "Hold",target.Generation,target.ExpeditionId)==true
					if accepted then
						e.HoldOwner=target.UserId;e.HoldId=holdId;e.HoldGeneration=target.Generation;e.HoldVehicleId=target.VehicleId;e.HoldExpeditionId=target.ExpeditionId;e.HoldStartedAt=now;e.HoldEndsAt=holdEnd
						e.HoldProgress=0;e.HoldExpectedSide=e.AttackCount%2==0 and 1 or -1;e.HoldSwitched=false
						state(e,"HOLDING",now,seconds);activeTell.EndsAt=holdEnd
						if s.Boss then beat(e,"Clamp",now,now+.45,target) end
					end
				end
			end
		end
		if current then e.AttackVictimPosition=target.Position end
		e.LastAttackAlpha=activeAlpha
		if e.State=="ACTIVE" and now>=e.StateEndsAt then
			local nextIndex=(activeTell.PulseIndex or 1)+1
			-- A triple pattern's later pulse gets a *new* visible tell,
			-- locked current direction and its own one-hit budget. There is
			-- no invisible chained attack or exposed plate between pulses.
			if current and nextIndex<=(activeTell.PulseCount or 1) and (target.Position-e.Position).Magnitude<=s.ThreatRange and clear(e.Position,target.Position) then
				beginPulse(e,s,target,now,activeTell.Kind,nextIndex,activeTell.PulseCount)
			else finishAttack(e,s,now) end
		end
	end
	if e.Velocity.Magnitude>.08 then
		local facing=s.Boss and vec(e.Velocity.X,0,e.Velocity.Z) or e.Velocity
		if facing.Magnitude>.08 then e.Heading=facing.Unit end
	elseif e.Telegraph and e.State=="TELL" then
		local facing=s.Boss and vec(e.Telegraph.Direction.X,0,e.Telegraph.Direction.Z) or e.Telegraph.Direction
		if facing.Magnitude>.08 then e.Heading=facing.Unit end
	end
end
return Rules
