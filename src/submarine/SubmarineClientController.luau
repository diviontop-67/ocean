--!nonstrict
-- Local INPUT and external camera only. Never mutate authoritative root.
local function sibling(name)
	if script and script.Parent then return require(script.Parent:WaitForChild(name))end
	return require("./"..name)
end
local Config=sibling("SubmarineConfig")
local Camera=sibling("SubmarineCameraController")
local Client={};Client.__index=Client
local ACTIVE={Flight=true,Capture=true}
local AXES={"Surge","Strafe","Heave","Yaw","Pitch","Roll","Brake"}
local AXIS={};for _,a in ipairs(AXES)do AXIS[a]=true end
local MOD=4294967296
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function uint(x)return finite(x)and x>=0 and x<MOD and x==math.floor(x)end
local function newer(x,y)return y==nil or ((x-y)%MOD>0 and (x-y)%MOD<MOD*.5)end
local function shape(x)
	x=math.clamp(if finite(x)then x else 0,-1,1)
	local m=math.abs(x);return if m<.12 then 0 else math.sign(x)*((m-.12)/.88)^1.15
end
function Client.new(opts)
	local self=setmetatable({},Client)
	self.Player=assert(opts.Player);self.World=assert(opts.World);self.Remotes=assert(opts.Remotes)
	self.Input=opts.UserInputService or game:GetService("UserInputService")
	self.Run=opts.RunService or game:GetService("RunService")
	self.StateChanged=opts.StateChanged;self.ResultChanged=opts.ResultChanged
	self.PrimaryAction=opts.PrimaryAction;self.CaptureAction=opts.CaptureAction;self.AimDelta=opts.AimDelta;self.Settings=opts.Settings or {}
	self.Camera=Camera.new({World=self.World,Player=self.Player,Settings=self.Settings})
	self.Connection={};self.Sources={};self.State=nil;self.Sequence=0;self.RequestId=0
	self.Enabled=true;self.Focused=true;self.Context="Flight";self.Started=false
	self.Accumulator=0;self.ReleaseLatch=false;self.LastReleased=nil;self.Model=nil;self.Root=nil
	self.MouseMode=nil;self.MousePrevious=nil;self.MouseDelta=Vector2.zero;self.CaptureTarget=nil
	return self
end
function Client:getState()return self.State end
function Client:getModel()
	if not self.State then return nil end
	if self.Model and self.Model.Parent and self.Model:GetAttribute("TT_V12VehicleId")==self.State.VehicleId and self.Root and self.Root.Parent then return self.Model,self.Root end
	self.Model=nil;self.Root=nil
	local folder=self.World:FindFirstChild("V12Submarines")
	if folder then for _,model in ipairs(folder:GetChildren())do
		if model:IsA("Model")and model:GetAttribute("TT_V12VehicleId")==self.State.VehicleId then
			local root=model:FindFirstChild("SubRoot")
			if root and root:IsA("BasePart")then self.Model=model;self.Root=root;return model,root end
		end
	end end
	return nil
end
function Client:_active()
	local s=self.State
	return self.Started and self.Enabled and self.Focused and s and ACTIVE[s.Phase]==true
		and self.Context~="InteractionModal"and self.World:GetAttribute("StormMenuActive")~=true
		and self.Input:GetFocusedTextBox()==nil
end
function Client:setHeldAxis(axis,value,source)
	if not AXIS[axis]or type(source or "Touch")~="string"or # (source or "Touch")>32 then return false end
	source=source or "Touch"
	local by=self.Sources[axis]or {};self.Sources[axis]=by
	if not self:_active()or not finite(value)or math.abs(value)<.001 then by[source]=nil;return true end
	by[source]=math.clamp(value,if axis=="Brake"then 0 else -1,1);return true
end
function Client:_restoreMouse()
	if self.MouseMode~=nil and self.MousePrevious~=nil then
		pcall(function()self.Input.MouseBehavior=self.MousePrevious end)
	end
	self.MouseMode=nil;self.MousePrevious=nil;self.MouseDelta=Vector2.zero
end
function Client:_clear(release)
	self.Sources={};self.MouseDelta=Vector2.zero;self:_restoreMouse()
	local s=self.State
	if release and s and ACTIVE[s.Phase]and not self.ReleaseLatch then
		self.ReleaseLatch=true;self.LastReleased=s.InputEpoch
		self.Remotes.SubRelease:FireServer(s.Generation,s.InputEpoch)
	end
end
function Client:setInputEnabled(enabled)
	enabled=enabled==true
	if self.Enabled==enabled then return end
	self.Enabled=enabled
	if not enabled then self:_clear(true)end
end
function Client:setContext(context)
	if context~="Flight"and context~="Capture"and context~="InteractionModal"then return false end
	if context~=self.Context then self.Context=context;self:_clear(true)end
	return true
end
function Client:setCaptureTarget(targetPosition)self.CaptureTarget=targetPosition end
function Client:orbitBy(yaw,pitch)if finite(yaw)and finite(pitch)then self.Camera:orbitBy(yaw,pitch)end end
function Client:zoomBy(delta)if finite(delta)then self.Camera:zoomBy(delta)end end
function Client:invoke(action,value)
	local s=self.State
	if not s or type(action)~="string"then return false end
	if action=="Board"and s.CanBoard~=true then return false end
	if action=="Dock"and s.CanDock~=true then return false end
	self.RequestId=(self.RequestId+1)%MOD
	self.Remotes.SubAction:FireServer({Generation=s.Generation,RequestId=self.RequestId,Action=action,Value=value})
	return true
end
function Client:_acceptState(state)
	if type(state)~="table"or not uint(state.Generation)or not uint(state.InputEpoch)or not finite(state.Revision)
		or type(state.VehicleId)~="string"or not Config.getFrame(state.FrameId)or typeof(state.Pose)~="CFrame"then return end
	local sid=self.World:GetAttribute("TT_V12WorldSessionId")
	local uid=self.Player:GetAttribute("TT_V12OwnerKey")or self.Player.UserId
	if state.WorldSessionId~=sid or state.OwnerUserId~=uid then return end
	local old=self.State
	if old then
		if state.Generation~=old.Generation and not newer(state.Generation,old.Generation)then return end
		if state.Generation==old.Generation and state.Revision<old.Revision then return end
	end
	local changed=old==nil or state.Generation~=old.Generation or state.InputEpoch~=old.InputEpoch or state.Phase~=old.Phase
	self.State=state
	if changed then
		self:_clear(false);self.Sequence=0;self.LastReleased=nil
		if old==nil or state.Generation~=old.Generation then self.RequestId=0;self.Model=nil;self.Root=nil end
		if self.Context~="InteractionModal"then self.Context=if state.Phase=="Capture"then "Capture"else "Flight"end
	end
	if not ACTIVE[state.Phase]and state.Phase~="Docking"then self.Camera:release()end
	if self.StateChanged then pcall(self.StateChanged,state)end
end
local function keys(k)
	if k==Enum.KeyCode.W then return "Surge",1 elseif k==Enum.KeyCode.S then return "Surge",-1
	elseif k==Enum.KeyCode.A then return "Strafe",-1 elseif k==Enum.KeyCode.D then return "Strafe",1
	elseif k==Enum.KeyCode.Space then return "Heave",1 elseif k==Enum.KeyCode.LeftControl then return "Heave",-1
	elseif k==Enum.KeyCode.Q then return "Roll",-1 elseif k==Enum.KeyCode.E then return "Roll",1 end
	return nil,nil
end
function Client:_sensitivity()
	return math.clamp(if finite(self.Settings.Sensitivity)then self.Settings.Sensitivity else 1,.25,2)
end
function Client:_mouseStart(mode)
	if self.MouseMode~=nil then return end
	self.MousePrevious=self.Input.MouseBehavior;self.MouseMode=mode
	pcall(function()self.Input.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition end)
end
function Client:_began(input,processed)
	if processed or not self.Enabled or not self.Focused or self.Context=="InteractionModal"or self.World:GetAttribute("StormMenuActive")==true or self.Input:GetFocusedTextBox()then return end
	local kind=input.UserInputType;local k=input.KeyCode
	if not self:_active()then
		if self.State and self.State.Phase=="Docked"and (k==Enum.KeyCode.F or k==Enum.KeyCode.ButtonA)and self.PrimaryAction then self.PrimaryAction()end
		return
	end
	local axis,value=keys(k)
	if axis then self:setHeldAxis(axis,value,"Key_"..k.Name);return end
	if k==Enum.KeyCode.X then self:invoke("ReLevel");return end
	if k==Enum.KeyCode.LeftShift then if self.CaptureAction then self.CaptureAction("Toggle")end;return end
	if k==Enum.KeyCode.R then if self.CaptureAction then self.CaptureAction("Sonar")end;return end
	if k==Enum.KeyCode.F then if self.State.CanDock and self.Context~="Capture"and self.PrimaryAction and self.PrimaryAction()then return end;if self.CaptureAction then self.CaptureAction("Ability")end;return end
	if k==Enum.KeyCode.ButtonX then if self.CaptureAction then self.CaptureAction("SelectCenter")end;return end
	if kind==Enum.UserInputType.MouseButton3 then self:_mouseStart("Orbit");return end
	if kind==Enum.UserInputType.MouseButton2 then
		if self.Input:IsKeyDown(Enum.KeyCode.LeftAlt)then self:_mouseStart("Orbit")
		else self:_mouseStart("Steer")end
		return
	end
	-- Tool controls are delegated, not another flight-heave binding.
	if self.CaptureAction then
		if kind==Enum.UserInputType.MouseButton1 then self.CaptureAction(if self.Context=="Capture"then "Primary"else "SelectPointer")
		elseif k==Enum.KeyCode.ButtonA or (self.Context=="Capture"and k==Enum.KeyCode.ButtonR2) then self.CaptureAction("Primary")end
	end
end
function Client:_ended(input)
	local axis=keys(input.KeyCode)
	if axis then self:setHeldAxis(axis,0,"Key_"..input.KeyCode.Name)end
	if input.UserInputType==Enum.UserInputType.MouseButton2 or input.UserInputType==Enum.UserInputType.MouseButton3 then self:_restoreMouse()end
end
function Client:_changed(input,processed)
	if not self:_active()then return end
	if input.UserInputType==Enum.UserInputType.MouseMovement then
		local d=Vector2.new(input.Delta.X,input.Delta.Y)
		local sensitivity=self:_sensitivity()
		if self.MouseMode=="Steer"then self.MouseDelta+=d*sensitivity
		elseif self.MouseMode=="Orbit"then self.Camera:orbitBy(-d.X*.006*sensitivity,-d.Y*.006*sensitivity)
		elseif not processed and self.Context=="Capture"and self.AimDelta then self.AimDelta(d.X*.004*sensitivity,-d.Y*.004*sensitivity,0)end
	elseif input.UserInputType==Enum.UserInputType.MouseWheel and not processed then
		self.Camera:zoomBy(-input.Position.Z*2.2)
	end
end
function Client:_gamepad(dt)
	local ok,items=pcall(function()return self.Input:GetGamepadState(Enum.UserInputType.Gamepad1)end)
	local pad={}
	if ok then for _,i in ipairs(items)do pad[i.KeyCode]=i end end
	local function pos(k)local q=pad[k];return if q then q.Position else Vector3.zero end
	local function down(k)local q=pad[k];return q~=nil and(q.UserInputState==Enum.UserInputState.Begin or q.UserInputState==Enum.UserInputState.Change)end
	local l,r=pos(Enum.KeyCode.Thumbstick1),pos(Enum.KeyCode.Thumbstick2)
	self:setHeldAxis("Strafe",shape(l.X),"Pad");self:setHeldAxis("Surge",shape(l.Y),"Pad")
	local orbit=down(Enum.KeyCode.ButtonL3)
	if orbit then
		self.Camera:orbitBy(-shape(r.X)*dt*1.8,shape(r.Y)*dt*1.6)
		self:setHeldAxis("Yaw",0,"Pad");self:setHeldAxis("Pitch",0,"Pad")
	elseif self.Context=="Capture"and not down(Enum.KeyCode.ButtonR3)then
		self:setHeldAxis("Yaw",0,"Pad");self:setHeldAxis("Pitch",0,"Pad")
		if self.AimDelta then self.AimDelta(shape(r.X)*dt*1.5,shape(r.Y)*dt*1.5,0)end
	else self:setHeldAxis("Yaw",shape(r.X),"Pad");self:setHeldAxis("Pitch",shape(r.Y),"Pad")end
	if self.Context=="Capture"then
		self:setHeldAxis("Heave",0,"Pad");self:setHeldAxis("Roll",0,"Pad")
	else
		self:setHeldAxis("Heave",math.clamp(pos(Enum.KeyCode.ButtonR2).Z-pos(Enum.KeyCode.ButtonL2).Z,-1,1),"Pad")
		self:setHeldAxis("Roll",(if down(Enum.KeyCode.ButtonR1)then 1 else 0)-(if down(Enum.KeyCode.ButtonL1)then 1 else 0),"Pad")
	end
end
function Client:_send(dt)
	if not self:_active()then self:_clear(true);return end
	local _,root=self:getModel()
	if not root then self:_clear(true);return end
	self.ReleaseLatch=false
	self:_gamepad(dt)
	self.Accumulator+=math.min(dt,.1)
	if self.Accumulator+1e-6<1/Config.InputHz then return end
	local interval=math.max(self.Accumulator,1/Config.InputHz);self.Accumulator=0
	if self.MouseMode=="Steer"then
		local speed=math.max(interval*185,1)
		self:setHeldAxis("Yaw",math.clamp(self.MouseDelta.X/speed,-1,1),"Mouse")
		self:setHeldAxis("Pitch",math.clamp(-self.MouseDelta.Y/speed,-1,1),"Mouse")
	else self:setHeldAxis("Yaw",0,"Mouse");self:setHeldAxis("Pitch",0,"Mouse")end
	self.MouseDelta=Vector2.zero
	local s=self.State;self.Sequence=(self.Sequence+1)%MOD
	local q={Generation=s.Generation,InputEpoch=s.InputEpoch,Sequence=self.Sequence}
	for _,axis in ipairs(AXES)do
		local sum=0
		for _,x in pairs(self.Sources[axis]or {})do sum+=x end
		q[axis]=math.clamp(sum,if axis=="Brake"then 0 else -1,1)
	end
	self.Remotes.SubInput:FireServer(q)
end
function Client:start()
	if self.Started then return end;self.Started=true
	local function add(signal,fn)self.Connection[#self.Connection+1]=signal:Connect(fn)end
	add(self.Remotes.SubState.OnClientEvent,function(state)self:_acceptState(state)end)
	add(self.Remotes.SubResult.OnClientEvent,function(r)
		if type(r)=="table"and self.State and r.Generation==self.State.Generation
			and r.WorldSessionId==self.State.WorldSessionId and self.ResultChanged then self.ResultChanged(r)end
	end)
	add(self.Input.InputBegan,function(i,p)self:_began(i,p)end)
	add(self.Input.InputEnded,function(i)self:_ended(i)end)
	add(self.Input.InputChanged,function(i,p)self:_changed(i,p)end)
	add(self.Input.WindowFocusReleased,function()self.Focused=false;self:_clear(true)end)
	add(self.Input.WindowFocused,function()self.Focused=true;self:_clear(false)end)
	add(self.Input.TextBoxFocused,function()self:_clear(true)end)
	add(self.Player.CharacterRemoving,function()self:_clear(true);self.Camera:release()end)
	add(self.Run.Heartbeat,function(dt)self:_send(dt)end)
	self.RenderName="TT_V12SubmarineCamera_"..tostring(self.Player.UserId)
	self.Run:BindToRenderStep(self.RenderName,Enum.RenderPriority.Camera.Value+1,function(dt)
		local s=self.State;local _,root=self:getModel()
		local frame=s and Config.getFrame(s.FrameId)
		if frame then self.Camera:update(dt,s,root,frame,self.CaptureTarget)else self.Camera:release()end
	end)
	local pg=self.Player:FindFirstChildOfClass("PlayerGui");if pg then pg:SetAttribute("TT_SubmarineClientReady",true)end
end
function Client:destroy()
	if not self.Started then return end
	self:_clear(true);self.Started=false
	for _,c in ipairs(self.Connection)do c:Disconnect()end;self.Connection={}
	if self.RenderName then self.Run:UnbindFromRenderStep(self.RenderName)end
	self.Camera:destroy()
	local pg=self.Player:FindFirstChildOfClass("PlayerGui");if pg then pg:SetAttribute("TT_SubmarineClientReady",false)end
end
return Client
