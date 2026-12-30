--!nonstrict
-- Local v1.2 original SFX routing. Only imported, verified Sound templates
-- may play. The authored local WAVs do not imply a published Roblox asset ID.
local Audio={};Audio.__index=Audio
local REGIONS={Dock="Ambience.Dock",Freshwater="Ambience.Freshwater",Saltwater="Ambience.Saltwater",DeepGrotto="Ambience.DeepGrotto",Aquarium="Ambience.Aquarium",OpenWater="Ambience.OpenWater",Rootmaze="Ambience.Rootmaze"}
local EVENTS={Stormfront="Event.StormfrontLoop",Whirlpool="Event.WhirlpoolLoop",SiltBloom="Event.SiltBloomLoop"}
-- One exact authored template per semantic cue. Missing/unverified content
-- remains silent with `missing[key]` diagnostics; never substitute a nearby
-- generic effect (especially not sonar for boss or servo for target/tether).
-- User requested a peaceful baseline: no continuous vehicle motor/drive
-- beds and no routine acceleration cues, even if old templates remain.
local RETIRED={['Sub.EngineLoop']=true,['Sub.EngineGuppyLoop']=true,['Sub.EngineMantaLoop']=true,['Sub.EngineTortoiseLoop']=true,['Sub.EngineKrakenLoop']=true,['Sub.HullCurrentLoop']=true,['Sub.Thruster']=true}
local ABILITY={['GUPPY-01']={Id="SteadyGrip",Duration=3,CaptureOnly=true},['MANTA-02']={Id="FlashSnap",Duration=3.5,CaptureOnly=true},['TORTOISE-03']={Id="WideSweep",Duration=4,CaptureOnly=true},['KRAKEN-04']={Id="AnchorLock",Duration=4,CaptureOnly=false}}
local PRIORITY={['Vehicle.Crash']=5,['Cargo.Recovered']=4,['Cargo.Left']=4,['Miremaw.Containment']=4,['Capture.Secure']=4,['Capture.Perfect']=4,['Reward.Discovery']=3,['Vehicle.HullHit']=3,['Vehicle.ShieldHit']=3,['Sonar.Ping']=3,['Miremaw.TellWarning']=4,['Ability.SteadyGrip']=3,['Ability.FlashSnap']=3,['Ability.WideSweep']=3,['Ability.AnchorLock']=3,['Vehicle.CurrentStress']=2,['Aquarium.Accreditation']=3,['Aquarium.RoomUnlock']=3,['Aquarium.CoinCollect']=3,['Cargo.DockUnload']=3,['Capture.WindowExpired']=3,['Fish.DartTell']=2,['Fish.BristleTell']=2,['Fish.NeedleTell']=2,['Fish.AnchorTell']=2,['Fish.GlowTell']=1,['Fish.ZebraTell']=1,['Fish.ZebraFlee']=1,['UI.Confirm']=2,['UI.Error']=2,['UI.PanelOpen']=0,['UI.PanelClose']=0,['UI.Select']=0,['Aquarium.VisitorReact']=0,['Fish.BubbleChirp']=0,['Fish.GlowSignal']=0}
local function priority(key)return PRIORITY[key] or (key:find('Warning',1,true) and 3 or 1)end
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
	opts=opts or {};return setmetatable({mobile=opts.mobile==true,registry=opts.registry or defaultRegistry,volume=opts.volume or defaultVolume,ambienceVolume=opts.ambienceVolume or defaultAmbienceVolume,playSound=opts.playSound or function(sound)sound:Play()end,soundFinished=opts.soundFinished or function(sound)return sound.IsLoaded and not sound.IsPlaying end,verifiedSoundId=opts.verifiedSoundId or function(id)return type(id)=="string"and id:match("^rbxassetid://[1-9]%d*$")~=nil end,
		now=opts.now or function()return workspace:GetServerTimeNow()end,speciesRarity=opts.speciesRarity or defaultSpeciesRarity,loops={},oneshots={},seen={},seenOrder={},last={},missing={},missingReason={}},Audio)
end
function Audio:_root()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12SFX";self.root.Parent=game:GetService("SoundService") end
	if not self.spatial or not self.spatial.Parent then self.spatial=Instance.new("Folder");self.spatial.Name="ClientV12SpatialSFX";self.spatial.Parent=workspace end
end
function Audio:_sound(key,parent,loop)
 local reg=self.registry();local source=nil;local reason="MissingSource";local template=key:gsub("%.","_")
 if reg then
  for _,candidate in ipairs(reg:GetChildren())do if candidate.Name==template then
   if source or not candidate:IsA("Sound")or candidate:GetAttribute("TT_VerifiedCue")~=true or not candidate.Archivable or not self.verifiedSoundId(candidate.SoundId)then
    source=nil;reason="AmbiguousOrInvalidTemplate";break
   end
   source=candidate
  end end
  if source then
   -- Distinct local WAVs require distinct verified native IDs. Silently
   -- choosing a duplicated uploaded ID would reintroduce generic reused SFX.
   for _,candidate in ipairs(reg:GetChildren())do if candidate~=source and candidate:IsA("Sound")and candidate:GetAttribute("TT_VerifiedCue")==true and candidate.SoundId==source.SoundId then
    source=nil;reason="DuplicateAssetId";break
   end end
  end
 end
 if not source then self.missing[key]=true;self.missingReason[key]=reason;return nil end
 self.missing[key]=nil;self.missingReason[key]=nil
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
function Audio:_retireShot(index)
 local shot=table.remove(self.oneshots,index);if not shot then return end
 if shot.Sound then shot.Sound:Destroy()end;if shot.Emitter then shot.Emitter:Destroy()end
end
function Audio:_fadeCue(id)
 if type(id)~="string"then return end
 for _,shot in ipairs(self.oneshots)do if shot.EventId==id and not shot.FadeAt then shot.FadeAt=self.now();shot.FadeEndsAt=shot.FadeAt+.15 end end
end
function Audio:_cancelWarnings()
 for _,old in pairs(self.lastWarnings or {})do self:_fadeCue(old.Id)end;self.lastWarnings={}
end
function Audio:PlayCue(key,position,eventId,gain,pitch)
	if type(key)~="string" or #key>64 or RETIRED[key] then return false end
	if position~=nil and not vec(position) then return false end
	local now=self.now()
	local gap=if key=="Aquarium.VisitorReact" then 8 else .10
	if self.last[key] and now-self.last[key]<gap then return false end
	if not self:_dedupe(eventId) then return false end
	self.last[key]=now;self:_root()
	local maxShots=self.mobile and 5 or 9
	local rank=priority(key);local victim=nil
 if #self.oneshots>=maxShots then
  for i,shot in ipairs(self.oneshots)do if (shot.Priority or 1)<rank and (not victim or (shot.Priority or 1)<(self.oneshots[victim].Priority or 1))then victim=i end end
  if not victim then return false end
 end
	local parent=self.root;local emitter=nil
	if position then
		emitter=Instance.new("Part");emitter.Name="TrustedCueSource";emitter.Size=Vector3.one*.10;emitter.Position=position
		emitter.Anchored=true;emitter.Transparency=1;emitter.CanCollide=false;emitter.CanTouch=false;emitter.CanQuery=false;emitter.CastShadow=false;emitter.Parent=self.spatial;parent=emitter
	end
	local sound=self:_sound(key,parent,false)
	if not sound then if emitter then emitter:Destroy() end;return false end
 if victim then self:_retireShot(victim)end
	if position then sound.RollOffMode=Enum.RollOffMode.InverseTapered;sound.RollOffMinDistance=if key=="Miremaw.TellWarning" then 22 elseif key=="Miremaw.DeepSignal" then 18 elseif key:match("^Fish%..*Tell$")then 12 else 9;sound.RollOffMaxDistance=95 end
	local level=math.clamp(finite(gain) and gain or 1,0,1)
	sound.Volume=.34*math.clamp(self.volume(),0,1)*level;sound.PlaybackSpeed=math.clamp(finite(pitch) and pitch or 1,.70,1.45);self.playSound(sound)
	self.oneshots[#self.oneshots+1]={Sound=sound,Emitter=emitter,Start=now,Gain=level,Priority=rank,EventId=eventId}
	return true
end
function Audio:_setLoop(slot,key,gain,pitch)
	if key and RETIRED[key]then return end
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
	local key=REGIONS[name];self:_setLoop("Region",key,key and .105*math.clamp(tonumber(intensity) or 1,0,1) or 0,1)
end
function Audio:SetEvent(kind,intensity,aboveSurface)
 local key=EVENTS[kind];local n=math.clamp(tonumber(intensity) or 0,0,1)
 if kind=="Stormfront"and aboveSurface==true then key="Event.StormfrontRainLoop"end
 self:_setLoop("Event",n>.02 and key or nil,key and .135*n or 0,1)
end
-- The former constant hull rumble is now a single subtle actual current
-- stress cue. No sound from camera weather alone; no repeated loop or
-- ordinary propulsion. One admission for each exact event/expedition.
function Audio:OnCurrentStress(state,event)
 local now=self.now()
 if type(state)~="table"or type(event)~="table"or not (state.Phase=="Flight"or state.Phase=="Capture")or not finite(state.Hull)or state.Hull<=0 or
  type(state.WorldSessionId)~="string"or state.WorldSessionId==""or state.WorldSessionId~=event.WorldSessionId or type(state.ExpeditionId)~="string"or state.ExpeditionId==""or type(event.EventId)~="string"or event.EventId==""or
  state.RegionId~=event.RegionId or state.WaterType~=event.WaterType or not (event.RegionId=="StormglassBasin"and event.WaterType=="Freshwater"or event.RegionId=="SaltglassReach"and event.WaterType=="Saltwater")or
  not (event.Kind=="Stormfront"or event.Kind=="Whirlpool")or event.Phase~="Active"or not finite(event.StartsAt)or not finite(event.EndsAt)or now<event.StartsAt or now>=event.EndsAt or
  not vec(state.Position)or not vec(event.Center)or not finite(event.Radius)or event.Radius<10 or event.Radius>120 or not finite(event.DepthMin)or not finite(event.DepthMax)or event.DepthMin>=event.DepthMax or event.DepthMin< -145 or event.DepthMax>0 or state.Position.Y<event.DepthMin or state.Position.Y>event.DepthMax or state.Position.Y>=0 then return false end
 local dx=state.Position.X-event.Center.X;local dz=state.Position.Z-event.Center.Z;local d=math.sqrt(dx*dx+dz*dz)
 local function smooth(t)t=math.clamp(t,0,1);return t*t*(3-2*t)end
 local n=smooth((1-d/event.Radius)*3)*smooth((now-event.StartsAt)/4)*smooth((event.EndsAt-now)/4)
 if n<.72 then return false end
 local id=state.WorldSessionId..":"..state.ExpeditionId..":"..event.EventId
 if self.lastCurrentStress==id then return false end;self.lastCurrentStress=id
 return self:PlayCue("Vehicle.CurrentStress",state.Position,"CurrentStress:"..id,.48)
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
	self.lastVehicle={Key=key,Revision=state.Revision,Hull=state.Hull,Shield=state.Shield,ShieldMax=state.ShieldMax,Phase=state.Phase,CrashSequence=state.CrashSequence,ActiveAbility=state.ActiveAbility,AbilityEndsAt=state.AbilityEndsAt,ExpeditionId=state.ExpeditionId}
 local active=state.Phase=="Flight"or state.Phase=="Capture"
 if not active or (last and last.ExpeditionId~=state.ExpeditionId)then self:_cancelWarnings()end
 -- No key-click or speculative activation. The actual accepted vehicle
 -- snapshot carries the exact frame ability and immutable cooldown/expiry.
 local a=ABILITY[state.FrameId];local now=self.now()
 if last and last.Key==key and type(state.ExpeditionId)=="string"and state.ExpeditionId~=""and last.ExpeditionId==state.ExpeditionId and active and finite(state.Hull)and state.Hull>0 and a and state.Ability==a.Id and state.ActiveAbility==a.Id and (not a.CaptureOnly or state.Phase=="Capture")and finite(state.AbilityEndsAt)and finite(state.AbilityReadyAt)and state.AbilityEndsAt>now then
  local started=state.AbilityEndsAt-a.Duration
  if now-started>=-.2 and now-started<=.75 and math.abs(state.AbilityReadyAt-started-25)<.10 and (last.ActiveAbility~=a.Id or last.AbilityEndsAt~=state.AbilityEndsAt)then
   self:PlayCue("Ability."..a.Id,state.Position,"Ability:"..state.ExpeditionId..":"..a.Id..":"..tostring(state.AbilityEndsAt),.87)
  end
 end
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
	if state.Phase=="Docked" and last.Phase~="Docked" then self:PlayCue("Vehicle.DockLatch",state.Position,prefix..":Dock",.57)
 elseif state.Hull<last.Hull then self:PlayCue("Vehicle.HullHit",state.Position,prefix..":Hull",.85)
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
 -- Production vehicle/session proof. Standalone old fixtures may omit the
 -- optional expedition field; actual V12 state contains it.
 if vehicle.ExpeditionId~=nil and (view.SessionId~=vehicle.ExpeditionId or view.ExpeditionId~=vehicle.ExpeditionId or (vehicle.Phase~="Flight"and vehicle.Phase~="Capture"))then return end
	local identity=view.SessionId;local old=self.lastCapture
	if not old or old.Session~=identity then self.lastCapture=nil;old=nil;self.lastTether=nil;self.lastAmbientFishAt=nil;self.lastHolds={};self:_cancelWarnings();self.calmSeen={};self.calmCount=0 end
	-- A sonar response uses only accepted scan time, origin and the published
	-- approximate hints. Never derive a hidden fish position from private art.
	if fresh(now,view.SonarAt,.75) and vec(view.SonarOrigin) and type(view.Sonar)=="table" then
		local scanId=identity..":sonar:"..tostring(view.SonarAt)
		if self.lastSonarCue~=scanId then
			self.lastSonarCue=scanId
			local giant,heavy,special=false,false,false
			for _,hint in ipairs(view.Sonar)do
				if hint.Threat=="Giant" then giant=true
				elseif hint.SizeHint=="Large signal" then heavy=true end
                if hint.SignalKind=="Research"or hint.SignalKind=="Event"then special=true end
			end
			if giant then self:PlayCue("Miremaw.DeepSignal",view.SonarOrigin,scanId,.62)
			elseif heavy then self:PlayCue("Sonar.HeavySignal",view.SonarOrigin,scanId,.46)
            elseif special then self:PlayCue("Sonar.SpecialEcho",view.SonarOrigin,scanId,.45) end
		end
	end
	-- Ordinary missed returns keep the earlier deployment PhaseStartedAt.
 -- The actual timeout can transition MISSED -> MISSED before reset, so use the
 -- authoritative reason and reset deadline to distinguish that new event.
 local phaseKey=if view.Phase=="MISSED" then "MISSED:"..tostring(view.Reason)..":"..tostring(view.PhaseEndsAt or view.Sequence or 0) else tostring(view.Phase)..":"..tostring(view.PhaseStartedAt or view.PhaseEndsAt or view.Sequence or 0)
	-- Actual sustained or durable phase events only. A result plays on the
	-- confirmed receipt; no speculative ownership reward before saving.
	if not old or old.PhaseKey~=phaseKey then
		local prefix=identity..":"..phaseKey
		if view.Phase=="DEPLOY" and fresh(now,view.PhaseStartedAt,.4) then
			self:PlayCue("Capture.Servo",vehicle.Position,prefix..":Servo",.80)
		elseif view.Phase=="RETRIEVING" and fresh(now,view.PhaseStartedAt,.45) then
			self:PlayCue("Capture.Grab",vehicle.Position,prefix..":Grab",.78)
		elseif view.Phase=="MISSED" and old and finite(view.PhaseEndsAt) and view.PhaseEndsAt>now and (view.Reason~="CaptureWindowExpired" or fresh(now,view.PhaseEndsAt-1.5,.70)) then
			local cue=if view.Reason=="CaptureWindowExpired"then "Capture.WindowExpired" elseif view.Reason=="Snapped"or view.Reason=="TetherReleased"then "Miremaw.TetherSnap" else "Capture.Miss"
            self:PlayCue(cue,vehicle.Position,identity..":"..phaseKey,.67)
		end
	end
	local target=view.Target
	local targetId=type(target)=="table" and type(target.Id)=="string" and target.Id or nil
	local openedWindow=fresh(now,view.WindowStartedAt,.70) and old and old.WindowStartedAt~=view.WindowStartedAt
 if old and view.Phase=="AIM" and targetId and old.Phase~="AIM" and (old.TargetId~=targetId or openedWindow) then
		-- A real accepted Enter can reopen the same target with a new actual
        -- window. Automatic MISSED -> AIM reset with the old window is silent.
		self:PlayCue("Capture.TargetConfirm",vehicle.Position,identity..":Aim:"..targetId..":"..tostring(view.WindowStartedAt or view.Sequence or now),.54,1)
	end
	self.lastCapture={Session=identity,PhaseKey=phaseKey,Phase=view.Phase,TargetId=targetId,WindowStartedAt=view.WindowStartedAt}
	local tether=if view.Phase=="TETHER" and type(view.Tether)=="table" then view.Tether else nil
	local prior=self.lastTether
	if tether and finite(tether.StartedAt) and finite(tether.Stage) then
		local tetherId=identity..":tether:"..tostring(tether.StartedAt)..":"..tostring(tether.Stage)
		if prior and prior.Key==tetherId and prior.State~=tether.State and (tether.State=="WARNING" or tether.State=="DANGER") then
			-- Distinct authored material strain once per actual warning tier
			-- per tether attempt, rather than a repeated loop.
			self:PlayCue("Miremaw.TetherStrain",vehicle.Position,tetherId..":"..tether.State,tether.State=="DANGER" and .78 or .55,1)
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
	local map={Dash="Fish.DartWhoosh",Ranged="Fish.NeedleFlick",Burst="Fish.BristlePuff",Hold="Fish.AnchorLunge",Escape="Fish.GlowSignal",Sweep="Miremaw.TailSweep",MudBurst="Miremaw.MudBurst"}
 local tellMap={Dash="Fish.DartTell",Burst="Fish.BristleTell",Ranged="Fish.NeedleTell",Hold="Fish.AnchorTell",Escape="Fish.GlowTell"}
 local seenHolds={};local lastHolds=self.lastHolds or {};local priorWarnings=self.lastWarnings or {};local nextWarnings={};local observedWarnings={}
 local calm,calmDist=nil,15
	for _,e in ipairs(type(view.Creatures)=="table" and view.Creatures or {})do
		if type(e.Id)=="string" and vec(e.Position) and e.WaterType==vehicle.WaterType then
			local distance=(e.Position-vehicle.Position).Magnitude;local telegraph=e.Telegraph
            local prior=priorWarnings[e.Id];observedWarnings[e.Id]=true
            if prior and (e.State=="RECOVERY"or e.State=="STUNNED"or e.Claimed==true) and now<prior.ActiveAt then self:_fadeCue(prior.Id) end
			if type(telegraph)=="table" and distance<=75 then
				local cue=map[telegraph.Kind]
    if e.SpeciesId=="ZEBRAANGELFISH"and telegraph.Kind=="Escape"then cue="Fish.ZebraFlee"end
				if e.SpeciesId=="MIREMAW" and telegraph.Kind=="Hold" then cue="Miremaw.CoilSweep" end
                if e.State=="TELL" and prior and finite(telegraph.ActiveAt)and now<telegraph.ActiveAt and tostring(telegraph.StartsAt)==prior.StartsAt then nextWarnings[e.Id]=prior end
                if e.State=="TELL" and fresh(now,telegraph.StartsAt,.40) then
                    local warn=if e.SpeciesId=="MIREMAW" then "Miremaw.TellWarning"elseif e.SpeciesId=="ZEBRAANGELFISH"and telegraph.Kind=="Escape"then "Fish.ZebraTell"else tellMap[telegraph.Kind]
                    if warn and (e.SpeciesId=="MIREMAW" or distance<=48)then
                     local isBoss=e.SpeciesId=="MIREMAW";local id=(isBoss and "BossTell:"or "CreatureTell:")..e.Id..":"..tostring(telegraph.StartsAt)
                     if finite(telegraph.ActiveAt)then nextWarnings[e.Id]={Id=id,ActiveAt=telegraph.ActiveAt,StartsAt=tostring(telegraph.StartsAt)}end
                     local speed=if isBoss then 1.09 else 1
                     if isBoss and finite(telegraph.ActiveAt)then speed=math.clamp(1.78/math.max(.1,telegraph.ActiveAt-now),1,1.13)end
                     self:PlayCue(warn,e.Position,id,isBoss and .94 or (finite(telegraph.TargetUserId)and telegraph.TargetUserId==vehicle.OwnerUserId and .62 or .45),speed)
                    end
                elseif e.State=="HOLDING"and type(e.Hold)=="table"and finite(e.Hold.Owner)and finite(e.Hold.EndsAt)and now<e.Hold.EndsAt then
                    seenHolds[e.Id]={Owner=e.Hold.Owner,Event=tostring(telegraph.StartsAt)}
                    if fresh(now,e.StateSince,.45)then self:PlayCue(e.SpeciesId=="MIREMAW"and "Miremaw.CoilClamp"or "Fish.AnchorLatch",e.Position,"HoldLatch:"..e.Id..":"..tostring(telegraph.StartsAt),.67)end
                elseif cue and (e.State=="ACTIVE" or e.State=="ESCAPE") and fresh(now,e.StateSince,.37) then
                    -- Actual movement/active phase, never fabricated latch.
                    self:PlayCue(cue,e.Position,"Creature:"..e.Id..":"..tostring(telegraph.StartsAt)..":"..e.State,.65,1)
                end
			end
            local pastHold=lastHolds[e.Id]
            if pastHold and not seenHolds[e.Id] and (e.State=="RECOVERY"or e.State=="STUNNED") and distance<=48 and fresh(now,e.StateSince,.50)then
                self:PlayCue("Fish.HoldRelease",e.Position,"HoldRelease:"..e.Id..":"..pastHold.Event,.45)
            end
			if (e.SpeciesId=="PEBBLEFIN" or e.SpeciesId=="GLOWGILL") and e.State=="CRUISE" and e.Claimed~=true and not (self.calmSeen and self.calmSeen[e.Id]) and distance<calmDist then
				calm=e;calmDist=distance
			end
		end
	end
	for id,prior in pairs(priorWarnings)do if not observedWarnings[id]and now<prior.ActiveAt then self:_fadeCue(prior.Id)end end;self.lastWarnings=nextWarnings
	self.lastHolds=seenHolds
	-- Only one actually visible nearby calm species, sparsely. No phantom
	-- school or sonar reward, no audio when docked or during crash.
	if calm and (vehicle.Phase=="Flight" or vehicle.Phase=="Capture") and (self.calmCount or 0)<128 and (not self.lastAmbientFishAt or now-self.lastAmbientFishAt>=18) then
		self.lastAmbientFishAt=now;self.calmSeen=self.calmSeen or {};self.calmSeen[calm.Id]=true;self.calmCount=(self.calmCount or 0)+1
		self:PlayCue(calm.SpeciesId=="GLOWGILL" and "Fish.GlowSignal" or "Fish.BubbleChirp",calm.Position,"Calm:"..identity..":"..calm.Id,.27)
	end
end
local pendingReason={SavePending=true,SaveUnavailable=true,Retry=true,ProfileBusy=true,ProfileUnavailable=true,LeaseExpired=true,LeaseLost=true,RateLimited=true,LoadPending=true,CrashSettlementPending=true}
local durableConfirm={BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,EquipModule=true,RemoveModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true,ClaimQuest=true,ClaimDailyReward=true,BuyDecoration=true,Feature=true,Store=true,RemoveTank=true}
-- Local presentation only. Never play a catch-up chorus on join or owner change.
local sceneCues={
 Greeting={"Aquarium.VisitorReact",.34,1.05},
 Discovery={"Reward.Discovery",.48,1},
 Exhibit={"UI.Confirm",.5,1},
 Lift={"Aquarium.RoomUnlock",.38,1.1},
 Water={"Fish.BubbleChirp",.24,.9},
}
function Audio:SceneCue(name,id,position)
 local cue=sceneCues[name]
 if not cue or type(id)~="string" or #id<1 or #id>96 then return false end
 return self:PlayCue(cue[1],position,"Presentation:"..name..":"..id,cue[2],cue[3])
end
function Audio:OnSurveyChange(before,after)
 if not before or not after or before.OwnerUserId~=after.OwnerUserId or before.Generation~=after.Generation
  or before.PlotId~=after.PlotId or not finite(before.Revision) or not finite(after.Revision)
  or after.Revision<=before.Revision or type(before.Surveys)~="table" or type(after.Surveys)~="table" then return false end
 for _,site in ipairs({"SaltwaterSurvey","DeepGrottoSurvey"})do
  if before.Surveys[site]==false and after.Surveys[site]==true then
   return self:SceneCue("Discovery",tostring(after.OwnerUserId)..":"..site)
  end
 end
 return false
end
function Audio:OnOwnerReceipt(ack)
 -- Central dispatch already validates the currently pending owner request.
 -- A first acknowledged durable retry is a real confirmation even when it
 -- carries Replayed=true; the immutable request identity prevents repeats.
 if type(ack)~="table"or type(ack.RequestId)~="string"then return end
 local key="OwnerReceipt:"..tostring(ack.Generation)..":"..ack.RequestId
 if ack.Ok~=true then if type(ack.Reason)=="string" and not pendingReason[ack.Reason]then self:PlayCue("UI.Error",nil,key..":Rejected",.56)end;return end
 local r=ack.Result;if type(r)~="table"then return end
 if r.Action=="ResolveCrash"and r.Resolved==true and (r.Choice=="Recover"or r.Choice=="Leave")then self:PlayCue(r.Choice=="Recover"and "Cargo.Recovered"or "Cargo.Left",nil,key,.76)
 elseif r.Action=="BuyAccreditation"then self:PlayCue("Aquarium.Accreditation",nil,key,.78)
 elseif finite(r.CoinsAwarded)and r.CoinsAwarded>0 then self:PlayCue("Aquarium.CoinCollect",nil,key,.8)
 elseif r.Action=="BuyRoom"or r.Action=="BuyTank"then self:PlayCue("Aquarium.RoomUnlock",nil,key,.78)
 elseif r.Action=="Exhibit"and type(r.SpecimenId)=="string"and type(r.SpeciesId)=="string"then
  local rarity=self.speciesRarity(r.SpeciesId);if rarity=="Rare"or rarity=="Apex"then self:PlayCue("Aquarium.RareExhibit",nil,key,.63,.90)else self:PlayCue("UI.Confirm",nil,key,.54)end
 elseif durableConfirm[r.Action]then self:PlayCue("UI.Confirm",nil,key,.54)end
end
function Audio:OnUnloadReceipt(receipt)
 if type(receipt)~="table"or type(receipt.ReceiptId)~="string"or receipt.ReceiptId==""then return end
 if finite(receipt.CoinsAwarded)and receipt.CoinsAwarded>0 then self:PlayCue("Aquarium.CoinCollect",nil,"Unload:"..receipt.ReceiptId,.83)
 elseif finite(receipt.Count)and receipt.Count>0 then self:PlayCue("Cargo.DockUnload",nil,"Unload:"..receipt.ReceiptId,.74)end
end

function Audio:Update(dt)
	dt=math.clamp(tonumber(dt) or 0,0,.15);local v=math.clamp(self.volume(),0,1);local av=math.clamp(self.ambienceVolume(),0,1);local now=self.now()
	for _,slot in pairs(self.loops) do
        local mix=av
		if slot.Sound then
			slot.Volume=if mix<=.001 then 0 else slot.Volume+(slot.Target*mix-slot.Volume)*math.min(1,dt*4.0)
			slot.Sound.Volume=slot.Volume;slot.Sound.PlaybackSpeed=slot.Pitch
			if slot.Target<=.001 and slot.Volume<.003 then slot.Sound:Destroy();slot.Sound=nil end
		end
		if slot.Old then
			slot.OldVolume=math.max(0,slot.OldVolume-dt*.34);slot.Old.Volume=if mix<=.001 then 0 else math.min(slot.OldVolume,.22*mix)
			if slot.OldVolume<=.003 then slot.Old:Destroy();slot.Old=nil end
		end
	end
	for i=#self.oneshots,1,-1 do
		local shot=self.oneshots[i];local sound=shot.Sound
		local fade=if shot.FadeEndsAt then math.clamp((shot.FadeEndsAt-now)/math.max(.01,shot.FadeEndsAt-shot.FadeAt),0,1)else 1
        sound.Volume=.34*v*shot.Gain*fade
		-- Not-yet-loaded assets get a bounded wait. No lingering failed Sounds.
		if fade<=0 or now-shot.Start>15 or (now-shot.Start>.25 and self.soundFinished(sound)) then
			self:_retireShot(i)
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
	self.lastVehicle=nil;self.lastCapture=nil;self.lastCaptureReceipt=nil;self.lastCrashId=nil;self.lastSonarCue=nil;self.lastTether=nil;self.lastAmbientFishAt=nil;self.lastHolds=nil;self.lastWarnings=nil;self.calmSeen=nil;self.calmCount=0;self.lastCurrentStress=nil
	if self.root then self.root:Destroy();self.root=nil end;if self.spatial then self.spatial:Destroy();self.spatial=nil end
end
return Audio
