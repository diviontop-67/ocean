--!nonstrict
-- Trusted fictional control effect service. User selects one creature and
-- intentionally acts; no client-reported hit/Guard, no automatic catch, no
-- physical weapon simulation. Exact equipped item/slot is rechecked server-side.
local Rules=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("ArcadeControlRules")) else require("./ArcadeControlRules")
local Capture=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureRules")) else require("./CaptureRules")
local Boss=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("MiremawRules")) else require("./MiremawRules")
local Vfx=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureVfxTiming")) else require("./CreatureVfxTiming")
local Control={}
Control.__index=Control
local MAX_BATCHES,MAX_OWNERS,MAX_LOST_WITNESSES=12,24,128
local function slotValid(slot) return slot==1 or slot==2 end
local function active(a) return a and (a.Phase=="Flight" or a.Phase=="Capture") end
function Control.new(o)
	assert(o and o.Now and o.Encounter and o.Aquarium and o.ClearPath)
	return setmetatable({O=o,Entries={},UseBatches={},Proofs={},NextBatch=0,LostProgress={}},Control)
end
function Control:_entry(uid,session)
	local e=self.Entries[uid]
	if not e or e.Session~=session then
		e={Session=session,Slots={},Effects={},NextId=0,LastAt=self.O.Now()};self.Entries[uid]=e
	end
	return e
end
function Control:_gear(uid,generation,frame,slot)
	if not self.O.Aquarium.GetEquippedGear then return nil end
	local gear=self.O.Aquarium:GetEquippedGear(uid,generation,frame,slot)
	return Rules.ValidGear(gear) and gear or nil
end
function Control:_slot(entry,slot,gear)
	local state=entry.Slots[slot]
	if not state or state.ItemId~=gear.ItemId or state.WeaponId~=gear.WeaponId then
		local d=Rules.Get(gear.WeaponId)
		state={ItemId=gear.ItemId,WeaponId=gear.WeaponId,Level=gear.Level,ReadyAt=0,Heat=0,BurstRemaining=d.Burst,Phase="Ready"}
		entry.Slots[slot]=state
	end
	return state
end
function Control:_target(uid,a,targetId,d)
	if not active(a) or type(targetId)~="string" or #targetId>128 then return nil,"NoTarget" end
	local e=self.O.Encounter:Get(targetId)
	if not self.O.Encounter:CanSee(uid,e) or e.Claim or e.WaterType~=a.WaterType then return nil,"TargetUnavailable" end
	local p=e.SpeciesId=="MIREMAW" and Boss.AnchorPoint(e) or e.Position
	if not Capture.FiniteVector(p) then return nil,"TargetUnavailable" end
	local offset=a.Pose:PointToObjectSpace(p)
	local distance=offset.Magnitude
	-- Simple fictional forward interaction region. Not a ballistics solver:
	-- this is a deliberately broad game affordance for a user-selected fish.
	if distance>d.Range or distance<.05 then return nil,"OutOfRange" end
	if -offset.Z/distance<d.Front then return nil,"FaceTarget" end
	if not self.O.ClearPath(a.Pose.Position,p,e,a) then return nil,"Obstructed" end
	return e,nil,p
end
function Control:_effect(entry,slot,d,a,targetId,point,phase,outcome,duration,bubble)
	local now=self.O.Now()
	entry.NextId+=1
	local effect={Id=entry.Session.."/control/"..entry.NextId,Slot=slot,Kind=d.Kind,Phase=phase,
		OwnerUserId=a.OwnerUserId,VehicleId=a.VehicleId,WaterType=a.WaterType,TargetId=targetId,Position=point,Origin=a.Pose.Position,StartsAt=now,EndsAt=now+duration,Outcome=outcome}
	-- Cosmetic only: exactly one existing accepted cue gets its existing
	-- pulse's share of the fixed 3–7 beads. Never feed back into Guard,
	-- timing, progression, target, range, or accepted request count.
	if d.Kind=="Bubble"and type(bubble)=="table"then
		local count=Vfx.BubbleBeadsForPulse(bubble.Total,bubble.Index)
		if count then effect.BubbleBurstTotal=bubble.Total;effect.BubblePulseIndex=bubble.Index;effect.BubblePulseCount=count end
	end
	table.insert(entry.Effects,effect)
	while #entry.Effects>8 do table.remove(entry.Effects,1) end
	return effect
end
-- A deliberate virtual control effect that earns proficiency reserves an
-- actual ledger slot BEFORE the accepted game mutation. Backpressure is
-- explicit; no successful effect can fall out of a saturated queue.
function Control:_canReserveUse(uid,a,gear)
	if type(self.O.Aquarium.RecordGearUse)~="function" then return true end -- isolated no-persistence fixture
	local admission=self.O.Aquarium:GetAdmission(uid)
	if not admission then return false,"ProgressionUnavailable" end
	local list=self.UseBatches[uid]
	if list and #list>0 and list[1].Generation~=admission.Generation then return false,"ProgressionUnavailable" end
	if not list then
		local owners=0;for _ in pairs(self.UseBatches)do owners+=1 end
		if owners>=MAX_OWNERS then return false,"ProgressionBusy" end
	end
	local b=list and list[#list]
	if b and b.ItemId==gear.ItemId and b.Generation==admission.Generation and not b.Sealed and b.Count+(b.Reserved or 0)<5 then return true,admission,b end
	if list and #list>=MAX_BATCHES then return false,"ProgressionBusy" end
	return true,admission,nil
end
function Control:_reserveUse(uid,a,gear)
	local ok,admission,b=self:_canReserveUse(uid,a,gear)
	if not ok then return false,admission end
	if not admission then return true,nil end
	local list=self.UseBatches[uid] or {};self.UseBatches[uid]=list
	if not b then
		self.NextBatch+=1
		local world=string.gsub(tostring(a.WorldSessionId or "server"),"[^%w_.:/%-]",""):sub(1,40)
		local id="gear/"..world.."/"..tostring(uid).."/"..self.NextBatch
		b={Id=id,Owner=uid,Generation=admission.Generation,ItemId=gear.ItemId,Count=0,Reserved=0,
			Accepted={},Created=self.O.Now(),NextAt=self.O.Now()+4,InFlight=false,Sealed=false}
		table.insert(list,b);self.Proofs[id]=b
	end
	b.Reserved=(b.Reserved or 0)+1
	return true,b
end
function Control:_removeBatch(uid,b)
	self.Proofs[b.Id]=nil
	local list=self.UseBatches[uid]
	if list then local ix=table.find(list,b);if ix then table.remove(list,ix)end;if #list==0 then self.UseBatches[uid]=nil end end
end
function Control:_finishUse(uid,b,effect)
	if not b then return true end
	assert(b.Reserved and b.Reserved>0 and not b.Sealed,"Unreserved progression effect")
	b.Reserved-=1
	if effect and not b.Accepted[effect.Id] then
		b.Accepted[effect.Id]=true;b.Count+=1
		if b.Count>=5 then b.NextAt=self.O.Now() end
	end
	if b.Count==0 and b.Reserved==0 then self:_removeBatch(uid,b) end
	return effect~=nil
end
function Control:VerifyAcceptedGearUse(uid,generation,itemId,amount,proof)
	if type(proof)~="string" then return false end
	local b=self.Proofs[proof]
	return b~=nil and b.Sealed and b.Owner==uid and b.Generation==generation and b.ItemId==itemId and b.Count==amount and amount>=1 and amount<=10
end
function Control:_flush(uid,b)
	if b.InFlight or b.Count<1 or (b.Reserved or 0)>0 then return end
	local admission=self.O.Aquarium:GetAdmission(uid)
	-- Immutable accepted uses belong to the original admitted generation;
	-- never authorize a new token after verified old-lease loss.
	if not admission or admission.Generation~=b.Generation then return end
	b.Sealed=true;b.InFlight=true
	local spawn=self.O.Spawn or task.spawn
	spawn(function()
		local called,ok,receipt=pcall(self.O.Aquarium.RecordGearUse,self.O.Aquarium,uid,b.Generation,b.Id,b.ItemId,b.Count,b.Id)
		b.InFlight=false
		if called and ok then
			self:_removeBatch(uid,b)
			if self.O.OnProgress then pcall(self.O.OnProgress,uid,receipt) end
		else
			-- Same immutable receipt and proof until durable acknowledgement.
			b.NextAt=self.O.Now()+3
		end
	end)
end
function Control:HasPending(uid)
	local list=self.UseBatches[uid];return list~=nil and #list>0
end
function Control:TickLedger()
	local now=self.O.Now()
	for uid,list in pairs(self.UseBatches) do
		local b=list[1]
		if b and now>=b.NextAt then self:_flush(uid,b) end
	end
end
function Control:FlushUser(uid)
	local list=self.UseBatches[uid];if not list or #list==0 then return true end
	local b=list[1]
	-- Each new head gets an immediate departure attempt, but subsequent polls
	-- honor the actual retry backoff instead of flooding the store.
	if not b.FlushRequested then b.FlushRequested=true;b.NextAt=math.min(b.NextAt,self.O.Now()) end
	if self.O.Now()>=b.NextAt then self:_flush(uid,b) end
	return not self:HasPending(uid)
end
function Control:DetachProgress(uid,generation)
	-- Only the trusted bootstrap calls this after confirmed token loss and no
	-- active profile transaction. Preserve a bounded diagnostic witness, not
	-- new mutate/replay authority for somebody else's replacement lease.
	local list=self.UseBatches[uid];if not list then return true end
	for _,b in ipairs(list)do if b.Generation~=generation or b.InFlight or (b.Reserved or 0)>0 then return false end end
	for _,b in ipairs(list)do
		table.insert(self.LostProgress,{Id=b.Id,Owner=uid,Generation=b.Generation,ItemId=b.ItemId,Count=b.Count,At=self.O.Now(),Reason="LeaseLost"})
		while #self.LostProgress>MAX_LOST_WITNESSES do table.remove(self.LostProgress,1)end
		self.Proofs[b.Id]=nil
	end
	self.UseBatches[uid]=nil;return true
end
function Control:_apply(uid,a,entry,slot,gear,targetId,countUse,bubble)
	local d=Rules.Get(gear.WeaponId)
	local e,reason,p=self:_target(uid,a,targetId,d)
	if not e then
		self:_effect(entry,slot,d,a,targetId,a.Pose.Position,"Miss",reason,.28,bubble)
		return false,reason
	end
	local batch
	if countUse~=false then
		local reserved,proof=self:_reserveUse(uid,a,gear)
		if not reserved then return false,proof end -- no accepted effect, cooldown, or fabricated cue
		batch=proof
	end
	local values=Rules.Effect(gear)
	local ok,outcome
	if self.O.Encounter.ApplyControlForActor then
		ok,outcome=self.O.Encounter:ApplyControlForActor(uid,e.Id,values.Guard,values.Stagger,d.Kind,values.Slow)
	else self:_finishUse(uid,batch,nil);return false,"ControlUnavailable" end
	local fx=self:_effect(entry,slot,d,a,targetId,p,ok and "Impact" or "Miss",outcome,d.Kind=="PaddedTether" and 1.15 or .36,bubble)
	if countUse~=false then self:_finishUse(uid,batch,ok and fx or nil) end
	if ok and countUse~=false then
		if self.O.OnUse then pcall(self.O.OnUse,uid,gear.ItemId,fx.Id,{SessionId=entry.Session,TargetId=e.Id,WeaponId=gear.WeaponId,Slot=slot,Outcome=outcome}) end
	end
	return ok,outcome
end
function Control:Handle(uid,a,session,generation,slot,targetId,intent)
	if not active(a) or not slotValid(slot) then return false,"InvalidSlot" end
	local gear=self:_gear(uid,generation,a.FrameId,slot)
	if not gear then return false,"GearUnavailable" end
	local d=Rules.Get(gear.WeaponId)
	if not Rules.ValidIntent(d,intent) then return false,"InvalidControlIntent" end
	local entry=self:_entry(uid,session);local s=self:_slot(entry,slot,gear);local now=self.O.Now()
	if intent=="Release" then
		if s.Active then s.Active=false;s.ReadyAt=math.max(s.ReadyAt,now+Rules.Effect(gear).Cooldown);s.Phase="Cooling" end
		s.TargetId=nil;return true
	end
	local e,reason,p=self:_target(uid,a,targetId,d)
	if not e then return false,reason end
	if d.Kind=="Arc" and s.Active then
		if s.TargetId~=e.Id then return false,"ReleaseToChangeTarget" end
		s.HeldUntil=now+d.Refresh
		return true
	end
	if now<s.ReadyAt or s.Pending then return false,"Cooling" end
	if e.State=="STUNNED" or e.State=="RESTRAINED" then return false,"AlreadyExposed" end
	local available,blocked=self:_canReserveUse(uid,a,gear)
	if not available then return false,blocked end
	local values=Rules.Effect(gear);s.Reason=nil
	if d.Kind=="Bubble" then
		local remaining=s.BurstRemaining or d.Burst
		local index=d.Burst-remaining+1
		local total=s.BurstVisualTotal
		if index==1 or total==nil then
			-- Actual server-owned velocity, not drive input or client metadata.
			local speed=if Capture.FiniteVector(a.Velocity)then a.Velocity.Magnitude else 0
			total=Vfx.BubbleBurstTotal(speed)
		end
		local bubble={Total=total,Index=index}
		local applied,why=self:_apply(uid,a,entry,slot,gear,e.Id,nil,bubble)
		if not applied and (why=="ProgressionBusy" or why=="ProgressionUnavailable") then return false,why end
		s.BurstVisualTotal=total;s.BurstRemaining=remaining-1
		if s.BurstRemaining<=0 then s.BurstRemaining=d.Burst;s.ReadyAt=now+values.Cooldown;s.BurstVisualTotal=nil else s.ReadyAt=now+d.Interval end
		s.Phase="Cooling"
		return true
	elseif d.Kind=="Arc" then
		if s.Heat>.68 then return false,"TooHot" end
		s.Active=true;s.TargetId=e.Id;s.HeldUntil=now+d.Refresh;s.ActiveSince=now;s.LastPulse=now-d.Interval;s.CountedUse=false
		s.Phase="Channel";self:_effect(entry,slot,d,a,e.Id,p,"Charge",nil,.20)
		return true
	else
		s.Pending={At=now+d.Charge,TargetId=e.Id};s.TargetId=e.Id;s.Phase="Charge"
		s.ReadyAt=now+d.Charge+values.Cooldown
		self:_effect(entry,slot,d,a,e.Id,p,"Charge",nil,d.Charge)
		return true
	end
end
function Control:Step(uid,a,session,generation,allowed)
	local entry=self.Entries[uid]
	if not entry or entry.Session~=session then return end
	if not active(a) then self.Entries[uid]=nil;return end
	local now=self.O.Now();local dt=math.clamp(now-entry.LastAt,0,.2);entry.LastAt=now
	for slot,s in pairs(entry.Slots) do
		local d=Rules.Get(s.WeaponId)
		if not d then entry.Slots[slot]=nil;continue end
		local gear
		if s.Active or s.Pending then gear=self:_gear(uid,generation,a.FrameId,slot) end
		if (s.Active or s.Pending) and (not allowed or not gear or gear.ItemId~=s.ItemId) then
			-- A forced channel stop pays the same cooldown as a release.
			-- Charged gadgets already scheduled their cooldown on activation.
			local cooldown=if s.Active and d.Kind=="Arc" then d.Cooldown else .5
			s.Active=false;s.Pending=nil;s.TargetId=nil;s.Phase="Cooling";s.ReadyAt=math.max(s.ReadyAt,now+cooldown)
		end
		if s.Pending and now>=s.Pending.At then
			local pending=s.Pending;s.Pending=nil;s.Phase="Cooling";s.TargetId=nil
			if gear then
				local ok,why=self:_apply(uid,a,entry,slot,gear,pending.TargetId)
					if not ok and (why=="ProgressionBusy" or why=="ProgressionUnavailable")then s.Reason=why end
				-- A deliberate sonic pulse affects up to three genuine nearby
				-- registered fish in the same clear fictional interaction area.
				if ok and d.Kind=="Sonic" then
					local n=1 -- The primary impact counts toward the three-fish cap.
					for _,other in ipairs(self.O.Encounter:Search(uid,a.Pose.Position,a.WaterType,d.Range,8,false)) do
						if n>=3 then break end
						if other.Id~=pending.TargetId and self:_target(uid,a,other.Id,d)
							and self:_apply(uid,a,entry,slot,gear,other.Id,false) then n+=1 end
					end
				end
			end
		end
		if s.Active then
			local exhausted=now-s.ActiveSince>=d.MaxHold or s.Heat>=1 or now>s.HeldUntil
			local target=self:_target(uid,a,s.TargetId,d)
			if exhausted or not target or target.State=="STUNNED" or target.State=="RESTRAINED" then
				s.Active=false;s.Phase=s.Heat>=.96 and "Overheat" or "Cooling";s.ReadyAt=now+Rules.Effect(gear).Cooldown;s.TargetId=nil
			else
				s.Heat=math.min(1,s.Heat+dt*d.HeatRate)
				if now>=s.LastPulse+d.Interval then
						s.LastPulse=now;local hit,why=self:_apply(uid,a,entry,slot,gear,s.TargetId,not s.CountedUse)
						if hit then s.CountedUse=true
						elseif why=="ProgressionBusy" or why=="ProgressionUnavailable" then s.Active=false;s.Phase="Cooling";s.ReadyAt=now+Rules.Effect(gear).Cooldown;s.TargetId=nil;s.Reason=why end
					end
			end
		else
			s.Heat=math.max(0,s.Heat-dt*.40)
			if not s.Pending and now>=s.ReadyAt then s.Phase="Ready" end
		end
	end
end
function Control:Snapshot(uid,a,session,owner,generation)
	local entry=self.Entries[uid]
	if not entry or entry.Session~=session then entry={Slots={},Effects={}} end
	local loadout=owner and owner.Gear and owner.Gear.Loadouts and owner.Gear.Loadouts[a.FrameId]
	local inventory=owner and owner.Gear and owner.Gear.Inventory
	local slots={}
	for i=1,2 do
		local itemId=loadout and loadout.Valid and loadout["Slot"..i]
		local gear=itemId and inventory and inventory[itemId]
		if Rules.ValidGear(gear) then
			local s=entry.Slots[i];if s and s.ItemId~=gear.ItemId then s=nil end
			local d=Rules.Get(gear.WeaponId)
			table.insert(slots,{Slot=i,ItemId=gear.ItemId,WeaponId=gear.WeaponId,Name=d.Name,Level=gear.Level,Phase=s and s.Phase or "Ready",
				ReadyAt=s and s.ReadyAt or 0,Heat=s and s.Heat or 0,BurstRemaining=s and s.BurstRemaining or d.Burst,TargetId=s and s.TargetId,Reason=s and s.Reason,Intent=d.Kind=="Arc" and "Hold" or "Tap",Range=d.Range})
		else table.insert(slots,{Slot=i,Phase="Empty"}) end
	end
	local now=self.O.Now();local effects={}
	for _,fx in ipairs(entry.Effects) do if now<fx.EndsAt then table.insert(effects,fx) end end
	return {Slots=slots,Effects=effects}
end
function Control:NearbyEffects(uid,position,water)
	local now=self.O.Now();local out={}
	for other,entry in pairs(self.Entries) do
		if other~=uid then
			for _,fx in ipairs(entry.Effects) do
				if fx.WaterType==water and now<fx.EndsAt and (position-fx.Position).Magnitude<=80 then table.insert(out,fx) end
			end
		end
	end
	table.sort(out,function(a,b)return a.StartsAt>b.StartsAt end)
	while #out>8 do table.remove(out) end
	return out
end
function Control:Remove(uid) self.Entries[uid]=nil end
return Control
