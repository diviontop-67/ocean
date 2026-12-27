--!nonstrict
-- Server-only registry. Ambient schools can remain client-decorative, but
-- targets held in this registry are the sole capture/Guard authority.
local Rules=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureRules")) else require("./CreatureRules")
local Catalog=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureCatalog")) else require("./CreatureCatalog")
local Capture=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureRules")) else require("./CaptureRules")
local Lure=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureLureRules")) else require("./CreatureLureRules")
local V=if script then Vector3 else require("@lune/roblox").Vector3
local Encounter={}
Encounter.__index=Encounter
local function uidOf(actor) return actor.OwnerUserId or actor.UserId end
local function active(actor) return actor and (actor.Phase=="Flight" or actor.Phase=="Capture") end
local function inBox(p,zone)
	local d=p-zone.Center
	local h=zone.HalfExtents
	return math.abs(d.X)<=h.X and math.abs(d.Y)<=h.Y and math.abs(d.Z)<=h.Z
end
local function cloneActor(actor,zone,canonical)
	return {UserId=uidOf(actor),Position=actor.Pose.Position,WaterType=actor.WaterType,
		ZoneId=if canonical then zone and zone.Id or nil else zone and zone.Id or actor.ZoneId,Generation=actor.Generation,Phase=actor.Phase,
		VehicleId=actor.VehicleId,ExpeditionId=actor.ExpeditionId,WorldSessionId=actor.WorldSessionId,
		Speed=actor.Velocity and actor.Velocity.Magnitude or 0,BrightLight=actor.SearchLightBright==true}
end
function Encounter.new(options)
	assert(type(options)=="table" and type(options.Now)=="function" and type(options.ClearPath)=="function","Encounter requires server clock and clearance")
	local self=setmetatable({},Encounter)
	self.Options=options;self.Zones={};self.Entities={};self.SpawnSlots={}
	self.Sequence=0;self.MaxEntities=math.clamp(options.MaxEntities or 80,1,128)
	self.Actors={};self.LastStep=0;self.LastRespawn=0;self.PrivateBoss={};self.Lures={};self.LureCooldowns={};self.LureSerial=0
	return self
end
function Encounter:AddZone(zone)
	assert(type(zone)=="table" and type(zone.Id)=="string" and Capture.FiniteVector(zone.Center) and Capture.FiniteVector(zone.HalfExtents))
	assert(zone.HalfExtents.X>0 and zone.HalfExtents.Y>0 and zone.HalfExtents.Z>0)
	assert(not self.Zones[zone.Id],"Duplicate zone")
	self.Zones[zone.Id]=table.clone(zone)
end
local function toVector(p)
	return typeof(p)=="Vector3" and p or V.new(p.X,p.Y,p.Z)
end
function Encounter:ConfigureWorld(world)
	assert(type(world.ZoneAt)=="function"and type(world.RegionAt)=="function"and type(world.WaterSegment)=="function"and type(world.IsSpawnSiteSafe)=="function","Canonical habitat geometry required")
	self.World=world
	for _,z in ipairs(world.Zones)do
		self:AddZone({Id=z.Id,WaterType=z.WaterType,Center=toVector(z.Center),HalfExtents=toVector(z.HalfExtents),ReferencePosition=toVector(z.ReferencePosition or z.Center)})
	end
	-- The new radial catalogue already authors exact compact school members.
	-- Retain those positions and immutable slot IDs, not a second geometry
	-- solver which could relocate a member through an inner ring or dry land.
	local groups={}
 local sites=if world.GetEncounterSpawnSites then world.GetEncounterSpawnSites(Catalog.ZebraEnabled==true)else world.SpawnSites
	for _,site in ipairs(sites)do
		if site.SchoolId then
			local g=groups[site.SchoolId]or {Sum=V.zero,Count=0,Members={}}
			g.Sum+=toVector(site.Position);g.Count+=1;table.insert(g.Members,site);groups[site.SchoolId]=g
		end
	end
	local compact={}
	for id,g in pairs(groups)do
		if g.Count==4 then
			local center=g.Sum/g.Count;local safe=true
			for _,site in ipairs(g.Members)do
				if (toVector(site.Position)-center).Magnitude>5 or not world.IsSpawnSiteSafe(site,4)then safe=false;break end
			end
			if safe then compact[id]=(#id+string.byte(id,#id))*.231 end
		end
	end
	for i,site in ipairs(sites)do
  if string.upper(site.SpeciesId)=="ZEBRAANGELFISH"and not world.IsSpawnSiteSafe(site,10)then continue end
		local pos=toVector(site.Position);local phase=site.SchoolId and compact[site.SchoolId]
		local safeRadius=math.max(1,math.min(6,site.SafeRadius or 4))
		local radius=if phase then 3.4 else safeRadius
		self:ConfigureSpawnSlot(site.Id,{SpeciesId=string.upper(site.SpeciesId),ZoneId=site.ZoneId,
			Position=pos,Center=pos,HalfExtents=V.new(radius,math.min(2,radius*.45),radius),
			SchoolId=site.SchoolId,Seed=1000+i*43,Phase=phase,SafeRadius=safeRadius})
	end
	self:Populate()
end
local function bossTrip(actor)
	if not actor then return nil end
	if type(actor.ExpeditionId)=="string" and #actor.ExpeditionId>0 then return actor.ExpeditionId end
	return tostring(actor.WorldSessionId)..":"..tostring(actor.Generation)..":"..tostring(actor.VehicleId)
end
function Encounter:RetirePrivateBoss(uid)
	local id=self.PrivateBoss[uid];local old=id and self.Entities[id]
	if not old then self.PrivateBoss[uid]=nil;return true end
	if old.Claim then
		-- Actual accepted exclusive receipt may still be settling; never
		-- free or recycle that identity for a new trip or another owner.
		old.RetireAfterClaim=true;return false
	end
	if old.HoldOwner then
		if self.Options.ReleaseHold then self.Options.ReleaseHold(old.HoldOwner,old.HoldGeneration,old.HoldExpeditionId,old.Id,old.HoldId) end
		Rules.ClearHold(old)
	end
	if old.State~="CAPTURED" and old.State~="QUARANTINED" then
		old.State="QUARANTINED";old.StateSince=self.Options.Now();old.Velocity=V.zero
	end
	self.Entities[id]=nil;self.PrivateBoss[uid]=nil
	return true
end
function Encounter:EnsureBoss(uid,actor,allowed)
	local old=self.PrivateBoss[uid] and self.Entities[self.PrivateBoss[uid]]
	local trip=bossTrip(actor)
	if old and (not allowed or not active(actor) or old.PrivateExpedition~=trip or old.RetireAfterClaim) then
		if not self:RetirePrivateBoss(uid) then return nil end
		old=nil
	end
	if old then return old end
	if not allowed or not self.World or not active(actor) or actor.FrameId~="KRAKEN-04" or actor.WaterType~="Freshwater" then return nil end
	local z=self:ResolveZone(actor.Pose.Position,actor.WaterType)
	if not z or z.Id~="DeepGrotto" then return nil end
	local p=toVector(self.World.MiremawAnchor)
	if (actor.Pose.Position-p).Magnitude>52 then return nil end
	local arena=self.World.MiremawArena
	local ext=arena and arena.MaxCenterOffset and toVector(arena.MaxCenterOffset) or V.new(6,2.5,6)
	local e=self:Spawn({SpeciesId="MIREMAW",ZoneId="DeepGrotto",Position=p,Center=p,HalfExtents=ext,PrivateOwner=uid,SizeClass="Standard",Seed=uid%104729+1})
	if e then
		e.PrivateExpedition=trip;self.PrivateBoss[uid]=e.Id
		Rules.BeginBossOrbit(e,cloneActor(actor,z,self.World~=nil),self.Options.Now())
	end
	return e
end
function Encounter:ResolveZone(position,water)
	if not Capture.FiniteVector(position)then return nil end
	if self.World then
		local zone=self.World.ZoneAt(position)
		return zone and zone.WaterType==water and self.Zones[zone.Id]or nil
	end
	-- Synthetic explicit AddZone-only rule fixtures retain their local box.
	local best,bestVolume=nil,math.huge
	for _,zone in pairs(self.Zones)do
		if zone.WaterType==water and inBox(position,zone)then
			local v=zone.HalfExtents.X*zone.HalfExtents.Y*zone.HalfExtents.Z
			if v<bestVolume or (v==bestVolume and best and zone.Id<best.Id)then best,bestVolume=zone,v end
		end
	end
	return best
end
-- A real contact/ray can cross adjacent habitats in the *same water*;
-- ecology movement/lure attraction may optionally require its own habitat.
-- No new depth certification on the target or sonar beyond the actual
-- carrier; the canonical segment simply cannot cross land, bottom or salt.
function Encounter:WaterPath(from,to,zoneId)
	if not Capture.FiniteVector(from)or not Capture.FiniteVector(to)then return false end
	if not self.World then return true end
	local a,b=self.World.RegionAt(from),self.World.RegionAt(to)
	return a~=nil and b~=nil and a.Id==b.Id and a.WaterType==b.WaterType and self.World.WaterSegment(from,to,0,0,a.Id,zoneId)==true
end
function Encounter:_clear(from,to,e,actor,zoneId)
	return self:WaterPath(from,to,zoneId)and self.Options.ClearPath(from,to,e,actor)==true
end
-- Full body envelopes from the actual canonical game size. Ordinary fish
-- can pitch with their heading, so enclose their complete tapered length
-- plus radial thickness in a conservative sphere. Giant heading is
-- horizontal: use its certified length/height and broad horizontal radius.
function Encounter:_bodyExtent(species,size)
	if species.Boss and self.World then
		local arena=self.World.MiremawArena
		local width=arena.MaxEncounterHalfWidth or arena.MaxEncounterHalfHeight
		return math.sqrt((arena.MaxEncounterLength*.5)^2+width^2),arena.MaxEncounterHalfHeight
	end
	local scale=Catalog.Scale(size)
	local halfLength=species.Length*.5*scale;local radial=species.Radius*scale
	local radius=math.sqrt(halfLength^2+radial^2)
	return radius,radius
end
-- Full certified giant envelope, not a generic small sphere fallback.
function Encounter:_bossPositionSafe(p)
	local arena=self.World and self.World.MiremawArena
	if not arena then return self.World==nil end
	local center,offset,ext=toVector(arena.Center),toVector(arena.MaxCenterOffset),toVector(arena.HalfExtents)
	local d=p-center;local hr,hh=self:_bodyExtent(Catalog.Get("MIREMAW"),"Standard")
	return math.abs(d.X)<=offset.X+1e-5 and math.abs(d.Y)<=offset.Y+1e-5 and math.abs(d.Z)<=offset.Z+1e-5 and
		math.abs(d.X)+hr<=ext.X and math.abs(d.Z)+hr<=ext.Z and math.abs(d.Y)+hh<=ext.Y and p.Y-hh>=arena.MinBodyClearY
end
function Encounter:_bodyPath(from,to,zone,species,size)
	if not zone or not Capture.FiniteVector(from)or not Capture.FiniteVector(to)then return false end
	if species.Boss and (not self:_bossPositionSafe(from)or not self:_bossPositionSafe(to))then return false end
	if not self.World then return inBox(from,zone)and inBox(to,zone)end
	local z1,z2=self:ResolveZone(from,zone.WaterType),self:ResolveZone(to,zone.WaterType)
	local r=self.World.RegionAt(from)
	if not z1 or z1.Id~=zone.Id or not z2 or z2.Id~=zone.Id or not r or r.WaterType~=zone.WaterType then return false end
	local radius,height=self:_bodyExtent(species,size)
	return self.World.WaterSegment(from,to,radius,height,r.Id,zone.Id)==true
end
function Encounter:_nativeBody(p,zone,species,size)
	local radius,height=self:_bodyExtent(species,size)
	if species.Boss and self.Options.ValidBossBody then return self.Options.ValidBossBody(p,radius,height,zone)==true end
	return not self.Options.ValidPosition or self.Options.ValidPosition(p,radius,zone)==true
end
function Encounter:_moveSafe(e,from,to)
	local species=Catalog.Get(e.SpeciesId);local zone=self.Zones[e.ZoneId]
	if not species or not self:_bodyPath(from,to,zone,species,e.SizeClass)then return false end
	local radius,height=self:_bodyExtent(species,e.SizeClass)
	if species.Boss and self.Options.ValidBossSweep then return self.Options.ValidBossSweep(from,to,radius,height,zone)==true end
	if not species.Boss and self.Options.ValidCreatureSweep then return self.Options.ValidCreatureSweep(from,to,radius,height,zone)==true end
	-- Headless fixture/legacy native callback: original center ray plus
	-- actual endpoint overlap. Production supplies exact swept native volume.
	return self.Options.ClearPath(from,to,e)==true and self:_nativeBody(to,zone,species,e.SizeClass)
end
function Encounter:_count()
	local n=0;for _ in pairs(self.Entities) do n+=1 end;return n
end
function Encounter:Spawn(spec)
	local zone=self.Zones[spec.ZoneId]
	local species=Catalog.Get(spec.SpeciesId)
	if not zone or not species or not Catalog.InZone(spec.SpeciesId,zone.Id,zone.WaterType) then return nil,"BadHabitat" end
	if self:_count()>=self.MaxEntities then return nil,"RegistryFull" end
	self.Sequence+=1
	local unique=tostring(self.Options.WorldId or "world").."/"..tostring(self.Sequence)
	local seeded=spec.Seed or self.Sequence+1981
	local now=self.Options.Now()
	local center=spec.Center or spec.Position or zone.ReferencePosition or zone.Center
	local patrol=spec.HalfExtents or (self.World and V.new(4,1.5,4)or zone.HalfExtents)
	local entity=Rules.New({Id=unique,SpeciesId=spec.SpeciesId,ZoneId=zone.Id,
		Center=center,HalfExtents=patrol,HabitatCenter=species.Boss and center or zone.Center,HabitatHalfExtents=species.Boss and patrol or zone.HalfExtents,
		Position=spec.Position,SizeClass=spec.SizeClass,SchoolId=spec.SchoolId,
		Seed=seeded,Phase=spec.Phase,PrivateOwner=spec.PrivateOwner},now)
	local function allowed(p)
		if not self:_bodyPath(p,p,zone,species,entity.SizeClass)then return false end
		if self.World and not species.Boss and spec.SpawnSlot then
			local radius=self:_bodyExtent(species,entity.SizeClass)
			if not self.World.IsSpawnSiteSafe({ZoneId=zone.Id,Position=p,SafeRadius=radius},radius)then return false end
		end
		return self:_nativeBody(p,zone,species,entity.SizeClass)
	end
	if not allowed(entity.Position)then
		if species.Boss then return nil,"NoSafeArena"end
		local found=false
		-- A ring's AABB center is not its habitat. Retry only nearby authored
		-- slot water, never teleport a missing fish into an unrelated band.
		local origin=entity.Position
		local reach=math.max(1,math.min(6,spec.SafeRadius or 4))
		for i=1,12 do
			local a=i*2.399963
			local p
			if self.World then
				local r=reach*(.20+.065*i)
				p=origin+V.new(math.cos(a)*r,math.sin(i*1.3)*math.min(1,reach*.2),math.sin(a)*r)
			else
				local r=math.min(zone.HalfExtents.X,zone.HalfExtents.Z)*(.18+.04*i)
				p=zone.Center+V.new(math.cos(a)*r,math.sin(i*1.3)*zone.HalfExtents.Y*.38,math.sin(a)*r)
			end
			if allowed(p)then entity.Position=p;entity.Center=p;found=true;break end
		end
		if not found then return nil,"NoSafeWater"end
	end
	entity.SpawnSlot=spec.SpawnSlot
	self.Entities[unique]=entity
	return entity
end
function Encounter:ConfigureSpawnSlot(id,spec)
	assert(type(id)=="string" and not self.SpawnSlots[id],"Invalid spawn slot")
	local copy=table.clone(spec);copy.SpawnSlot=id
	self.SpawnSlots[id]={Spec=copy,NextAt=0}
end
function Encounter:Populate()
	-- Stable order avoids pairs-order-dependent school IDs and position seeds.
	local ids={};for id in pairs(self.SpawnSlots) do table.insert(ids,id) end;table.sort(ids)
	local now=self.Options.Now()
	for _,id in ipairs(ids) do
		local slot=self.SpawnSlots[id]
		if now>=slot.NextAt and (not slot.EntityId or not self.Entities[slot.EntityId]) then
			local e=self:Spawn(slot.Spec)
			if e then slot.EntityId=e.Id else slot.NextAt=now+5 end
		end
	end
end
function Encounter:Get(id)
	return type(id)=="string" and self.Entities[id] or nil
end
function Encounter:CanSee(uid,e)
	return e and e.State~="CAPTURED" and e.State~="QUARANTINED" and (not e.PrivateOwner or e.PrivateOwner==uid)
end
function Encounter:SetActors(actors)
	table.clear(self.Actors)
	for _,a in ipairs(actors or {}) do
		if active(a)and a.Pose and Capture.FiniteVector(a.Pose.Position)then
			local region=self.World and self.World.RegionAt(a.Pose.Position)
			if self.World and (not region or region.WaterType~=a.WaterType)then continue end
			local zone=self:ResolveZone(a.Pose.Position,a.WaterType)
			self.Actors[uidOf(a)]=cloneActor(a,zone,self.World~=nil)
		end
	end
	self:_pruneLures()
end
function Encounter:_pruneLures()
	local now=self.Options.Now()
	for uid,l in pairs(self.Lures)do if not Lure.ActorMatches(l,self.Actors[uid],now) then self.Lures[uid]=nil end end
	for uid,ready in pairs(self.LureCooldowns)do if now>=ready then self.LureCooldowns[uid]=nil end end
end
function Encounter:LureReadyAt(uid)
	local t=self.LureCooldowns[uid];return t and t>self.Options.Now() and t or 0
end
function Encounter:RemoveLure(uid)
	-- A trip change/departure removes the real marker, not the same-world
	-- cooldown. A reconnect cannot renew the tool immediately.
	self.Lures[uid]=nil
end
function Encounter:LureFor(uid,a)
	local l=self.Lures[uid]
	if not l or not a or not a.Pose or not Capture.FiniteVector(a.Pose.Position) then return nil end
	local z=self:ResolveZone(a.Pose.Position,a.WaterType)
	if not z or not Lure.ActorMatches(l,cloneActor(a,z,self.World~=nil),self.Options.Now()) then self:RemoveLure(uid);return nil end
	return Lure.View(l)
end
function Encounter:DeployLure(uid,a,speciesId)
	local p=Lure.Profile(speciesId);local now=self.Options.Now()
	if not p or not a or uidOf(a)~=uid or a.Phase~="Flight" or not a.Pose or not Capture.FiniteVector(a.Pose.Position) or a.WorldSessionId~=self.Options.WorldId then return false,"LureUnavailable" end
	if self:LureReadyAt(uid)>now then return false,"LureCooling" end
	if self:LureFor(uid,a) then return false,"LureActive" end
	local position=a.Pose.Position;local zone=self:ResolveZone(position,a.WaterType)
	if not zone or position.Y>=0 or not Catalog.InZone(speciesId,zone.Id,a.WaterType) then return false,"LureHabitat" end
	if self.World then
		local region=self.World.RegionAt(position)
		if not region or region.WaterType~=zone.WaterType then return false,"LureHabitat"end
		if self.World.WaterSegment(position,position,.6,.6,region.Id,zone.Id)~=true then return false,"LureObstructed"end
	end
	local actor=cloneActor(a,zone,self.World~=nil)
	if p.Dim and (actor.BrightLight or actor.Speed>4) then return false,"DimLightRequired" end
	if self.Options.ValidPosition and not self.Options.ValidPosition(position,.6,zone) then return false,"LureObstructed" end
	if not self:_clear(a.Pose.Position,position,nil,a,zone.Id)then return false,"LureObstructed"end
	local count=0;for _ in pairs(self.Lures)do count+=1 end
	if count>=Lure.MaxActive then return false,"LureBusy" end
	local cooling=0
	for former,ready in pairs(self.LureCooldowns)do
		if now>=ready then self.LureCooldowns[former]=nil else cooling+=1 end
	end
	-- Bounded fail-closed same-world churn ledger: never evict a live cooldown
	-- just to let a freshly rejoined player bypass it.
	if cooling>=Lure.MaxCooldowns then return false,"LureBusy" end
	self.LureSerial+=1
	local lure=Lure.New(uid,actor,speciesId,"lure/"..self.LureSerial,position,now)
	if not lure then return false,"LureUnavailable" end
	self.Lures[uid]=lure;self.LureCooldowns[uid]=now+Lure.Cooldown
	return true,Lure.View(lure)
end
function Encounter:SetEnvironmentProvider(provider)
	assert(type(provider)=="function","Expected authoritative event provider");self.Options.Environment=provider
end
function Encounter:EventAt(position,water,regionId)
	local event=self.Options.Environment and self.Options.Environment()
	local now=self.Options.Now()
	if type(event)~="table" or event.Phase~="Active" or type(event.StartsAt)~="number" or type(event.EndsAt)~="number" or
		now<event.StartsAt or now>=event.EndsAt or event.WaterType~=water or not Capture.FiniteVector(event.Center) or
		type(event.Radius)~="number" or event.Radius<=0 or not Capture.FiniteVector(position) then return nil end
	local region=regionId
	if self.World then
		local actual=self.World.RegionAt(position)
		if not actual or actual.WaterType~=water or (regionId and regionId~=actual.Id)then return nil end
		region=actual.Id
	end
	if event.RegionId~=region then return nil end
	-- Canonical EnvironmentalEventService uses signed world Y below sea level,
	-- not positive depth meters. Match the same authoritative cylinder.
	local depth=position.Y
	if type(event.DepthMin)=="number" and depth<event.DepthMin then return nil end
	if type(event.DepthMax)=="number" and depth>event.DepthMax then return nil end
	local delta=position-event.Center
	if delta.X^2+delta.Z^2>event.Radius^2 then return nil end
	return event.Kind
end
function Encounter:Step()
	local now=self.Options.Now()
	self.LastStep=now
	self:_pruneLures()
	local interests=if next(self.Lures)then Lure.Assign(self.Lures,self.Entities,now,function(a,b,e)return self:_clear(a,b,e,nil,e.ZoneId)end)else {}
	local retire={}
	for id,e in pairs(self.Entities) do
		if e.State=="CAPTURED" or e.State=="QUARANTINED" then
			-- Captured registry entries are not reused. Fresh respawn receives a
			-- new immutable ID, so an old capture request cannot claim a new fish.
			if now-e.StateSince>1.5 then table.insert(retire,id) end
		else
			local nearest,dist=nil,math.huge
			for uid,a in pairs(self.Actors) do
				if a.WaterType==e.WaterType and (not e.PrivateOwner or uid==e.PrivateOwner) then
					local d=(a.Position-e.Position).Magnitude
					if a.ZoneId~=e.ZoneId and d>((Catalog.Get(e.SpeciesId).ThreatRange or 3)+3) then continue end
					if d<dist or (d==dist and nearest and uid<nearest.UserId) then nearest,dist=a,d end
				end
			end
			local event=self:EventAt(e.Position,e.WaterType)
			e.EventCue=event=="SiltBloom" and e.SpeciesId=="GLOWGILL" and "GlowMarkings" or nil
			local pace=event=="Stormfront" and 1.20 or event=="Whirlpool" and 1.08 or 1
			local aggro=e.ProvokedBy and self.Actors[e.ProvokedBy]
			if aggro and now<(e.ProvokedUntil or 0) and aggro.WaterType==e.WaterType and
				(not e.PrivateOwner or e.PrivateOwner==aggro.UserId) and (aggro.Position-e.Position).Magnitude<=(Catalog.Get(e.SpeciesId).ThreatRange or 0) then
				nearest=aggro
			end
			Rules.Step(e,now,nearest,function(uid) return self.Actors[uid] end,{
				Pace=pace,Lure=interests[e.Id],
				Clear=function(a,b)return self:_clear(a,b,e)end,
				ValidMove=function(a,b)return self:_moveSafe(e,a,b)end,
				Damage=function(uid,amount,kind,targetId,gen,trip)
					local a=self.Actors[uid]
					return a and a.Generation==gen and a.ExpeditionId==trip and self.Options.Damage and self.Options.Damage(uid,gen,amount,"Creature:"..kind,targetId,trip)==true or false
				end,
				Hold=function(uid,untilTime,targetId,holdId,kind,gen,trip)
					local a=self.Actors[uid]
					return a and a.Generation==gen and a.ExpeditionId==trip and self.Options.Hold and self.Options.Hold(uid,gen,untilTime,targetId,trip,holdId,kind)==true or false
				end,
				ResolveHold=function(uid,targetId,holdId,gen,trip)
					local a=self.Actors[uid]
					return a and a.Generation==gen and a.ExpeditionId==trip and self.Options.ResolveHold and self.Options.ResolveHold(uid,gen,trip,targetId,holdId) or nil
				end,
				IsHoldCurrent=if self.Options.IsHoldCurrent then function(uid,targetId,holdId,gen,trip)
					local a=self.Actors[uid]
					return a and a.Generation==gen and a.ExpeditionId==trip and self.Options.IsHoldCurrent(uid,gen,trip,targetId,holdId)==true or false
				end else nil,
				HoldMotion=function(uid,targetId,holdId,kind,untilTime,gen,trip)
					local a=self.Actors[uid]
					return a and a.Generation==gen and a.ExpeditionId==trip and self.Options.SetCreatureHoldMotion and self.Options.SetCreatureHoldMotion(uid,gen,trip,targetId,holdId,kind,untilTime)==true or false
				end,
				ReleaseHold=function(uid,targetId,holdId,gen,trip)
					if self.Options.ReleaseHold then self.Options.ReleaseHold(uid,gen,trip,targetId,holdId) end
				end,
			})
		end
	end
	for _,id in ipairs(retire) do
		local e=self.Entities[id]
		if e and e.SpawnSlot and self.SpawnSlots[e.SpawnSlot] then
			local slot=self.SpawnSlots[e.SpawnSlot]
			slot.EntityId=nil;slot.NextAt=now+12
		end
		if e and e.PrivateOwner and self.PrivateBoss[e.PrivateOwner]==id then self.PrivateBoss[e.PrivateOwner]=nil end
		self.Entities[id]=nil
	end
	if now>=self.LastRespawn+1 then self.LastRespawn=now;self:Populate() end
end
function Encounter:ApplyControlForActor(uid,targetId,guardReduction,staggerGain,kind,slow)
	local a=self.Actors[uid];local e=self:Get(targetId)
	if not a or not self:CanSee(uid,e) or a.WaterType~=e.WaterType then return false,"InvalidTarget" end
	local now=self.Options.Now()
	local ok,result=Rules.ApplyControl(e,now,guardReduction,staggerGain,kind,slow)
	if ok then
		local species=Catalog.Get(e.SpeciesId)
		if not species.Passive then
			e.ProvokedBy=uid;e.ProvokedUntil=now+4
			if e.State=="CRUISE" then e.NextAttackAt=math.min(e.NextAttackAt,now+1.0) end
		elseif e.SpeciesId=="PEBBLEFIN" and e.State=="CRUISE" then
			Rules.OnMiss(e,a.Position,now)
		end
	end
	return ok,result
end
function Encounter:ApplyControl(targetId,guardReduction,staggerGain)
	local e=self:Get(targetId);if not e then return false,"UnknownTarget" end
	return Rules.ApplyControl(e,self.Options.Now(),guardReduction,staggerGain)
end
function Encounter:Search(uid, position, water, range, maxCount, includeClaimed)
	local found={}
	if not Capture.FiniteVector(position) then return found end
	for _,e in pairs(self.Entities) do
		if self:CanSee(uid,e) and e.WaterType==water and (includeClaimed or not e.Claim) then
			local d=(e.Position-position).Magnitude
			if d<=range then table.insert(found,{Distance=d,Entity=e}) end
		end
	end
	table.sort(found,function(a,b) return a.Distance==b.Distance and a.Entity.Id<b.Entity.Id or a.Distance<b.Distance end)
	local out={}
	for i=1,math.min(#found,maxCount or 24) do out[i]=found[i].Entity end
	return out
end
function Encounter:Visible(uid,position,water)
	local out={}
	for _,e in ipairs(self:Search(uid,position,water,115,36,true)) do
		local snapshot=Rules.Snapshot(e);local w=self:WindowStatus(uid,e)
		snapshot.CaptureCooldownUntil=w and w.CooldownUntil or 0
		table.insert(out,snapshot)
	end
	return out
end
-- Per-owner timed capture window on immutable registry ID. A Cancel/rejoin
-- cannot silently restart the same fish's timer; other owners keep their
-- independent windows and never lose a claimed/secured specimen.
local ESCAPE_COOLDOWN=8
function Encounter:WindowStatus(uid,e)
	local w=e and e.CaptureWindows and e.CaptureWindows[uid]
	if not w then return nil end
	local now=self.Options.Now()
	local cooldown=now>=w.Deadline and math.max(w.Deadline+ESCAPE_COOLDOWN,w.CooldownUntil or 0) or 0
	return {Id=w.Id,StartedAt=w.StartedAt,Deadline=w.Deadline,CooldownUntil=cooldown}
end
function Encounter:ExpireCaptureWindow(uid,e,actorPosition)
	if not e or self:Get(e.Id)~=e or not e.CaptureWindows then return false end
	local w=e.CaptureWindows[uid];local now=self.Options.Now()
	if not w or now+1e-5<w.Deadline then return false end
	w.CooldownUntil=w.Deadline+ESCAPE_COOLDOWN
	if not w.Fled and now<w.CooldownUntil then
		w.Fled=true
		if not e.Claim and e.State~="CAPTURED" and e.State~="QUARANTINED" and now>=(e.TimeoutFleeUntil or 0) then
			local direction=Capture.FiniteVector(actorPosition) and e.Position-actorPosition or e.Heading
			if direction.Magnitude<.001 then direction=e.Heading end
			if direction.Magnitude>.001 then e.TimeoutFleeDirection=direction.Unit;e.TimeoutFleeUntil=now+2.4 end
		end
	end
	return true
end
function Encounter:CanOpenCaptureWindow(uid,e,actorPosition)
	local now=self.Options.Now();local old=e and e.CaptureWindows and e.CaptureWindows[uid]
	if old and now>=old.Deadline and now<old.Deadline+ESCAPE_COOLDOWN then
		self:ExpireCaptureWindow(uid,e,actorPosition)
		return false,"FishFled"
	end
	return true
end
function Encounter:OpenCaptureWindow(uid,e,duration,actorPosition)
	if not self:CanSee(uid,e) or e.Claim or type(duration)~="number" or duration<=0 then return false,nil,"TargetUnavailable" end
	local now=self.Options.Now();local windows=e.CaptureWindows
	local old=windows[uid]
	if old and now<old.Deadline then return true,old end
	if old and now<old.Deadline+ESCAPE_COOLDOWN then
		self:ExpireCaptureWindow(uid,e,actorPosition);return false,nil,"FishFled"
	end
	local count=0
	for k,w in pairs(windows) do
		if now>w.Deadline+ESCAPE_COOLDOWN+60 then windows[k]=nil else count+=1 end
	end
	if not old and count>=32 then return false,nil,"TargetBusy" end
	e.WindowSerial+=1
	local w={Id=e.Id.."/window/"..e.WindowSerial,StartedAt=now,Deadline=now+duration,CooldownUntil=0,Fled=false}
	windows[uid]=w;return true,w
end
function Encounter:OnMiss(e,actorPosition,uid)
	if e and self:Get(e.Id)==e then
		local now=self.Options.Now();Rules.OnMiss(e,actorPosition,now)
		if not Catalog.Get(e.SpeciesId).Passive and e.State=="CRUISE" then
			e.ProvokedBy=uid;e.ProvokedUntil=now+4;e.NextAttackAt=math.min(e.NextAttackAt,now+1.1)
		end
	end
end
function Encounter:HoldFor(uid)
	for _,e in pairs(self.Entities) do if e.HoldOwner==uid then return {TargetId=e.Id,EndsAt=e.HoldEndsAt,Progress=e.HoldProgress or 0,ExpectedSide=e.HoldExpectedSide} end end
	return nil
end
-- A failed or voluntarily abandoned stabilization ends that owner's actual
-- window and releases a natural flee/cooldown. Other owners retain their
-- own independent windows. Cannot extend or renew a claim by re-entering.
function Encounter:FailCaptureChallenge(uid,e,actorPosition)
	if not e or self:Get(e.Id)~=e or e.Claim or not e.CaptureWindows then return false end
	local w=e.CaptureWindows[uid];if not w then return false end
	local now=self.Options.Now();w.Deadline=now;w.CooldownUntil=now+ESCAPE_COOLDOWN;w.Fled=false
	return self:ExpireCaptureWindow(uid,e,actorPosition)
end
function Encounter:Claim(e,token,owner,now,endsAt,stage,vehicleId,expeditionId,frameId)
	if self:Get(e.Id)~=e or not Rules.Claim(e,token,owner,now,endsAt,stage,vehicleId,expeditionId,frameId) then return false end
	-- A previously broken hold cannot remain attached indefinitely while the
	-- claimed creature's normal movement is suspended for the challenge.
	if e.HoldOwner then
		if self.Options.ReleaseHold then self.Options.ReleaseHold(e.HoldOwner,e.HoldGeneration,e.HoldExpeditionId,e.Id,e.HoldId) end
		Rules.ClearHold(e)
	end
	return true
end
function Encounter:BeginRetrieve(e,token,owner,now,endsAt,vehicleId,expeditionId,frameId)
	return self:Get(e.Id)==e and Rules.BeginRetrieve(e,token,owner,now,endsAt,vehicleId,expeditionId,frameId)
end
function Encounter:_finishPrivateClaim(e)
	if e.PrivateOwner and e.RetireAfterClaim and self.PrivateBoss[e.PrivateOwner]==e.Id then self:RetirePrivateBoss(e.PrivateOwner) end
end
function Encounter:Release(e,token)
	if self:Get(e.Id)~=e or not Rules.Release(e,token,self.Options.Now()) then return false end
	self:_finishPrivateClaim(e);return true
end
function Encounter:Secure(e,token)
	if self:Get(e.Id)~=e or not Rules.Secure(e,token,self.Options.Now()) then return false end
	self:_finishPrivateClaim(e);return true
end
function Encounter:Quarantine(e,token)
	if self:Get(e.Id)~=e or e.Claim~=token then return false end
	Rules.ClearClaim(e);e.State="QUARANTINED";e.StateSince=self.Options.Now();e.Velocity=V.zero
	self:_finishPrivateClaim(e);return true
end
return Encounter
