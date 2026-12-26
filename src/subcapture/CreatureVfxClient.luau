--!nonstrict
-- Original bounded V12 arcade VFX. Only server-built accepted effect records
-- reach this controller. A few directional layers, saturated body/thin core,
-- no permanent particles, no screen-filling flash, no asset IDs to guess.
local RS=game:GetService("ReplicatedStorage")
local Timing=require(RS:WaitForChild("SubcaptureShared"):WaitForChild("CreatureVfxTiming"))
local UIS=game:GetService("UserInputService")
local Players=game:GetService("Players")
local VFX={}
VFX.__index=VFX
local Colors={
	Bubble={Main=Color3.fromRGB(60,204,221),Hot=Color3.fromRGB(205,251,255),Dark=Color3.fromRGB(20,95,151)},
	Sonic={Main=Color3.fromRGB(62,223,195),Hot=Color3.fromRGB(211,255,237),Dark=Color3.fromRGB(17,118,127)},
	PaddedTether={Main=Color3.fromRGB(255,180,75),Hot=Color3.fromRGB(255,243,180),Dark=Color3.fromRGB(194,83,50)},
	Arc={Main=Color3.fromRGB(85,193,255),Hot=Color3.fromRGB(228,246,255),Dark=Color3.fromRGB(96,74,201)},
}
local VALID_PHASE={Charge=true,Impact=true,Miss=true}
local MAX_DURATION=2.5
local MAX_SEEN=128
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function vec(v)return typeof(v)=="Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z) end
local function identity(v,max)return type(v)=="string" and #v>0 and #v<=max end
local function localOwner()
	local p=Players.LocalPlayer
	return p and (p:GetAttribute("TT_V12OwnerKey") or p.UserId)
end
local function valid(fx,now)
	if type(fx)~="table" or not identity(fx.Id,192) or not identity(fx.VehicleId,128)
		or not finite(fx.OwnerUserId) or fx.OwnerUserId~=math.floor(fx.OwnerUserId) or fx.OwnerUserId<=0
		or (fx.Slot~=1 and fx.Slot~=2) or not Colors[fx.Kind] or not VALID_PHASE[fx.Phase] then return false end
	return finite(fx.StartsAt) and finite(fx.EndsAt) and fx.StartsAt<=now and now<fx.EndsAt
		and fx.EndsAt-fx.StartsAt>0 and fx.EndsAt-fx.StartsAt<=MAX_DURATION and vec(fx.Position)
end
local function part(parent)
	local p=Instance.new("Part");p.Name="Effect";p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
	p.Material=Enum.Material.Neon;p.Transparency=1;p.Size=Vector3.one*.05;p.Parent=parent;return p
end
local function hide(p) p.Transparency=1 end
local function line(p,a,b,width,color,opacity)
	local d=b-a
	if d.Magnitude<.005 or opacity<=.01 then hide(p);return end
	p.Shape=Enum.PartType.Block;p.Size=Vector3.new(width,width,d.Magnitude);p.CFrame=CFrame.lookAt((a+b)*.5,b)
	p.Color=color;p.Transparency=1-math.clamp(opacity,0,1)
end
local function ball(p,position,radius,color,opacity)
	if radius<.015 or opacity<=.01 then hide(p);return end
	p.Shape=Enum.PartType.Ball;p.Size=Vector3.one*radius*2;p.CFrame=CFrame.new(position);p.Color=color;p.Transparency=1-math.clamp(opacity,0,1)
end
local function makeSet(folder,segments,glints)
	local set={Rings={},Glints={},Core=part(folder),Outer=part(folder),Pulse=part(folder)}
	for i=1,segments do set.Rings[i]=part(folder) end
	for i=1,glints do set.Glints[i]=part(folder) end
	return set
end
local function clear(set)
	for _,p in ipairs(set.Rings)do hide(p)end;for _,p in ipairs(set.Glints)do hide(p)end
	hide(set.Core);hide(set.Outer);hide(set.Pulse)
end
function VFX.new(parent,opts)
	local folder=Instance.new("Folder");folder.Name="TT_V12_ControlVFX";folder.Parent=parent
	local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
	return setmetatable({Folder=folder,Active={},Pool={},Seen={},SeenCount=0,O=opts or {},
		Mobile=mobile,MaxActive=mobile and 4 or 8,Segments=mobile and 6 or 12,Glints=mobile and 2 or 5},VFX)
end
function VFX:_retire(id)
	local set=self.Active[id]
	if not set then return end
	clear(set);self.Active[id]=nil
	if #self.Pool<self.MaxActive then table.insert(self.Pool,set)
	else
		for _,p in ipairs(set.Rings)do p:Destroy()end;for _,p in ipairs(set.Glints)do p:Destroy()end
		set.Core:Destroy();set.Outer:Destroy();set.Pulse:Destroy()
	end
end
function VFX:_origin(fx)
	if type(fx.VehicleId)~="string" or type(fx.Id)~="string" then return nil end
	local localId=localOwner()
	if fx.OwnerUserId==localId and self.O.GetControlOrigin then
		local ok,p=pcall(self.O.GetControlOrigin,fx.Slot,fx.OwnerUserId,fx.VehicleId,fx.Id)
		if ok and vec(p) then return p end
	elseif fx.OwnerUserId~=localId and self.O.GetOtherControlOrigin then
		local ok,p=pcall(self.O.GetOtherControlOrigin,fx.OwnerUserId,fx.Slot,fx.VehicleId,fx.Id)
		if ok and vec(p) then return p end
	end
	-- Missing actual mounted marker: target-only effect, not guessed muzzle.
	return nil
end
function VFX:_draw(set,fx,now,reduced)
	clear(set)
	local span=math.max(.05,fx.EndsAt-fx.StartsAt)
	local u=math.clamp((now-fx.StartsAt)/span,0,1)
	local q=Timing.Sample(fx.Kind,fx.Phase,u,reduced)
	local pal=Colors[fx.Kind] or Colors.Bubble
	local origin=self:_origin(fx)
	local pos=fx.Phase=="Charge" and origin or fx.Position
	if not pos then return end -- no false charge position if imported marker absent.
	local direction=origin and (fx.Position-origin) or Vector3.new(0,0,1)
	if direction.Magnitude<.05 then direction=Vector3.new(0,0,1) end
	local normal=direction.Unit
	local cf=CFrame.lookAt(pos,pos+normal)
	local right,up=cf.RightVector,cf.UpVector
	local segments=math.min(#set.Rings,reduced and 6 or 12)
	-- One expanding/contracting open ring, alternating thin hot rim accents.
	for i=1,segments do
		local t=(i-1)*math.pi*2/segments;local t2=i*math.pi*2/segments
		local a=pos+q.Radius*(right*math.cos(t)+up*math.sin(t))
		local b=pos+q.Radius*(right*math.cos(t2)+up*math.sin(t2))
		local color=i%3==0 and pal.Hot or fx.Phase=="Miss" and Color3.fromRGB(232,176,108) or pal.Main
		line(set.Rings[i],a,b,q.Width,color,q.Opacity)
	end
	if fx.Phase=="Impact" and origin and (fx.Kind=="PaddedTether" or fx.Kind=="Arc") then
		local endp=fx.Position
		if fx.Kind=="PaddedTether" and u>.75 then endp=origin:Lerp(fx.Position,1-(u-.75)/.25) end
		line(set.Outer,origin,endp,q.Width*2.1,pal.Dark,.63*q.Opacity)
		line(set.Core,origin,endp,q.Width,pal.Main,.92*q.Opacity)
		ball(set.Pulse,origin:Lerp(endp,q.Travel),q.Width*1.7,pal.Hot,.85*q.Opacity)
	elseif (fx.Phase=="Impact"or fx.Phase=="Miss") and fx.Kind=="Bubble" and origin then
		-- One accepted pulse owns 1..3 decorative beads from its actual
		-- server-selected 3..7-per-burst distribution. Reuse the same three
		-- existing effect parts on desktop/mobile; never emit extra hits,
		-- events, audio cues or guessed origins.
		local beads={set.Pulse,set.Core,set.Outer}
		local count=Timing.BubbleCueBeads(fx)
		for i=1,count do
			local b=Timing.BubbleBeadSample(i,count,u,reduced)
			if b then
				local p
				if fx.Phase=="Impact"then p=origin:Lerp(fx.Position,b.Travel)+right*b.Side+up*b.Up
				else
					-- A lost/blocked accepted pulse can only leave a small
					-- source bubble; never point it toward a guessed target or
					-- the actor position used by a fallback miss record.
					p=origin+right*b.Side*1.5+up*b.Up+Vector3.yAxis*(.12+.40*u+i*.06)
				end
				ball(beads[i],p,b.Radius,i==1 and pal.Hot or pal.Main,b.Opacity)
			end
		end
	elseif fx.Phase=="Charge" then ball(set.Pulse,pos,.13+.14*u,pal.Hot,.45*q.Opacity) end
	-- The Bubble ring is already the accepted target pop. Do not spawn
	-- additional spherical glints that could be mistaken for extra beads.
	local glints=if fx.Kind=="Bubble"then 0 else math.min(q.Glints,#set.Glints)
	if fx.Phase=="Impact" then
		for i=1,glints do
			local angle=(i-1)*math.pi*2/glints+.61
			local p=pos+(right*math.cos(angle)+up*math.sin(angle))*q.Radius*1.22+normal*(u*.38)
			ball(set.Glints[i],p,math.max(.02,.075*(1-u)),i==1 and pal.Hot or pal.Main,q.Opacity)
		end
	end
end
function VFX:Update(effects,now,reduced)
	if self.Destroyed or not finite(now) or (self.LastNow and now<self.LastNow) then return end
	self.LastNow=now
	for id,ends in pairs(self.Seen)do
		if now>=ends then self.Seen[id]=nil;self.SeenCount-=1 end
	end
	local wanted,latestArc,unique={}, {}, {}
	if type(effects)~="table" then effects={} end
	for _,fx in ipairs(effects) do
		if valid(fx,now) and not unique[fx.Id] then
			unique[fx.Id]=true
			if fx.Kind=="Arc" and fx.Phase=="Impact" then
				-- Key by exact current vehicle, not another generation or
				-- replacement carrier in the same owner's slot.
				local k=tostring(fx.OwnerUserId).."/"..fx.VehicleId.."/"..tostring(fx.Slot)
				local old=latestArc[k]
				if not old or fx.StartsAt>old.StartsAt or (fx.StartsAt==old.StartsAt and fx.Id>old.Id) then latestArc[k]=fx end
			else table.insert(wanted,fx) end
		end
	end
	for _,fx in pairs(latestArc)do table.insert(wanted,fx)end
	local owner=localOwner()
	table.sort(wanted,function(a,b)
		local ownA,ownB=a.OwnerUserId==owner,b.OwnerUserId==owner
		if ownA~=ownB then return ownA end -- own action feedback first
		if a.StartsAt~=b.StartsAt then return a.StartsAt>b.StartsAt end
		return a.Id<b.Id
	end)
	local seen={}
	for i=1,math.min(self.MaxActive,#wanted) do seen[wanted[i].Id]=true end
	-- Reconcile removals BEFORE allocating. An 8->8 replacement must reuse the
	-- same eight sets, never transiently allocate sixteen sets and keep them.
	for id in pairs(self.Active) do if not seen[id] then self:_retire(id) end end
	for i=1,math.min(self.MaxActive,#wanted) do
		local fx=wanted[i];local set=self.Active[fx.Id]
		if not set then
			set=table.remove(self.Pool) or makeSet(self.Folder,self.Segments,self.Glints);self.Active[fx.Id]=set
			-- Pooled geometry is not event identity. A still-live cue evicted
			-- for budget reasons must not replay its accepted audio callback.
			-- Fail closed under impossible >128 simultaneous live IDs.
			if not self.Seen[fx.Id] and self.SeenCount<MAX_SEEN then
				self.Seen[fx.Id]=fx.EndsAt;self.SeenCount+=1
				if self.O.OnEffect then pcall(self.O.OnEffect,fx) end
			end
		end
		self:_draw(set,fx,now,reduced)
	end
end
function VFX:Destroy()
	if self.Destroyed then return end
	self.Destroyed=true;self.Folder:Destroy();table.clear(self.Active);table.clear(self.Pool);table.clear(self.Seen);self.SeenCount=0
end
return VFX
