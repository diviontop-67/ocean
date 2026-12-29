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
local OCCUPIED={Flight=true,Capture=true,Docking=true,Crash=true,Recall=true}
local AXES={"Surge","Strafe","Heave","Yaw","Pitch","Roll","Brake"}
local AXIS={};for _,a in ipairs(AXES)do AXIS[a]=true end
local BindingCatalog=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("AquariumShared"):WaitForChild("AquariumCatalog"))else require("../aquarium/AquariumCatalog")
local DEFAULT_KEYS=BindingCatalog.BindingDefaults
local VALID_KEY=BindingCatalog.AllowedBindingKeys
local KEY_COMMAND={CaptureToggle="CaptureKey",CaptureCancel="CaptureCancel",GadgetLeft="GadgetBegin",GadgetRight="GadgetBegin",Sonar="SonarKey"}
local MOTION_ACTION={Forward={"Surge",1},Reverse={"Surge",-1},StrafeLeft={"Strafe",-1},StrafeRight={"Strafe",1},Rise={"Heave",1},Dive={"Heave",-1},RollLeft={"Roll",-1},RollRight={"Roll",1}}
-- Real physical edge identity, deliberately independent of capture phase.
-- A grab button held across the authoritative skill transition is not a
-- fresh skill press, even if Roblox reports a duplicate InputBegan.
local function primarySource(input)
	if input.UserInputType==Enum.UserInputType.MouseButton1 then return "Mouse1"end
	if tostring(input.UserInputType):match("Gamepad%d+$")then
		if input.KeyCode==Enum.KeyCode.ButtonA then return "PadA"end
		if input.KeyCode==Enum.KeyCode.ButtonR2 then return "PadR2"end
	end
	return nil
end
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
	self.Gui=opts.GuiService;self.TouchControlsOwned=false;self.PreviousTouchControls=nil
	self.StateChanged=opts.StateChanged;self.ResultChanged=opts.ResultChanged
	self.PrimaryAction=opts.PrimaryAction;self.CaptureAction=opts.CaptureAction;self.ReleaseAction=opts.ReleaseAction;self.AimDelta=opts.AimDelta;self.Settings=opts.Settings or {}
	self.MapAction=opts.MapAction;self.MapModalOpen=opts.MapModalOpen;self.MapHeld={};self.RuntimeCurrent=opts.RuntimeCurrent
	self.PrimaryHeld={};self.CommandHeld={};self.StreamedKeys={};self.StreamBlocked=false;self.ActiveRoot=nil;self.PadNeedsNeutral=false
	self.Camera=Camera.new({World=self.World,Player=self.Player,Settings=self.Settings,
		SoftFocusProvider=opts.SoftFocusProvider,SoftFocusEnabledProvider=function()return self:_active()==true end})
	self.Connection={};self.Sources={};self.State=nil;self.Sequence=0;self.RequestId=0
	self.Enabled=true;self.Focused=true;self.Context="Flight";self.Started=false
	self.Accumulator=0;self.ReleaseLatch=false;self.LastReleased=nil;self.Model=nil;self.Root=nil
	self.MouseMode=nil;self.MousePrevious=nil;self.MouseDelta=Vector2.zero;self.CaptureTarget=nil
	self.Bindings={};self.KeyActions={};self.GamepadPreset="Standard";self.Touches={};self.PinchDistance=nil
	self:setControlBindings(DEFAULT_KEYS,"Standard")
	return self
end
function Client:getState()return self.State end
local function matchesCarrier(model,folder,s)
	return model~=nil and model.Parent==folder and model:IsA("Model")
		and model:GetAttribute("TT_V12VehicleId")==s.VehicleId
		and model:GetAttribute("TT_V12OwnerUserId")==s.OwnerUserId
		and model:GetAttribute("TT_V12Generation")==s.Generation
		and model:GetAttribute("TT_V12FrameId")==s.FrameId
end
-- Positive AND ambiguous/absent identity lookups are cached until folder
-- membership, any carrier identity or the authoritative selection changes.
-- A late twin must invalidate a warm hit just as it would a cold lookup.
local ID_ATTRS={"TT_V12VehicleId","TT_V12OwnerUserId","TT_V12Generation","TT_V12FrameId"}
function Client:_watchFleet(folder)
	if self.CarrierFolder==folder then return end
	for _,connection in ipairs(self.FleetConnections or {})do connection:Disconnect()end
	for _,group in pairs(self.CarrierConnections or {})do
		for _,connection in ipairs(group)do connection:Disconnect()end
	end
	self.CarrierFolder=folder;self.FleetConnections={};self.CarrierConnections={}
	self.CarrierLookup=nil;self.Model=nil;self.Root=nil
	-- Native folders have both events. Non-event transports never cache.
	self.ObservableFleet=folder~=nil and folder.ChildAdded~=nil and folder.ChildRemoved~=nil
	if not self.ObservableFleet then return end
	local function dirty()if self.CarrierFolder==folder then self.CarrierLookup=nil end end
	local function watch(model)
		if self.CarrierFolder~=folder or model.Parent~=folder or not model:IsA("Model")or self.CarrierConnections[model]then return end
		dirty()
		local group={}
		self.CarrierConnections[model]=group
		if not model.GetAttributeChangedSignal then self.ObservableFleet=false;return end
		for _,key in ipairs(ID_ATTRS)do
			group[#group+1]=model:GetAttributeChangedSignal(key):Connect(dirty)
		end
	end
	self.FleetConnections[1]=folder.ChildAdded:Connect(watch)
	self.FleetConnections[2]=folder.ChildRemoved:Connect(function(model)
		if self.CarrierFolder~=folder then return end
		local group=self.CarrierConnections[model]
		if group then
			dirty()
			for _,connection in ipairs(group)do connection:Disconnect()end
			self.CarrierConnections[model]=nil
		end
	end)
	for _,model in ipairs(folder:GetChildren())do watch(model)end
end
function Client:getModel()
	local s=self.State
	if not s or (self.RuntimeCurrent and not self.RuntimeCurrent())then self:_watchFleet(nil);return nil end
	local folder=self.World:FindFirstChild("V12Submarines")
	if folder and folder.Parent~=self.World then folder=nil end
	self:_watchFleet(folder)
	if not folder then return nil end
	local cached=self.CarrierLookup
	if not cached or cached.VehicleId~=s.VehicleId or cached.OwnerUserId~=s.OwnerUserId
		or cached.Generation~=s.Generation or cached.FrameId~=s.FrameId
		or (cached.Match and not matchesCarrier(cached.Match,folder,s))then
		local match=nil
		for _,model in ipairs(folder:GetChildren())do
			if matchesCarrier(model,folder,s)then
				if match then match=nil;break end
				match=model
			end
		end
		cached={VehicleId=s.VehicleId,OwnerUserId=s.OwnerUserId,Generation=s.Generation,FrameId=s.FrameId,Match=match}
		if self.ObservableFleet then self.CarrierLookup=cached end
	end
	local match=cached.Match
	local root=match and match:FindFirstChild("SubRoot")
	if root and root.Parent==match and root:IsA("BasePart")then self.Model=match;self.Root=root;return match,root end
	self.Model=nil;self.Root=nil
	return nil
end
function Client:getReadyRoot()
	if self.Player.GameplayPaused==true or self.StreamBlocked then return nil end
	local _,root=self:getModel()
	if self.ActiveRoot and self.State and ACTIVE[self.State.Phase]and root~=self.ActiveRoot then return nil end
	return root
end
function Client:hasActiveCarrier()
	local s=self.State
	return self.Started and s~=nil and ACTIVE[s.Phase]==true and self:getReadyRoot()~=nil
end
function Client:_latchStreamKeys()
	for _,name in pairs(self.Bindings)do
		local ok,down=pcall(function()return self.Input:IsKeyDown(Enum.KeyCode[name])end)
		if ok then self.StreamedKeys[name]=if down then true else nil end
	end
	self:_latchPrimaryKeys();self:_latchCommandKeys()
end
function Client:_refreshCarrier()
	local s=self.State
	if not s or not ACTIVE[s.Phase]then
		self.ActiveRoot=nil;self.StreamBlocked=false;self.PadNeedsNeutral=false;return false
	end
	local _,root=self:getModel()
	if self.Player.GameplayPaused==true or not root or (self.ActiveRoot and self.ActiveRoot~=root)then
		if not self.StreamBlocked then
			self.StreamBlocked=true;self.PadNeedsNeutral=true;self.Accumulator=0
			if self.ReleaseLatch and self.ReleaseAction then pcall(self.ReleaseAction)end
			self:_clear(true);self:_suppressSoftFocus();self:_latchStreamKeys()
		end
		self.ActiveRoot=nil
		return false
	end
	if self.StreamBlocked then
		self:_latchStreamKeys() -- a key pressed during the gap is not a fresh gesture
		self.StreamBlocked=false
	end
	self.ActiveRoot=root
	return true
end
function Client:_active()
	return self:hasActiveCarrier() and self.Enabled and self.Focused
		and self.Context~="InteractionModal"and self.World:GetAttribute("StormMenuActive")~=true
		and self.Input:GetFocusedTextBox()==nil
end
-- Roblox's default thumbstick/jump are for the standing avatar, never
-- the occupied carrier. Acquire only the local custom-controls interval;
-- a title, docked avatar, or unrelated later owner retains its preference.
function Client:_restoreTouchControls()
	if not self.TouchControlsOwned then return end
	self.TouchControlsOwned=false
	local previous=self.PreviousTouchControls;self.PreviousTouchControls=nil
	pcall(function()
		if self.Gui.TouchControlsEnabled==false and type(previous)=="boolean"then self.Gui.TouchControlsEnabled=previous end
	end)
end
function Client:_syncTouchControls()
	local state=self.State
	local occupied=self.Started and self.Input.TouchEnabled==true and state and OCCUPIED[state.Phase]==true
		and self.World:GetAttribute("StormMenuActive")~=true and (not self.RuntimeCurrent or self.RuntimeCurrent())
	if not occupied then self:_restoreTouchControls();return end
	if self.TouchControlsOwned or not self.Gui then return end
	local ok,previous=pcall(function()return self.Gui.TouchControlsEnabled end)
	if not ok or type(previous)~="boolean"then return end
	local acquired=pcall(function()self.Gui.TouchControlsEnabled=false end)
	if acquired then self.TouchControlsOwned=true;self.PreviousTouchControls=previous end
end
function Client:_suppressSoftFocus()
	if type(self.Camera.SuppressSoftFocus)=="function"then self.Camera:SuppressSoftFocus()end
end
function Client:_challengeActive()
	local state,view=self.State,self.CapturePresentation
	return state~=nil and state.Phase=="Capture" and view~=nil and view.SessionId==state.ExpeditionId and view.Phase=="CHALLENGE"
end
function Client:_latchPrimaryKeys()
	-- InputEnded can be swallowed by OS focus loss. Poll only the actual
	-- current devices on re-entry so a held grab cannot become a skill hold.
	local ok,down=pcall(function()return self.Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)end)
	if ok then self.PrimaryHeld.Mouse1=if down then true else nil end
	local okPad,items=pcall(function()return self.Input:GetGamepadState(Enum.UserInputType.Gamepad1)end)
	if okPad and type(items)=="table"then
		self.PrimaryHeld.PadA=nil;self.PrimaryHeld.PadR2=nil
		for _,item in ipairs(items)do
			local source=primarySource(item)
			if source and source~="Mouse1" and (item.UserInputState==Enum.UserInputState.Begin or item.UserInputState==Enum.UserInputState.Change and (typeof(item.Position)=="Vector3" and item.Position.Z>.12 or item.KeyCode==Enum.KeyCode.ButtonA))then self.PrimaryHeld[source]=true end
		end
	end
end
function Client:setHeldAxis(axis,value,source)
	if not AXIS[axis]or type(source or "Touch")~="string"or # (source or "Touch")>32 then return false end
	source=source or "Touch"
	local by=self.Sources[axis]or {};self.Sources[axis]=by
	if not self:_active()or not finite(value)or math.abs(value)<.001 then by[source]=nil;return true end
	if (axis=="Yaw"or axis=="Pitch")and math.abs(value)>.12 then self:_suppressSoftFocus()end
	if source:sub(1,6)=="Touch:"and(axis=="Yaw"or axis=="Pitch")then value*=self:_sensitivity()end
	by[source]=math.clamp(value,if axis=="Brake"then 0 else -1,1);return true
end
function Client:_restoreMouse()
	if self.MouseMode~=nil and self.MousePrevious~=nil then
		pcall(function()self.Input.MouseBehavior=self.MousePrevious end)
	end
	self.MouseMode=nil;self.MousePrevious=nil;self.MouseDelta=Vector2.zero
end
function Client:_clear(release,remapping)
	-- Polling a held stick after a modal closes or focus returns must not
	-- resume thrust. Require the same neutral sample as streaming recovery.
	if release and not remapping and self.Input.GamepadEnabled then self.PadNeedsNeutral=true end
	self.Sources={};self.MouseDelta=Vector2.zero;self.Touches={};self.PinchDistance=nil;self:_restoreMouse()
	local s=self.State
	if release and s and ACTIVE[s.Phase]and not self.ReleaseLatch then
		if self.ReleaseAction then pcall(self.ReleaseAction)end
		self.ReleaseLatch=true;self.LastReleased=s.InputEpoch
		self.Remotes.SubRelease:FireServer(s.Generation,s.InputEpoch)
	end
end
function Client:setInputEnabled(enabled)
	enabled=enabled==true
	if self.Enabled==enabled then return end
	self.Enabled=enabled
	if not enabled then self:_suppressSoftFocus();self:_clear(true)end
end
function Client:setContext(context)
	if context~="Flight"and context~="Capture"and context~="InteractionModal"then return false end
	if context~=self.Context then self.Context=context;if context=="InteractionModal"then self:_suppressSoftFocus()end;self:_clear(true)end
	return true
end
function Client:setCaptureTarget(targetPosition)self.CaptureTarget=targetPosition end
function Client:setCapturePresentation(view)self.CapturePresentation=view end
function Client:_holdActive()
 local state,view=self.State,self.CapturePresentation
 local hold=view and view.Hold
 if not state or state.Phase~="Capture" or not view or view.SessionId~=state.ExpeditionId or type(hold)~="table"or not finite(hold.EndsAt)or not(hold.ExpectedSide==-1 or hold.ExpectedSide==1)then return false end
 return hold.EndsAt>self.World:GetServerTimeNow()
end
function Client:orbitBy(yaw,pitch)if finite(yaw)and finite(pitch)then self.Camera:orbitBy(yaw*self:_sensitivity(),pitch*self:_sensitivity())end end
function Client:zoomBy(delta)if finite(delta)then self.Camera:zoomBy(delta)end end
function Client:invoke(action,value)
	local s=self.State
	if not s or type(action)~="string"then return false end
	if action=="Board"and(s.CanBoard~=true or not self:getReadyRoot())then return false end
	if (action=="UseAbility"or action=="ReLevel"or action=="SearchLight")and not self:hasActiveCarrier()then return false end
	if action=="Dock"and s.CanDock~=true then return false end
	if action=="UseAbility"and self:_challengeActive()then return false end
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
		if old==nil or state.Generation~=old.Generation then self.RequestId=0;self.Model=nil;self.Root=nil;self.ActiveRoot=nil end
		if self.Context~="InteractionModal"then self.Context=if state.Phase=="Capture"then "Capture"else "Flight"end
	end
	self:_refreshCarrier();self:_syncTouchControls()
	if not ACTIVE[state.Phase]and state.Phase~="Docking"and state.Phase~="Crash"then self.Camera:release()end
	if self.StateChanged then pcall(self.StateChanged,state)end
end
-- Explicit local PC remapping uses only the validated confirmed owner
-- profile map. Network payload still contains normalized axes, never keys.
function Client:setControlBindings(map,preset)
	if type(map)~="table"or(preset~="Standard"and preset~="Southpaw")then return false end
	local keys,clean={},{}
	for action in pairs(DEFAULT_KEYS)do
		local key=map[action]
		if type(key)~="string"or not VALID_KEY[key]or keys[key]then return false end
		keys[key]=action;clean[action]=key
	end
	for k in pairs(map)do if DEFAULT_KEYS[k]==nil then return false end end
	local changed=self.GamepadPreset~=preset
	for action,key in pairs(clean)do if self.Bindings[action]~=key then changed=true end end
	if not changed then return true end
	self.Bindings=clean;self.KeyActions=keys;self.GamepadPreset=preset
	-- A saved remap may arrive while its new key is physically held for
	-- the binding dialog. Wait for release before the first map toggle.
	self:_latchMappedKey();self:_latchCommandKeys()
	self:_clear(true,true);return true
end
function Client:_latchMappedKey()
	local name=self.Bindings.Map
	if name then local ok,down=pcall(function()return self.Input:IsKeyDown(Enum.KeyCode[name])end);if ok and down then self.MapHeld[name]=true end end
end
function Client:_latchCommandKeys()
	-- A physically held key across focus loss, remap or streaming recovery
	-- cannot become a fresh discrete action under a new semantic binding.
	for name in pairs(self.CommandHeld)do
		local ok,down=pcall(function()return self.Input:IsKeyDown(Enum.KeyCode[name])end)
		if ok and not down then self.CommandHeld[name]=nil end
	end
	for action in pairs(KEY_COMMAND)do
		local name=self.Bindings[action]
		if name and not self.CommandHeld[name]then
			local ok,down=pcall(function()return self.Input:IsKeyDown(Enum.KeyCode[name])end)
			if ok and down then self.CommandHeld[name]={}end
		end
	end
end
function Client:isBindingAction(action)return DEFAULT_KEYS[action]~=nil end
function Client:isBindingKey(key)return VALID_KEY[key]==true end
function Client:_motionKey(k)
	local logical=self.KeyActions[k.Name];local spec=MOTION_ACTION[logical]
	return if spec then spec[1]else nil,if spec then spec[2]else nil,logical
end
function Client:_sensitivity()
	return math.clamp(if finite(self.Settings.Sensitivity)then self.Settings.Sensitivity else 1,.25,2)
end
function Client:_mouseStart(mode)
	if self.MouseMode~=nil then return end
	self.MousePrevious=self.Input.MouseBehavior;self.MouseMode=mode;self:_suppressSoftFocus()
	pcall(function()self.Input.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition end)
end
function Client:_began(input,processed)
	local kind=input.UserInputType;local k=input.KeyCode
	if not k then return end
	local primary=primarySource(input)
	if primary then
		if self.PrimaryHeld[primary]then return end
		self.PrimaryHeld[primary]=true -- even a GUI-processed press must release
	end
	local axis,value,logical=self:_motionKey(k)
	if kind==Enum.UserInputType.Keyboard and (self.StreamedKeys[k.Name]or self.StreamBlocked)then self.StreamedKeys[k.Name]=true;return end
	if kind==Enum.UserInputType.Keyboard and (self.CommandHeld[k.Name]or KEY_COMMAND[logical])then
		if self.CommandHeld[k.Name]then return end
		local edge={};self.CommandHeld[k.Name]=edge
		if processed or not self:_active()or not self.CaptureAction then return end
		local command=KEY_COMMAND[logical]
		if command=="GadgetBegin"then
			edge.Slot=if logical=="GadgetLeft"then 1 else 2
			edge.Source="Key:Gadget:"..k.Name
			self.CaptureAction(command,{Slot=edge.Slot,Source=edge.Source})
		else self.CaptureAction(command)end
		return
	end
	-- The sole keyboard map route uses the confirmed symbolic binding.
	-- Latch across UI open/close callbacks: _clear() neutralizes flight, but
	-- must not turn a held key into a second open/close until InputEnded.
	if kind==Enum.UserInputType.Keyboard and(logical=="Map"or self.MapHeld[k.Name])then
		if self.MapHeld[k.Name]then return end
		self.MapHeld[k.Name]=true
		if processed or not self.Started or not self.Focused or self.World:GetAttribute("StormMenuActive")==true or self.Input:GetFocusedTextBox()then return end
		local s=self.State
		if not s or s.CrashRecoveryPending==true or not(ACTIVE[s.Phase]or s.Phase=="Docked")then return end
		local ownModal=self.Context=="InteractionModal"and self.MapModalOpen and self.MapModalOpen()==true
		if (self.Enabled and self.Context~="InteractionModal"or ownModal)and self.MapAction then self.MapAction()end
		return
	end
	if processed or not self.Enabled or not self.Focused or self.Context=="InteractionModal"or self.World:GetAttribute("StormMenuActive")==true or self.Input:GetFocusedTextBox()then return end
	if kind==Enum.UserInputType.Touch then
		if not self:_active()then return end
		local count=0;for _ in pairs(self.Touches)do count+=1 end
		if count>=2 then return end
		local p=Vector2.new(input.Position.X,input.Position.Y)
		self.Touches[input]={Start=p,Last=p,Moved=false,At=os.clock()}
		if count==1 then
			for touch,row in pairs(self.Touches)do if touch~=input then self.PinchDistance=(p-row.Last).Magnitude;row.Moved=true end end
			self.Touches[input].Moved=true
		end
		return
	end
	if (logical=="Menu"or k==Enum.KeyCode.ButtonSelect)and self.CaptureAction then self.CaptureAction("Menu");return end
	if not self:_active()then
		if self.State and self.State.Phase=="Docked"and (logical=="Ability"or k==Enum.KeyCode.ButtonA)and self.PrimaryAction then self.PrimaryAction()end
		return
	end
	if axis then self:setHeldAxis(axis,value,"Key_"..k.Name);return end
	if logical=="ReLevel"then self:invoke("ReLevel");return end
	if logical=="SearchLight"then self:invoke("SearchLight",self.State.SearchLightBright~=true);return end
	if k==Enum.KeyCode.ButtonY then if self.CaptureAction then self.CaptureAction("Toggle")end;return end
	if k==Enum.KeyCode.DPadUp then if self.CaptureAction then self.CaptureAction("Sonar")end;return end
	if logical=="Ability"or k==Enum.KeyCode.DPadDown then
		if self.State.CanDock and self.Context~="Capture"and self.PrimaryAction and self.PrimaryAction()then return end
		if self.CaptureAction then self.CaptureAction("Ability")end;return
	end
	if k==Enum.KeyCode.One or k==Enum.KeyCode.Two or k==Enum.KeyCode.DPadLeft or k==Enum.KeyCode.DPadRight
		or(self.Context=="Capture"and not self:_challengeActive()and not self:_holdActive()and(k==Enum.KeyCode.ButtonL1 or k==Enum.KeyCode.ButtonR1))then
		if self.CaptureAction then self.CaptureAction(if k==Enum.KeyCode.One or k==Enum.KeyCode.DPadLeft or k==Enum.KeyCode.ButtonL1 then "Slot1"else "Slot2")end
		return
	end
	if k==Enum.KeyCode.ButtonX then if self.CaptureAction then self.CaptureAction("SelectCenter")end;return end
	if kind==Enum.UserInputType.MouseButton3 then self:_mouseStart("Orbit");return end
	if kind==Enum.UserInputType.MouseButton2 then
		if self.CaptureAction and self.CaptureAction("EaseBegin","Mouse2")then return end
		if self.Input:IsKeyDown(Enum.KeyCode.LeftAlt)then self:_mouseStart("Orbit")else self:_mouseStart("Steer")end
		return
	end
	if self.CaptureAction then
		if kind==Enum.UserInputType.MouseButton1 then self.CaptureAction(if self.Context=="Capture"then "PrimaryBegin"else "SelectPointer","Mouse1")
		elseif k==Enum.KeyCode.ButtonA then self.CaptureAction("PrimaryBegin","PadA")
		elseif self.Context=="Capture"and k==Enum.KeyCode.ButtonR2 then self.CaptureAction("PrimaryBegin","PadR2")
		elseif self.Context=="Capture"and k==Enum.KeyCode.ButtonL2 then self.CaptureAction("EaseBegin","PadL2")end
	end
end
function Client:_ended(input)
	local primary=primarySource(input)
	if primary then self.PrimaryHeld[primary]=nil end
	if input.UserInputType==Enum.UserInputType.Keyboard then
		local name=input.KeyCode.Name;self.StreamedKeys[name]=nil
		local edge=self.CommandHeld[name];self.CommandHeld[name]=nil
		if edge then
			if edge.Slot and self.CaptureAction then self.CaptureAction("GadgetEnd",{Slot=edge.Slot,Source=edge.Source})end
			return
		end
	end
	if input.UserInputType==Enum.UserInputType.Keyboard and self.MapHeld[input.KeyCode.Name]then self.MapHeld[input.KeyCode.Name]=nil;return end
	local touch=self.Touches[input]
	if touch then
		self.Touches[input]=nil;self.PinchDistance=nil
		if not touch.Moved and os.clock()-touch.At<.5 and self:_active()and self.Context=="Flight"and self.CaptureAction then
			self.CaptureAction("SelectTouch",Vector2.new(input.Position.X,input.Position.Y))
		end
		return
	end
	if input.UserInputType==Enum.UserInputType.Touch then return end
	local axis=self:_motionKey(input.KeyCode)
	if axis then self:setHeldAxis(axis,0,"Key_"..input.KeyCode.Name)end
	local kind=input.UserInputType;local k=input.KeyCode
	if self.CaptureAction then
		if kind==Enum.UserInputType.MouseButton1 then self.CaptureAction("PrimaryEnd","Mouse1")
		elseif kind==Enum.UserInputType.MouseButton2 then self.CaptureAction("EaseEnd","Mouse2")
		elseif k==Enum.KeyCode.ButtonA then self.CaptureAction("PrimaryEnd","PadA")
		elseif k==Enum.KeyCode.ButtonR2 then self.CaptureAction("PrimaryEnd","PadR2")
		elseif k==Enum.KeyCode.ButtonL2 then self.CaptureAction("EaseEnd","PadL2")end
	end
	if kind==Enum.UserInputType.MouseButton2 or kind==Enum.UserInputType.MouseButton3 then self:_restoreMouse()end
end
function Client:_changed(input,processed)
	if not self:_active()then return end
	local touch=self.Touches[input]
	if touch then
		local p=Vector2.new(input.Position.X,input.Position.Y)
		local d=p-touch.Last;touch.Last=p
		if (p-touch.Start).Magnitude>8 then touch.Moved=true end
		local other=nil;for i,row in pairs(self.Touches)do if i~=input then other=row;break end end
		if other then
			local span=(p-other.Last).Magnitude
			if self.PinchDistance and span>5 then self:zoomBy((self.PinchDistance-span)*.045)end
			self.PinchDistance=span;touch.Moved=true;other.Moved=true
		elseif touch.Moved then self:orbitBy(-d.X*.006,-d.Y*.006)end
		return
	end
	if input.UserInputType==Enum.UserInputType.MouseMovement then
		local d=Vector2.new(input.Delta.X,input.Delta.Y)
		local sensitivity=self:_sensitivity()
		if self.MouseMode=="Steer"then self.MouseDelta+=d*sensitivity
		elseif self.MouseMode=="Orbit"then self.Camera:orbitBy(-d.X*.006*sensitivity,-d.Y*.006*sensitivity)
		elseif not processed and self.Context=="Capture"and not self:_challengeActive()and self.AimDelta then self.AimDelta(d.X*.004*sensitivity,-d.Y*.004*sensitivity,0)end
	elseif input.UserInputType==Enum.UserInputType.MouseWheel and not processed then
		if self.Context=="Capture"and self.CapturePresentation and self.CapturePresentation.Phase=="AIM"
			and (self.Input:IsKeyDown(Enum.KeyCode.LeftAlt)or self.Input:IsKeyDown(Enum.KeyCode.RightAlt))and self.AimDelta then
			self.AimDelta(0,0,math.clamp(input.Position.Z*.65,-1,1))
		else self.Camera:zoomBy(-input.Position.Z*2.2)end
	end
end
function Client:_gamepad(dt)
	local ok,items=pcall(function()return self.Input:GetGamepadState(Enum.UserInputType.Gamepad1)end)
	local pad={}
	if ok then for _,i in ipairs(items)do pad[i.KeyCode]=i end end
	local function pos(k)local q=pad[k];return if q then q.Position else Vector3.zero end
	local function down(k)local q=pad[k];return q~=nil and(q.UserInputState==Enum.UserInputState.Begin or q.UserInputState==Enum.UserInputState.Change)end
	local l,r=pos(Enum.KeyCode.Thumbstick1),pos(Enum.KeyCode.Thumbstick2)
	if self.PadNeedsNeutral then
		if not ok then return end
		if math.abs(l.X)>.12 or math.abs(l.Y)>.12 or math.abs(r.X)>.12 or math.abs(r.Y)>.12
			or pos(Enum.KeyCode.ButtonR2).Z>.12 or pos(Enum.KeyCode.ButtonL2).Z>.12
			or down(Enum.KeyCode.ButtonR1)or down(Enum.KeyCode.ButtonL1)or down(Enum.KeyCode.ButtonA)then return end
		self.PadNeedsNeutral=false
		return
	end
	local southpaw=self.GamepadPreset=="Southpaw";if southpaw then l,r=r,l end
	self:setHeldAxis("Strafe",shape(l.X),"Pad");self:setHeldAxis("Surge",shape(l.Y),"Pad")
	local orbit=down(if southpaw then Enum.KeyCode.ButtonR3 else Enum.KeyCode.ButtonL3)
	if orbit then
		self.Camera:orbitBy(-shape(r.X)*dt*1.8*self:_sensitivity(),shape(r.Y)*dt*1.6*self:_sensitivity())
		self:setHeldAxis("Yaw",0,"Pad");self:setHeldAxis("Pitch",0,"Pad")
	elseif self.Context=="Capture"and not self:_challengeActive()and not down(if southpaw then Enum.KeyCode.ButtonL3 else Enum.KeyCode.ButtonR3)then
		self:setHeldAxis("Yaw",0,"Pad");self:setHeldAxis("Pitch",0,"Pad")
		if self.AimDelta then
			local reach=self.CapturePresentation and self.CapturePresentation.Phase=="AIM"and pos(Enum.KeyCode.ButtonL2).Z>.5
			self.AimDelta(shape(r.X)*dt*1.5,if reach then 0 else shape(r.Y)*dt*1.5,if reach then shape(r.Y)*dt*2.4 else 0)
		end
	else self:setHeldAxis("Yaw",shape(r.X)*self:_sensitivity(),"Pad");self:setHeldAxis("Pitch",shape(r.Y)*self:_sensitivity(),"Pad")end
	if self.Context=="Capture"then
		self:setHeldAxis("Heave",0,"Pad");self:setHeldAxis("Roll",if self:_holdActive()or self:_challengeActive()then (if down(Enum.KeyCode.ButtonR1)then 1 else 0)-(if down(Enum.KeyCode.ButtonL1)then 1 else 0)else 0,"Pad")
	else
		self:setHeldAxis("Heave",math.clamp(pos(Enum.KeyCode.ButtonR2).Z-pos(Enum.KeyCode.ButtonL2).Z,-1,1),"Pad")
		self:setHeldAxis("Roll",(if down(Enum.KeyCode.ButtonR1)then 1 else 0)-(if down(Enum.KeyCode.ButtonL1)then 1 else 0),"Pad")
	end
end
function Client:_send(dt)
	self:_syncTouchControls()
	-- The missing-root transition already neutralized exactly once.
	-- Do not reallocate empty touch/axis tables on every paused frame.
	if not self:_refreshCarrier()then return end
	if not self:_active()then
		if not self.ReleaseLatch or next(self.Sources)or next(self.Touches)or self.MouseMode then self:_clear(true)end
		return
	end
	self.ReleaseLatch=false
	if self.Input.GamepadEnabled then self:_gamepad(dt)else for _,axis in ipairs(AXES)do self:setHeldAxis(axis,0,"Pad")end end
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
	if self.Started then return end;self.Started=true;self:_latchPrimaryKeys();self:_latchCommandKeys()
	local function add(signal,fn)self.Connection[#self.Connection+1]=signal:Connect(fn)end
	add(self.Remotes.SubState.OnClientEvent,function(state)self:_acceptState(state)end)
	add(self.Remotes.SubResult.OnClientEvent,function(r)
		if type(r)=="table"and self.State and r.Generation==self.State.Generation
			and r.WorldSessionId==self.State.WorldSessionId and self.ResultChanged then self.ResultChanged(r)end
	end)
	add(self.Input.InputBegan,function(i,p)self:_began(i,p)end)
	add(self.Input.InputEnded,function(i)self:_ended(i)end)
	add(self.Input.InputChanged,function(i,p)self:_changed(i,p)end)
	add(self.Input.WindowFocusReleased,function()self.Focused=false;self.MapHeld={};self:_suppressSoftFocus();self:_clear(true)end)
	add(self.Input.WindowFocused,function()
		self.Focused=true;self.MapHeld={};self:_clear(false)
		-- Focus loss can swallow InputEnded. Suppress an already-held map
		-- key on re-entry, without blocking the next deliberate press.
		self:_latchMappedKey();self:_latchPrimaryKeys();self:_latchCommandKeys()
	end)
	add(self.Input.TextBoxFocused,function()self:_suppressSoftFocus();self:_clear(true)end)
	add(self.Player.CharacterRemoving,function()self:_clear(true);self.Camera:release()end)
	add(self.Run.Heartbeat,function(dt)self:_send(dt)end)
	self.RenderName="TT_V12SubmarineCamera_"..tostring(self.Player.UserId)
	self.Run:BindToRenderStep(self.RenderName,Enum.RenderPriority.Camera.Value+1,function(dt)
		local s=self.State;local root=self:getReadyRoot()
		local frame=s and Config.getFrame(s.FrameId)
		if frame then self.Camera:update(dt,s,root,frame,self.CaptureTarget,self.CapturePresentation)else self.Camera:release()end
	end)
end
function Client:destroy()
	if not self.Started then self:_watchFleet(nil);return end
	self:_clear(true);self.MapHeld={};self.CommandHeld={};self.Started=false;self:_restoreTouchControls()
	for _,c in ipairs(self.Connection)do c:Disconnect()end;self.Connection={}
	if self.RenderName then self.Run:UnbindFromRenderStep(self.RenderName)end
	self:_watchFleet(nil);self.Camera:destroy()
end
return Client
