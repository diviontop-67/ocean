--!nonstrict
-- Server-only registry. Ambient schools can remain client-decorative, but
-- targets held in this registry are the sole capture/Guard authority.
local Rules=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureRules")) else require("./CreatureRules")
local Catalog=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureCatalog")) else require("./CreatureCatalog")
local Capture=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureRules")) else require("./CaptureRules")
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
local function cloneActor(actor,zone)
	return {UserId=uidOf(actor),Position=actor.Pose.Position,WaterType=actor.WaterType,
		ZoneId=zone and zone.Id or actor.ZoneId,Generation=actor.Generation,
		Speed=actor.Velocity and actor.Velocity.Magnitude or 0,BrightLight=actor.SearchLightBright==true}
end
function Encounter.new(options)
	assert(type(options)=="table" and type(options.Now)=="function" and type(options.ClearPath)=="function","Encounter requires server clock and clearance")
	local self=setmetatable({},Encounter)
	self.Options=options;self.Zones={};self.Entities={};self.SpawnSlots={}
	self.Sequence=0;self.MaxEntities=math.clamp(options.MaxEntities or 80,1,128)
	self.Actors={};self.LastStep=0;self.LastRespawn=0;self.PrivateBoss={}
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
	for _,z in ipairs(world.Zones) do
		self:AddZone({Id=z.Id,WaterType=z.WaterType,Center=toVector(z.Center),HalfExtents=toVector(z.HalfExtents)})
	end
	-- Deterministic school-centre + member offsets, adapted from the legacy
	-- analytic school pattern; each visible catchable member still has its own
	-- server registry identity. No phantom client-decorative fish in the scoop.
	local groups={}
	for _,site in ipairs(world.SpawnSites) do
		if site.SchoolId then
			local g=groups[site.SchoolId] or {Sum=V.zero,Count=0}
			g.Sum+=toVector(site.Position);g.Count+=1;groups[site.SchoolId]=g
		end
	end
	local offsets={V.new(-2.3,0,-1.9),V.new(2.3,.45,-1.6),V.new(-1.2,-.5,2.0),V.new(1.8,.15,2.4)}
	local groupIndex={}
	for i,site in ipairs(world.SpawnSites) do
		local pos=toVector(site.Position);local radius=math.max(1,math.min(6,site.SafeRadius or 4))
		local phase=nil
		if site.SchoolId and groups[site.SchoolId] and groups[site.SchoolId].Count==4 then
			local g=groups[site.SchoolId]
			local ix=(groupIndex[site.SchoolId] or 0)+1;groupIndex[site.SchoolId]=ix
			local compact=g.Sum/g.Count+offsets[ix]
			local candidate={ZoneId=site.ZoneId,Position=compact,SafeRadius=4}
			if not world.IsSpawnSiteSafe or world.IsSpawnSiteSafe(candidate,4) then
				pos=compact;radius=3.4
				phase=(#site.SchoolId+string.byte(site.SchoolId,#site.SchoolId))*.231
			end
		end
		self:ConfigureSpawnSlot(site.Id,{SpeciesId=string.upper(site.SpeciesId),ZoneId=site.ZoneId,
			Position=pos,Center=pos,HalfExtents=V.new(radius,math.min(2,radius*.45),radius),
			SchoolId=site.SchoolId,Seed=1000+i*43,Phase=phase})
	end
	self.World=world
	self:Populate()
end
function Encounter:EnsureBoss(uid,actor,allowed)
	local old=self.PrivateBoss[uid] and self.Entities[self.PrivateBoss[uid]]
	if old and (not allowed or not active(actor)) and not old.Claim then
		old.State="CAPTURED";old.StateSince=self.Options.Now();self.PrivateBoss[uid]=nil
		return nil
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
	if e then self.PrivateBoss[uid]=e.Id end
	return e
end
function Encounter:ResolveZone(position,water)
	if not Capture.FiniteVector(position) then return nil end
	local best,bestVolume=nil,math.huge
	for _,zone in pairs(self.Zones) do
		if zone.WaterType==water and inBox(position,zone) then
			local v=zone.HalfExtents.X*zone.HalfExtents.Y*zone.HalfExtents.Z
			if v<bestVolume or (v==bestVolume and best and zone.Id<best.Id) then best,bestVolume=zone,v end
		end
	end
	return best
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
	local entity=Rules.New({Id=unique,SpeciesId=spec.SpeciesId,ZoneId=zone.Id,
		Center=spec.Center or zone.Center,HalfExtents=spec.HalfExtents or zone.HalfExtents,HabitatCenter=zone.Center,HabitatHalfExtents=zone.HalfExtents,
		Position=spec.Position,SizeClass=spec.SizeClass, SchoolId=spec.SchoolId,
		Seed=seeded,Phase=spec.Phase,PrivateOwner=spec.PrivateOwner},now)
	-- Spawn only in actual water. If first point is blocked, check bounded
	-- deterministic offsets around the supplied habitat marker, never roam map.
	local allowed=function(p)
		return inBox(p,zone) and (not self.Options.ValidPosition or self.Options.ValidPosition(p,species.Radius*Catalog.Scale(entity.SizeClass),zone))
	end
	if not allowed(entity.Position) then
		local found=false
		for i=1,12 do
			local a=i*2.399963;local r=math.min(zone.HalfExtents.X,zone.HalfExtents.Z)*(.18+.04*i)
			local p=zone.Center+V.new(math.cos(a)*r, math.sin(i*1.3)*zone.HalfExtents.Y*.38,math.sin(a)*r)
			if allowed(p) then entity.Position=p;entity.Center=p;found=true;break end
		end
		if not found then return nil,"NoSafeWater" end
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
		if active(a) and a.Pose and Capture.FiniteVector(a.Pose.Position) then
			local zone=self:ResolveZone(a.Pose.Position,a.WaterType)
			self.Actors[uidOf(a)]=cloneActor(a,zone)
		end
	end
end
function Encounter:Step()
	local now=self.Options.Now()
	self.LastStep=now
	local retire={}
	for id,e in pairs(self.Entities) do
		if e.State=="CAPTURED" or e.State=="QUARANTINED" then
			-- Captured registry entries are not reused. Fresh respawn receives a
			-- new immutable ID, so an old capture request cannot claim a new fish.
			if now-e.StateSince>1.5 then table.insert(retire,id) end
		else
			local nearest,dist=nil,math.huge
			for uid,a in pairs(self.Actors) do
				if a.ZoneId==e.ZoneId and a.WaterType==e.WaterType and (not e.PrivateOwner or uid==e.PrivateOwner) then
					local d=(a.Position-e.Position).Magnitude
					if d<dist or (d==dist and nearest and uid<nearest.UserId) then nearest,dist=a,d end
				end
			end
			Rules.Step(e,now,nearest,function(uid) return self.Actors[uid] end,{
				Clear=function(a,b) return self.Options.ClearPath(a,b,e) end,
				ValidPosition=function(b)
					return not self.Options.ValidPosition or self.Options.ValidPosition(b,Catalog.Get(e.SpeciesId).Radius*Catalog.Scale(e.SizeClass),self.Zones[e.ZoneId])
				end,
				Damage=function(uid,amount,kind,targetId)
					local a=self.Actors[uid]
					if a and self.Options.Damage then self.Options.Damage(uid,a.Generation,amount,"Creature:"..kind,targetId) end
				end,
				Hold=function(uid,untilTime,targetId)
					local a=self.Actors[uid]
					if a and self.Options.Hold then self.Options.Hold(uid,a.Generation,untilTime,targetId) end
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
		self.Entities[id]=nil
	end
	if now>=self.LastRespawn+1 then self.LastRespawn=now;self:Populate() end
end
function Encounter:ApplyControlForActor(uid,targetId,guardReduction,staggerGain)
	local a=self.Actors[uid];local e=self:Get(targetId)
	if not a or not self:CanSee(uid,e) or a.WaterType~=e.WaterType then return false,"InvalidTarget" end
	return Rules.ApplyControl(e,self.Options.Now(),guardReduction,staggerGain)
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
	for _,e in ipairs(self:Search(uid,position,water,115,36,true)) do table.insert(out,Rules.Snapshot(e)) end
	return out
end
function Encounter:Claim(e,token) return self:Get(e.Id)==e and Rules.Claim(e,token) end
function Encounter:Release(e,token) return self:Get(e.Id)==e and Rules.Release(e,token,self.Options.Now()) end
function Encounter:Secure(e,token) return self:Get(e.Id)==e and Rules.Secure(e,token,self.Options.Now()) end
function Encounter:Quarantine(e,token)
	if self:Get(e.Id)~=e or e.Claim~=token then return false end
	e.Claim=nil;e.State="QUARANTINED";e.StateSince=self.Options.Now();e.Velocity=V.zero
	return true
end
return Encounter
