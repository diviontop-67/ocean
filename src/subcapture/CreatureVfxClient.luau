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
local function makeSet(folder)
	local set={Rings={},Glints={},Core=part(folder),Outer=part(folder),Pulse=part(folder)}
	for i=1,12 do set.Rings[i]=part(folder) end
	for i=1,5 do set.Glints[i]=part(folder) end
	return set
end
local function clear(set)
	for _,p in ipairs(set.Rings)do hide(p)end;for _,p in ipairs(set.Glints)do hide(p)end
	hide(set.Core);hide(set.Outer);hide(set.Pulse)
end
function VFX.new(parent,opts)
	local folder=Instance.new("Folder");folder.Name="TT_V12_ControlVFX";folder.Parent=parent
	return setmetatable({Folder=folder,Active={},Pool={},O=opts or {}},VFX)
end
function VFX:_retire(id)
	local set=self.Active[id]
	if not set then return end
	clear(set);self.Active[id]=nil
	if #self.Pool<8 then table.insert(self.Pool,set)
	else
		for _,p in ipairs(set.Rings)do p:Destroy()end;for _,p in ipairs(set.Glints)do p:Destroy()end
		set.Core:Destroy();set.Outer:Destroy();set.Pulse:Destroy()
	end
end
function VFX:_origin(fx)
	if type(fx.VehicleId)~="string" or type(fx.Id)~="string" then return nil end
	local localId=Players.LocalPlayer and (Players.LocalPlayer:GetAttribute("TT_V12OwnerKey") or Players.LocalPlayer.UserId)
	if fx.OwnerUserId==localId and self.O.GetControlOrigin then
		local ok,p=pcall(self.O.GetControlOrigin,fx.Slot,fx.OwnerUserId,fx.VehicleId,fx.Id)
		if ok and typeof(p)=="Vector3" then return p end
	elseif fx.OwnerUserId~=localId and self.O.GetOtherControlOrigin then
		local ok,p=pcall(self.O.GetOtherControlOrigin,fx.OwnerUserId,fx.Slot,fx.VehicleId,fx.Id)
		if ok and typeof(p)=="Vector3" then return p end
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
	local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
	local segments=(mobile or reduced) and 6 or 12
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
	elseif fx.Phase=="Impact" and fx.Kind=="Bubble" and origin then
		-- Brief bright bubbles already leaving accepted origin, then a
		-- small target pop; no simulated weapon path or unverified contact.
		ball(set.Pulse,origin:Lerp(fx.Position,math.min(1,.82+u)),.10,pal.Main,.72*q.Opacity)
	elseif fx.Phase=="Charge" then ball(set.Pulse,pos,.13+.14*u,pal.Hot,.45*q.Opacity) end
	local glints=math.min(q.Glints,mobile and 2 or 5)
	if fx.Phase=="Impact" then
		for i=1,glints do
			local angle=(i-1)*math.pi*2/glints+.61
			local p=pos+(right*math.cos(angle)+up*math.sin(angle))*q.Radius*1.22+normal*(u*.38)
			ball(set.Glints[i],p,math.max(.02,.075*(1-u)),i==1 and pal.Hot or pal.Main,q.Opacity)
		end
	end
end
function VFX:Update(effects,now,reduced)
	local wanted={}
	local latestArc={}
	for _,fx in ipairs(effects or {}) do
		if type(fx.Id)=="string" and type(fx.StartsAt)=="number" and type(fx.EndsAt)=="number" and now<fx.EndsAt and typeof(fx.Position)=="Vector3" then
			if fx.Kind=="Arc" and fx.Phase=="Impact" then
				local k=tostring(fx.OwnerUserId).."/"..tostring(fx.Slot)
				local old=latestArc[k];if not old or fx.StartsAt>old.StartsAt then latestArc[k]=fx end
			else table.insert(wanted,fx) end
		end
	end
	for _,fx in pairs(latestArc)do table.insert(wanted,fx)end
	table.sort(wanted,function(a,b)return a.StartsAt>b.StartsAt end)
	local seen={}
	for i=1,math.min(8,#wanted) do
		local fx=wanted[i];seen[fx.Id]=true;local set=self.Active[fx.Id]
		if not set then
			set=table.remove(self.Pool) or makeSet(self.Folder);self.Active[fx.Id]=set
			if self.O.OnEffect then pcall(self.O.OnEffect,fx) end
		end
		self:_draw(set,fx,now,reduced)
	end
	for id in pairs(self.Active) do if not seen[id] then self:_retire(id) end end
end
function VFX:Destroy()
	self.Folder:Destroy();table.clear(self.Active);table.clear(self.Pool)
end
return VFX
