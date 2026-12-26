--!nonstrict
-- Local v1.2 original SFX routing. Only imported, verified Sound templates
-- may play. The authored local WAVs do not imply a published Roblox asset ID.
local Audio={};Audio.__index=Audio
local REGIONS={Dock="Ambience.Dock",Freshwater="Ambience.Freshwater",Saltwater="Ambience.Saltwater",DeepGrotto="Ambience.DeepGrotto",Aquarium="Ambience.Aquarium"}
local EVENTS={Stormfront="Event.StormfrontLoop",Whirlpool="Event.WhirlpoolLoop",SiltBloom="Event.SiltBloomLoop"}
-- Distinct semantic one-shot keys have independent rate/dedupe budgets, but
-- intentionally reuse verified original source clips with their own pitch/gain.
local SOURCE_ALIASES={["Capture.TargetConfirm"]="Capture.Servo",["Fish.NeedleFlick"]="Fish.DartWhoosh",
	["Miremaw.TellWarning"]="Sonar.HeavySignal",["Miremaw.TetherStrain"]="Capture.Servo",
	["Aquarium.RareExhibit"]="Reward.Discovery"}
local function defaultRegistry()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12");local t=v and v:FindFirstChild("Templates")
	return t and t:FindFirstChild("Audio")
end
local function defaultAmbienceVolume()
	local p=game:GetService("Players").LocalPlayer;local n=p and tonumber(p:GetAttribute("TT_AmbienceVolume"));return math.clamp(n or 1,0,1)
end
local function defaultVolume()
	local p=game:GetService("Players").LocalPlayer
	local n=p and tonumber(p:GetAttribute("TT_SfxVolume"));return math.clamp(n or 1,0,1)
end
local function defaultSpeciesRarity(id)
	local rs=game:GetService("ReplicatedStorage");local shared=rs:FindFirstChild("SubcaptureShared")
	local module=shared and shared:FindFirstChild("CreatureCatalog")
	if not module then return nil end
	local ok,c=pcall(require,module);local species=ok and c.Get(id) or nil
	return species and species.Rarity or nil
end
local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function vec(p)return typeof(p)=="Vector3" and finite(p.X) and finite(p.Y) and finite(p.Z) end
function Audio.new(opts)
	opts=opts or {};return setmetatable({mobile=opts.mobile==true,registry=opts.registry or defaultRegistry,volume=opts.volume or defaultVolume,ambienceVolume=opts.ambienceVolume or defaultAmbienceVolume,playSound=opts.playSound or function(sound)sound:Play()end,
		now=opts.now or function()return workspace:GetServerTimeNow()end,speciesRarity=opts.speciesRarity or defaultSpeciesRarity,loops={},oneshots={},seen={},seenOrder={},last={},missing={}},Audio)
end
function Audio:_root()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12SFX";self.root.Parent=game:GetService("SoundService") end
	if not self.spatial or not self.spatial.Parent then self.spatial=Instance.new("Folder");self.spatial.Name="ClientV12SpatialSFX";self.spatial.Parent=workspace end
end
function Audio:_sound(key,parent,loop)
	local reg=self.registry();local sourceKey=SOURCE_ALIASES[key] or key;local source=reg and reg:FindFirstChild((sourceKey:gsub("%.","_")))
	if not source or not source:IsA("Sound") or source:GetAttribute("TT_VerifiedCue")~=true or source.SoundId=="" then self.missing[key]=true;return nil end
	local s=source:Clone();s.Name=key;s.Volume=0;s.Looped=loop==true;s.Parent=parent
	return s
end
function Audio:_dedupe(id)
	if type(id)~="string" or id=="" then return true end
	if self.seen[id] then return false end
	self.seen[id]=true;self.seenOrder[#self.seenOrder+1]=id
	if #self.seenOrder>160 then local old=table.remove(self.seenOrder,1);self.seen[old]=nil end
	return true
end
function Audio:PlayCue(key,position,eventId,gain,pitch)
	if type(key)~="string" or #key>64 then return false end
	if position~=nil and not vec(position) then return false end
	local now=self.now()
	if self.last[key] and now-self.last[key]<.10 then return false end
	if not self:_dedupe(eventId) then return false end
	self.last[key]=now;self:_root()
	local maxShots=self.mobile and 5 or 9
	if #self.oneshots>=maxShots then return false end
	local parent=self.root;local emitter=nil
	if position then
		emitter=Instance.new("Part");emitter.Name="TrustedCueSource";emitter.Size=Vector3.one*.10;emitter.Position=position
		emitter.Anchored=true;emitter.Transparency=1;emitter.CanCollide=false;emitter.CanTouch=false;emitter.CanQuery=false;emitter.CastShadow=false;emitter.Parent=self.spatial;parent=emitter
	end
	local sound=self:_sound(key,parent,false)
	if not sound then if emitter then emitter:Destroy() end;return false end
	if position then sound.RollOffMode=Enum.RollOffMode.InverseTapered;sound.RollOffMinDistance=9;sound.RollOffMaxDistance=95 end
	local level=math.clamp(finite(gain) and gain or 1,0,1)
	sound.Volume=.34*math.clamp(self.volume(),0,1)*level;sound.PlaybackSpeed=math.clamp(finite(pitch) and pitch or 1,.70,1.45);self.playSound(sound)
	self.oneshots[#self.oneshots+1]={Sound=sound,Emitter=emitter,Start=now,Gain=level}
	return true
end
function Audio:_setLoop(slot,key,gain,pitch)
	local existing=self.loops[slot];local now=self.now()
	gain=math.clamp(finite(gain) and gain or 0,0,.22);pitch=math.clamp(finite(pitch) and pitch or 1,.70,1.45)
	if existing and existing.Key==key then
		existing.Target=gain;existing.Pitch=pitch
		if existing.Sound then return end
		if now<(existing.RetryAt or 0) then return end
	else
		if existing and existing.Old then existing.Old:Destroy() end
		local old=existing and existing.Sound or nil
		existing={Key=key,Sound=nil,Old=old,OldVolume=old and old.Volume or 0,Target=gain,Pitch=pitch,RetryAt=0,Volume=0}
		self.loops[slot]=existing
	end
	if not key or gain<=.001 then return end
	self:_root()
	local s=self:_sound(key,self.root,true)
	if not s then existing.RetryAt=now+4;return end
	existing.Sound=s;existing.Volume=0;s.PlaybackSpeed=pitch;self.playSound(s)
end
function Audio:SetRegion(name,intensity)
	local key=REGIONS[name];self:_setLoop("Region",key,key and .16*math.clamp(tonumber(intensity) or 1,0,1) or 0,1)
end
function Audio:SetEvent(kind,intensity)
	local key=EVENTS[kind];local n=math.clamp(tonumber(intensity) or 0,0,1)
	self:_setLoop("Event",n>.02 and key or nil,key and .17*n or 0,1)
end
function Audio:SetEngine(thrust)
	local n=math.clamp(tonumber(thrust) or 0,0,1)
	self:_setLoop("Engine",n>.025 and "Sub.EngineLoop" or nil,.04+.085*n,.84+.35*n)
	if n<=.025 then self:_setLoop("Engine",nil,0,1) end
end
function Audio:OnEventCue(kind,phase,position,id)
	if EVENTS[kind] and (phase=="Warning" or phase=="Active") then
		return self:PlayCue("Event."..kind..(phase=="Warning" and "Warning" or "Start"),position,tostring(id)..":"..phase,.9)
	end
	return false
end
function Audio:OnControlEffect(fx)
	if type(fx)~="table" or type(fx.Id)~="string" or not vec(fx.Position) then return false end
	-- Fictional nonlethal creature-control feedback only, one actual event phase.
	local map={Bubble="Control.Bubble",Sonic="Control.Sonic",PaddedTether="Control.PaddedTether",Arc="Control.Arc"}
	local key=map[fx.Kind]
	local appropriate=(fx.Kind=="Bubble" or fx.Kind=="PaddedTether") and fx.Phase=="Impact" or (fx.Kind=="Sonic" or fx.Kind=="Arc") and fx.Phase=="Charge"
	if key and appropriate then return self:PlayCue(key,fx.Phase=="Charge" and vec(fx.Origin) and fx.Origin or fx.Position,"Control:"..fx.Id,.8) end
	return false
end
-- These handlers receive only the central client's already accepted
-- authoritative server snapshots/receipts, never local hit predictions.
function Audio:OnVehicleState(state,onCrash)
	if type(state)~="table" or type(state.VehicleId)~="string" or not finite(state.Generation) or not finite(state.Revision) or not vec(state.Position) then return false end
	local key=state.VehicleId..":"..tostring(state.Generation)
	local last=self.lastVehicle
	if last and last.Key==key and state.Revision<=last.Revision then return false end
	self.lastVehicle={Key=key,Revision=state.Revision,Hull=state.Hull,Shield=state.Shield,ShieldMax=state.ShieldMax,Phase=state.Phase,CrashSequence=state.CrashSequence}
	if state.Phase=="Crash" and state.Hull==0 and finite(state.CrashSequence) then
		local crashId=state.VehicleId..":crash:"..tostring(state.CrashSequence)
		-- A late initial snapshot should not replay a crash effect long after onset.
		local fresh=finite(state.CrashEndsAt) and state.CrashEndsAt-self.now()>1.45
		if fresh and self.lastCrashId~=crashId then
			self.lastCrashId=crashId;self:PlayCue("Vehicle.Crash",state.Position,crashId,.90)
			if onCrash then pcall(onCrash,state.Position,crashId) end
		end
		return true
	end
	if not last or last.Key~=key or not finite(last.Hull) or not finite(last.Shield) or not finite(state.Hull) or not finite(state.Shield) then return true end
	local prefix=key..":rev:"..state.Revision
	if state.Hull<last.Hull then self:PlayCue("Vehicle.HullHit",state.Position,prefix..":Hull",.85)
	elseif state.Shield<last.Shield then self:PlayCue("Vehicle.ShieldHit",state.Position,prefix..":Shield",.70)
	elseif finite(state.ShieldMax) and last.Shield<state.ShieldMax and state.Shield>=state.ShieldMax and state.Phase~="Docked" then
		self:PlayCue("Vehicle.ShieldRecharge",state.Position,prefix..":Recharge",.60)
	end
	return true
end
local function fresh(now,time,window)
	return finite(time) and now-time>=-.2 and now-time<=window
end
function Audio:OnCaptureView(view,vehicle)
	if type(view)~="table" or type(view.SessionId)~="string" or type(vehicle)~="table" or not vec(vehicle.Position) then return end
	local now=self.now()
	if not fresh(now,view.ServerTime,.70) then return end
	local identity=view.SessionId;local old=self.lastCapture
	if not old or old.Session~=identity then self.lastCapture=nil;old=nil;self.lastTether=nil;self.lastAmbientFishAt=nil end
	-- A sonar response uses only accepted scan time, origin and the published
	-- approximate hints. Never derive a hidden fish position from private art.
	if fresh(now,view.SonarAt,.75) and vec(view.SonarOrigin) and type(view.Sonar)=="table" then
		local scanId=identity..":sonar:"..tostring(view.SonarAt)
		if self.lastSonarCue~=scanId then
			self.lastSonarCue=scanId
			local giant,heavy=false,false
			for _,hint in ipairs(view.Sonar)do
				if hint.Threat=="Giant" then giant=true
				elseif hint.SizeHint=="Large signal" then heavy=true end
			end
			if giant then self:PlayCue("Miremaw.DeepSignal",view.SonarOrigin,scanId,.62)
			elseif heavy then self:PlayCue("Sonar.HeavySignal",view.SonarOrigin,scanId,.46) end
		end
	end
	local phaseKey=tostring(view.Phase)..":"..tostring(view.PhaseStartedAt or view.PhaseEndsAt or view.Sequence or 0)
	-- Actual sustained or durable phase events only. A result plays on the
	-- confirmed receipt; no speculative ownership reward before saving.
	if not old or old.PhaseKey~=phaseKey then
		local prefix=identity..":"..phaseKey
		if view.Phase=="DEPLOY" and fresh(now,view.PhaseStartedAt,.4) then
			self:PlayCue("Capture.Servo",vehicle.Position,prefix..":Servo",.80)
		elseif view.Phase=="RETRIEVING" and fresh(now,view.PhaseStartedAt,.45) then
			self:PlayCue("Capture.Grab",vehicle.Position,prefix..":Grab",.78)
		elseif view.Phase=="MISSED" and old and old.Phase~="MISSED" then
			self:PlayCue("Capture.Miss",vehicle.Position,identity..":Miss:"..tostring(view.PhaseEndsAt or view.Sequence),.67)
		end
	end
	local target=view.Target
	local targetId=type(target)=="table" and type(target.Id)=="string" and target.Id or nil
	if old and view.Phase=="AIM" and targetId and old.TargetId~=targetId and old.Phase~="AIM" then
		-- Arm/target confirmation: a quiet short mechanical accent, no implied
		-- additional sonar pulse, catch, purchase or discovery reward.
		self:PlayCue("Capture.TargetConfirm",vehicle.Position,identity..":Aim:"..targetId..":"..tostring(view.Sequence or now),.28,1.35)
	end
	self.lastCapture={Session=identity,PhaseKey=phaseKey,Phase=view.Phase,TargetId=targetId}
	local tether=if view.Phase=="TETHER" and type(view.Tether)=="table" then view.Tether else nil
	local prior=self.lastTether
	if tether and finite(tether.StartedAt) and finite(tether.Stage) then
		local tetherId=identity..":tether:"..tostring(tether.StartedAt)..":"..tostring(tether.Stage)
		if prior and prior.Key==tetherId and prior.State~=tether.State and (tether.State=="WARNING" or tether.State=="DANGER") then
			-- Reuse the original servo clip at a lower strain pitch, once per
			-- actual warning tier per tether attempt, rather than a repeated loop.
			self:PlayCue("Miremaw.TetherStrain",vehicle.Position,tetherId..":"..tether.State,tether.State=="DANGER" and .68 or .44,.75)
		end
		self.lastTether={Key=tetherId,State=tether.State}
	else self.lastTether=nil end
	local result=view.Result
	if type(result)=="table" and result.Outcome=="Secured" and type(result.ReceiptId)=="string" and result.ReceiptId~="" and self.lastCaptureReceipt~=result.ReceiptId then
		self.lastCaptureReceipt=result.ReceiptId
		local cue=result.SpeciesId=="MIREMAW" and "Miremaw.Containment" or (result.Quality=="Perfect" and "Capture.Perfect" or "Capture.Secure")
		self:PlayCue(cue,vehicle.Position,"CaptureReceipt:"..result.ReceiptId,.90)
		if result.FirstDiscovery==true then self:PlayCue("Reward.Discovery",nil,"Discovery:"..result.ReceiptId,.65) end
	end
	-- Server-authored creature attack cue; spatial, nearby, fresh phase,
	-- not inferred from animation or player clicks.
	local map={Dash="Fish.DartWhoosh",Ranged="Fish.NeedleFlick",Burst="Fish.BristlePuff",Hold="Fish.AnchorLatch",Escape="Fish.GlowSignal",Sweep="Miremaw.TailSweep",MudBurst="Miremaw.MudBurst"}
	local calm,calmDist=nil,15
	for _,e in ipairs(type(view.Creatures)=="table" and view.Creatures or {})do
		if type(e.Id)=="string" and vec(e.Position) and e.WaterType==vehicle.WaterType then
			local distance=(e.Position-vehicle.Position).Magnitude;local telegraph=e.Telegraph
			if type(telegraph)=="table" and distance<=75 then
				local cue=map[telegraph.Kind]
				if e.SpeciesId=="MIREMAW" and telegraph.Kind=="Hold" then cue="Miremaw.CoilClamp" end
				if e.SpeciesId=="MIREMAW" and e.State=="TELL" and fresh(now,telegraph.StartsAt,.40) then
					self:PlayCue("Miremaw.TellWarning",e.Position,"BossTell:"..e.Id..":"..tostring(telegraph.StartsAt),.72,.78)
				elseif cue and (e.State=="ACTIVE" or e.State=="ESCAPE") and fresh(now,e.StateSince,.37) then
					-- Needlefin uses the sharper pitch of the original water-flick
					-- clip; the accepted Ranged telegraph is the sole trigger.
					self:PlayCue(cue,e.Position,"Creature:"..e.Id..":"..tostring(telegraph.StartsAt)..":"..e.State,.65,telegraph.Kind=="Ranged" and 1.28 or 1)
				end
			end
			if (e.SpeciesId=="PEBBLEFIN" or e.SpeciesId=="GLOWGILL") and e.State=="CRUISE" and e.Claimed~=true and distance<calmDist then
				calm=e;calmDist=distance
			end
		end
	end
	-- Only one actually visible nearby calm species, sparsely. No phantom
	-- school or sonar reward, no audio when docked or during crash.
	if calm and (vehicle.Phase=="Flight" or vehicle.Phase=="Capture") and (not self.lastAmbientFishAt or now-self.lastAmbientFishAt>=7) then
		self.lastAmbientFishAt=now
		self:PlayCue(calm.SpeciesId=="GLOWGILL" and "Fish.GlowSignal" or "Fish.BubbleChirp",calm.Position,nil,.36)
	end
end
function Audio:OnOwnerReceipt(ack)
	if type(ack)~="table" or ack.Ok~=true or ack.Replayed==true or type(ack.RequestId)~="string" or type(ack.Result)~="table" then return end
	local r=ack.Result;local key="OwnerReceipt:"..tostring(ack.Generation)..":"..ack.RequestId
	if finite(r.CoinsAwarded) and r.CoinsAwarded>0 then self:PlayCue("Aquarium.CoinCollect",nil,key,.8)
	elseif r.Action=="BuyRoom" or r.Action=="BuyTank" then self:PlayCue("Aquarium.RoomUnlock",nil,key,.78)
	elseif r.Action=="Exhibit" and type(r.SpecimenId)=="string" and type(r.SpeciesId)=="string" then
		-- The actual owner receipt includes a species only after an actual tank
		-- mutation; idempotent same-tank confirmation has no SpeciesId.
		local rarity=self.speciesRarity(r.SpeciesId)
		if rarity=="Rare" or rarity=="Apex" then self:PlayCue("Aquarium.RareExhibit",nil,key,.63,.90) end
	end
end
function Audio:OnUnloadReceipt(receipt)
	if type(receipt)~="table" or type(receipt.ReceiptId)~="string" or receipt.ReceiptId=="" then return end
	if finite(receipt.CoinsAwarded) and receipt.CoinsAwarded>0 then self:PlayCue("Aquarium.CoinCollect",nil,"Unload:"..receipt.ReceiptId,.83) end
end

function Audio:Update(dt)
	dt=math.clamp(tonumber(dt) or 0,0,.15);local v=math.clamp(self.volume(),0,1);local av=math.clamp(self.ambienceVolume(),0,1);local now=self.now()
	for _,slot in pairs(self.loops) do
		if slot.Sound then
			slot.Volume+=(slot.Target*av-slot.Volume)*math.min(1,dt*4.0)
			slot.Sound.Volume=slot.Volume;slot.Sound.PlaybackSpeed=slot.Pitch
			if slot.Target<=.001 and slot.Volume<.003 then slot.Sound:Destroy();slot.Sound=nil end
		end
		if slot.Old then
			slot.OldVolume=math.max(0,slot.OldVolume-dt*.34);slot.Old.Volume=slot.OldVolume
			if slot.OldVolume<=.003 then slot.Old:Destroy();slot.Old=nil end
		end
	end
	for i=#self.oneshots,1,-1 do
		local shot=self.oneshots[i];local sound=shot.Sound
		sound.Volume=.34*v*shot.Gain
		-- Not-yet-loaded assets get a bounded wait. No lingering failed Sounds.
		if now-shot.Start>15 or (now-shot.Start>.25 and sound.IsLoaded and not sound.IsPlaying) then
			sound:Destroy();if shot.Emitter then shot.Emitter:Destroy() end;table.remove(self.oneshots,i)
		end
	end
end
function Audio:Start()
	if self.connection then return end;self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function Audio:Stop()
	if self.connection then self.connection:Disconnect();self.connection=nil end
	for _,slot in pairs(self.loops) do if slot.Sound then slot.Sound:Destroy() end;if slot.Old then slot.Old:Destroy() end end
	for _,shot in ipairs(self.oneshots) do shot.Sound:Destroy();if shot.Emitter then shot.Emitter:Destroy() end end
	self.loops={};self.oneshots={};self.seen={};self.seenOrder={};self.last={}
	self.lastVehicle=nil;self.lastCapture=nil;self.lastCaptureReceipt=nil;self.lastCrashId=nil;self.lastSonarCue=nil;self.lastTether=nil;self.lastAmbientFishAt=nil
	if self.root then self.root:Destroy();self.root=nil end;if self.spatial then self.spatial:Destroy();self.spatial=nil end
end
return Audio
