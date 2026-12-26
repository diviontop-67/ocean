--!nonstrict
-- Actual V1.2 presentation/input adapter. Bootstrap supplies admitted-session,
-- world-context and remote/controller actions. Never duplicated network listeners.
local Players=game:GetService('Players');local UIS=game:GetService('UserInputService');local Run=game:GetService('RunService');local Gui=game:GetService('GuiService');local Http=game:GetService('HttpService');local Tween=game:GetService('TweenService')
local L=require(script.Parent.OverhaulUILayout);local U=require(script.Parent.OverhaulUIModel);local T=require(script.Parent.OverhaulUITheme);local Views=require(script.Parent.OverhaulUIViews);local P=T.Colors
local C={};C.__index=C
local function inputMode()local input=UIS:GetLastInputType();if input==Enum.UserInputType.Touch then return 'Touch' elseif tostring(input):find('Gamepad') then return 'Gamepad' elseif UIS.TouchEnabled and not UIS.KeyboardEnabled and not UIS.GamepadEnabled then return 'Touch' end;return 'Keyboard'end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<1e12 end
local function pretty(s)return type(s)=='string' and (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' ')) or '—'end
local reasons={SavePending='Saving your progress…',ProfileBusy='Previous request still settling',OwnerInteractionRequired='Move to the correct station in your aquarium',DockRequired='Return to your dock',PodsFull='Pods full · Return home',ContainmentFull='Containment full',CertificationRequired='Different water certification required',NotInRange='Move nearer to the creature',TargetLocked='Select a visible creature',Guarded='Lower the creature’s guard first',NotStunned='Wait for the exposed window',Miss='Line up your capture and try again',UnloadFirst='Dock and unload your pods',InsufficientCoins='Not enough Coins',ConfirmRareSale='Confirm the specimen sale',PreviewOnly='This room opens in a later expansion',TankOccupied='That tank is occupied',TankLocked='Unlock this tank’s room',IncompatibleWater='This specimen needs different water',ProfileUnavailable='Collection currently unavailable',StalePlot='Your plot changed. Reopen the panel.'}
local function reason(x)return reasons[x] or pretty(x)end
local function show(o,v)if o then o.Visible=v==true end end
local function rectText(parent,text,size,x,y,w,h,opts)local l=T.label(parent,text,size,opts);l.Position=UDim2.fromOffset(x,y);l.Size=UDim2.new(1,-x-w,0,h);return l end
function C.new(o)
 assert(type(o)=='table' and type(o.Actions)=='table' and type(o.Catalog)=='table','V12 UI requires injected actions and shared AquariumCatalog')
 local self=setmetatable({},C);self.Player=o.Player or Players.LocalPlayer;self.World=o.World or workspace;self.UserId=if type(o.OwnerUserId)=="number" then o.OwnerUserId else self.Player.UserId;self.Actions=o.Actions;self.Catalog=o.Catalog;self.Frames=o.Frames or {};self.Settings=o.Settings or {};self.Model=U.new(self.UserId);self.Widgets={};self.Buttons={};self.Connections={};self.Held={};self.Joysticks={};self.SeenResults={};self.Input=inputMode();self.Live=false;return self
end
function C:now()return self.World:GetServerTimeNow()end
function C:_connect(sig,fn)local c=sig:Connect(fn);table.insert(self.Connections,c);return c end
function C:_button(name,text,style,icon,fn,parent)
 local b=T.button(parent or self.Root,name,text,style,icon,fn);self.Buttons[name]=b;self.Widgets[name]=b.Object;return b
end
function C:_panel(name,style)
 local f=T.panel(self.Root,name,style);self.Widgets[name]=f;return f
end
function C:_setButton(name,text,enabled,kind)local b=self.Buttons[name];if b then b:set(text,enabled,kind)end end
function C:invoke(action,value)if type(self.Actions.invoke)=='function' then return self.Actions.invoke(action,value)end end
function C:_capture(action,extra)if type(self.Actions.capture)=='function' then return self.Actions.capture(action,extra or {})end end
function C:visit(id)if id~=nil and type(self.Actions.visit)=='function' then self.Actions.visit(id);self:open(nil)end end
function C:notify(title,body,kind)
 if not self.Live then return end;self.Notice={Title=title,Body=body or '',Kind=kind,Until=self:now()+4.5};self:_render()
 if not self.Settings.ReducedMotion and self.Player:GetAttribute('TT_ReducedMotion')~=true then
  local node=if self.Model.Panel then self.ModalFeedback else self.Widgets.Notice
  if node then local scale=node:FindFirstChildOfClass('UIScale') or T.make('UIScale',node,{Scale=1});scale.Scale=.94;Tween:Create(scale,TweenInfo.new(.23,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{Scale=1}):Play()end
 end
end
function C:setSession(id)
 if self.Model:setSession(id) then self:_releaseAll();self.SeenResults={};self.SaleConfirm=nil;self.DecorSocket=nil;self.Notice=nil;self.FrameChosen=false;self.LastCapturePhase=nil;self:open(nil);self:_render()end
end
function C:applyVehicle(v)
 if self.Model:vehicle(v) then self:_render();return true end;return false
end
function C:applyCapture(v)
 if not self.Model:capture(v) then return false end
 local result=v.Result
 if v.Phase=='RESULT' and type(result)=='table' and result.Outcome=='Secured' and type(result.ReceiptId)=='string' and not self.SeenResults[result.ReceiptId] then
  self.SeenResults[result.ReceiptId]=true;local d=self.Catalog.Species[result.SpeciesId];self:notify(if result.Quality=='Perfect' then 'PERFECT CAPTURE!' else 'SPECIMEN SECURED', (d and d.Name or 'Specimen')..' · '..tostring(result.SizeClass)..(result.Count and result.Count>1 and ' ×'..result.Count or '')..' · In your pod','success')
 elseif v.Phase=='MISSED' and self.LastCapturePhase~='MISSED' then self:notify('Try that capture again',reason(v.Reason),'info')end
 self.LastCapturePhase=v.Phase;self:_render();return true
end
function C:applyProfile(p)
 if not self.Model:profile(p) then return false end
 if not self.FrameChosen then self.Model.SelectedFrame=p.ActiveFrame or U.FrameOrder[1];self.FrameChosen=true end
 self:_render();if self.Model.Panel then self:refreshModal()end;return true
end
function C:applyPublicPlots(rows)local ok=self.Model:plotList(rows);if ok then self:_render();if self.Model.Panel=='Plots' then self:refreshModal()end end;return ok end
function C:setViewedPlot(dto)
 local mode=self.Model:mode();if not self.Model:viewPlot(dto) then return false end;local nextMode=self.Model:mode()
 if mode~=nextMode then self:open(nil)end;self:_render();return true
end
function C:setContext(c)
 self.Model:setContext(c);self:_render()
end
function C:applyOwnerReceipt(ack)
 local pending=self.Model.Pending;if not self.Model:receipt(ack) then return false end
 local result=ack.Result;self.SaleConfirm=nil
 if ack.Ok==true then
  local action=pending.Action;local label=({CollectIncome='TREASURY COLLECTED',BuyRoom='NEW AQUARIUM WING!',Exhibit='EXHIBIT OPEN!',Sell='SPECIMEN SOLD',BuyFrame='FRAME UNLOCKED!',LevelFrame='FRAME LEVEL UP!',PromoteFrame='RANK PROMOTED!',ClaimQuest='REWARD CLAIMED!',BuyDecoration='DECORATION PLACED',Feature='FEATURED SPECIMEN UPDATED'})[action] or 'CHANGE CONFIRMED'
  local text=if type(result)=='table' and finite(result.CoinsAwarded) and result.CoinsAwarded>0 then '+'..U.coins(result.CoinsAwarded)..' Coins' elseif type(result)=='table' and finite(result.CoinsSpent) and result.CoinsSpent>0 then U.coins(result.CoinsSpent)..' Coins spent' else 'Saved to your collection'
  self:notify(label,text,'success')
 else self:notify(if self.Model.Pending then 'SAVING IN PROGRESS' else 'Could not complete that',reason(ack.Reason),'info')end
 self:_render();self:refreshModal();return true
end
function C:owner(action,payload)
 if type(self.Actions.owner)~='function' then return end
 local cmd=self.Model:beginOwner(action,payload,Http:GenerateGUID(false));if not cmd then return end
 self.PendingAt=self:now();self:refreshModal();self:_render();self.Actions.owner(cmd)
end
function C:retryOwner()local cmd=self.Model:retryOwner();if cmd and type(self.Actions.owner)=='function' and self:now()-(self.PendingAt or 0)>=1.5 then self.PendingAt=self:now();self.Actions.owner(cmd);self:_render()end end
function C:applyWeapons(dto)
 local v=self.Model.Vehicle;if type(dto)~='table' or not v or (dto.Generation and dto.Generation~=v.Generation) or (dto.WorldSessionId and dto.WorldSessionId~=self.Model.SessionId) then return false end
 if self.Model.Weapon and finite(dto.Revision) and finite(self.Model.Weapon.Revision) and dto.Revision<self.Model.Weapon.Revision then return false end
 self.Model.Weapon=dto;self:_render();return true
end
function C:_primary()
 local a=self.Model:primary(self:now());if not a.Enabled then return false end
 if a.Action and a.Action:sub(1,6)=='Panel:' then self:open(a.Action:sub(7))
 elseif a.Action=='VisitHome' or a.Action=='PlotHome' then local p=self.Model.Private;if p then self:visit(p.PlotId)end
 elseif a.Action and a.Action:sub(1,6)=='Owner:' then self:owner(a.Action:sub(7),{})
 elseif a.Action and a.Action:sub(1,8)=='Capture:' then self:_capture(a.Action:sub(9),{TargetId=a.TargetId})
 elseif a.Action=='Weapon:Fire' and type(self.Actions.weapon)=='function' then self.Actions.weapon('Fire',{TargetId=a.TargetId})
 elseif a.Action then self:invoke(a.Action)end
 return true
end
function C:primaryAction()return self:_primary()end
function C:contextAction()local a=self.Model:primary(self:now());if a.Enabled and (a.Action=='Board' or a.Action=='Dock') then return self:_primary()end;return false end
function C:captureToggle()local c=self.Model.Capture;if self.Model.Panel or not c then return false end;if c.Phase=='AIM' then return self:_capture('Cancel',{}) end;if c.Phase=='IDLE' and self.Model.Selection and self.Model.Selection.CanEnter then return self:_capture('Enter',{TargetId=self.Model.Selection.Target.Id})end;return false end
function C:_setAxis(axis,value,source)if type(self.Actions.setHeldAxis)=='function' then self.Actions.setHeldAxis(axis,value,source)end end
function C:_releaseAll()
 for name,j in pairs(self.Joysticks)do if j.Input then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end
 for name,h in pairs(self.Held)do if h.Input then h.Input=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end
end
function C:_context()
 local mode=self.Model:mode();local ctx=if self.Model.Panel then 'InteractionModal' elseif mode=='Capture' or mode=='Boss' then 'Capture' else 'Flight'
 if ctx~=self.LastContext or mode~=self.LastMode then self:_releaseAll();self.LastContext=ctx;self.LastMode=mode;if type(self.Actions.setContext)=='function' then self.Actions.setContext(ctx)end end
 local enabled=self.Model.Panel==nil;if enabled~=self.LastInputEnabled then self.LastInputEnabled=enabled;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(enabled)end end
end
function C:_heldButton(name,axis,value)
 local b=self.Buttons[name].Object;local h={Axis=axis,Value=value};self.Held[name]=h
 self:_connect(b.InputBegan,function(i)if i.UserInputType~=Enum.UserInputType.Touch or self.Model.Panel or not b.Visible then return end;if h.Input then return end;h.Input=i;self:_setAxis(axis,value,'Touch:'..name)end)
end
function C:_joystick(name,right)
 local b=T.make('Frame',self.Root,{Name=name,Active=true,BackgroundColor3=P.Deep,BackgroundTransparency=.28,BorderSizePixel=0,ZIndex=4});T.round(b,99);T.edge(b,P.Foam,2,.16)
 local ic=T.icon(b,if right then 'Sonar' else 'Sub',P.White);ic.Position=UDim2.fromScale(.29,.29);ic.Size=UDim2.fromScale(.42,.42)
 local knob=T.make('Frame',b,{Name='Thumb',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.48,.48),BackgroundColor3=P.Foam,BackgroundTransparency=.18,BorderSizePixel=0,ZIndex=6});T.round(knob,99);T.edge(knob,P.White,1.5)
 local j={Object=b,Knob=knob,Right=right,Axes=if right then {'Yaw','Pitch'} else {'Strafe','Surge'},X=0,Y=0};self.Joysticks[name]=j;self.Widgets[name]=b
 local function update(i)
  local center=b.AbsolutePosition+b.AbsoluteSize*.5;local d=Vector2.new(i.Position.X-center.X,i.Position.Y-center.Y)/math.max(1,b.AbsoluteSize.X*.38);if d.Magnitude>1 then d=d.Unit end
  j.X=if math.abs(d.X)<.10 then 0 else d.X;j.Y=if math.abs(d.Y)<.10 then 0 else -d.Y;knob.Position=UDim2.fromScale(.5+d.X*.32,.5+d.Y*.32)
  local capture=j.Right and (self.LastContext=='Capture');if not capture then self:_setAxis(j.Axes[1],j.X,'Touch:'..name);self:_setAxis(j.Axes[2],j.Y,'Touch:'..name)end
 end
 self:_connect(b.InputBegan,function(i)if i.UserInputType==Enum.UserInputType.Touch and not j.Input and b.Visible and not self.Model.Panel then j.Input=i;update(i)end end)
 self:_connect(UIS.InputChanged,function(i)if j.Input==i then update(i)end end)
end
function C:_create()
 local pg=self.Player:WaitForChild('PlayerGui');local old=pg:FindFirstChild('TempestTideV12UI');if old then old:Destroy()end
 self.Screen=T.make('ScreenGui',pg,{Name='TempestTideV12UI',IgnoreGuiInset=true,DisplayOrder=28,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Global})
 self.Root=T.make('Frame',self.Screen,{Name='HUD',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),Active=false})
 local objective=self:_button('Objective','OBJECTIVES','paper','Quest',function()self:open('Quests')end);objective.Text.TextSize=12
 local w=self:_panel('Wallet');local ic=T.icon(w,'Coin',P.GoldDark);ic.Position=UDim2.fromOffset(6,8);ic.Size=UDim2.fromOffset(28,28);self.WalletText=T.label(w,'—',17,{Bold=true,Color=P.Green});self.WalletText.Position=UDim2.fromOffset(36,3);self.WalletText.Size=UDim2.new(1,-40,1,-6)
 self:_button('Index','INDEX','paper','Index',function()self:open('Index')end);self:_button('More','','paper','More',function()self:open('More')end)
 local region=self:_panel('Region','dark');self.RegionText=T.label(region,'THE HARBOR',16,{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center});self.RegionText.Size=UDim2.new(1,-12,1,-4);self.RegionText.Position=UDim2.fromOffset(6,2)
 local target=self:_panel('Target');self.TargetName=rectText(target,'',17,12,3,12,24,{Bold=true});self.TargetNote=rectText(target,'',12,12,26,12,18,{Color=P.Muted})
 self.Guard=T.bar(target,'Guard',P.Teal,7);self.Guard.Object.Position=UDim2.new(0,12,1,-14);self.Guard.Object.Size=UDim2.new(.63,-14,0,7);self.Stagger=T.bar(target,'Stagger',P.Gold,7);self.Stagger.Object.Position=UDim2.new(.63,3,1,-14);self.Stagger.Object.Size=UDim2.new(.37,-15,0,7)
 local n=self:_panel('Notice');self.NoticeTitle=rectText(n,'',16,12,5,12,22,{Bold=true});self.NoticeBody=rectText(n,'',13,12,26,12,28,{Color=P.Muted,Wrap=true})
 local p=self:_panel('Status','dark');self.HullLabel=rectText(p,'Hull',12,12,4,12,16,{Bold=true,Color=P.White});self.Hull=T.bar(p,'HullBar',P.Mint,9);self.Hull.Object.Position=UDim2.fromOffset(12,22);self.Hull.Object.Size=UDim2.new(1,-24,0,9);self.ShieldLabel=rectText(p,'Shield',12,12,32,12,16,{Bold=true,Color=P.White});self.Shield=T.bar(p,'ShieldBar',P.Cyan,8);self.Shield.Object.Position=UDim2.fromOffset(12,49);self.Shield.Object.Size=UDim2.new(1,-24,0,8)
 local pod=self:_panel('Pods');self.PodText=T.label(pod,'',12,{Bold=true,X=Enum.TextXAlignment.Center});self.PodText.Position=UDim2.fromOffset(4,0);self.PodText.Size=UDim2.new(1,-8,1,0)
 self:_button('Primary','SCAN','primary',nil,function()self:_primary()end);self:_button('Secondary','CANCEL','paper','Close',function()if self.LastContext=='Capture' then self:_capture('Cancel',{})else self:invoke('ReLevel')end end)
 self:_button('Sonar','SCAN','paper','Sonar',function()self:_capture('Sonar',{})end);self:_button('Ability','ABILITY','paper','Ability',function()if type(self.Actions.useAbility)=='function' then self.Actions.useAbility()end end)
 for i=1,2 do self:_button('Weapon'..i,'SLOT '..i,'paper','Weapon'..i,function()if type(self.Actions.weapon)=='function' then self.Actions.weapon('Select',{Slot=i})end end)end
 self:_button('Rise','RISE','dark','Up');self:_button('Dive','DIVE','dark','Down');self:_button('RollLeft','ROLL','dark','RollLeft');self:_button('RollRight','ROLL','dark','RollRight')
 self:_heldButton('Rise','Heave',1);self:_heldButton('Dive','Heave',-1);self:_heldButton('RollLeft','Roll',-1);self:_heldButton('RollRight','Roll',1);self:_joystick('LeftStick',false);self:_joystick('RightStick',true)
 local hint=self:_panel('LeftHint','dark');self.HintText=T.label(hint,'',11,{Wrap=true,Color=P.White,X=Enum.TextXAlignment.Center});self.HintText.Size=UDim2.new(1,-14,1,-6);self.HintText.Position=UDim2.fromOffset(7,3)
 for _,pair in ipairs({{'Build','BUILD','Build'},{'Animals','ANIMALS','Fish'},{'Supplies','SUPPLIES','Supplies'},{'Manage','MANAGE','Manage'}})do local name=pair[1];self:_button(name,pair[2],'paper',pair[3],function()self:open(name)end)end
 self:_button('PlotDirectory','HARBOR','paper','Home',function()self:open('Plots')end);self:_button('Quickbar','HANGAR','paper','Hangar',function()self:open('Hangar')end)
 local visitor=self:_panel('Visitor');self.VisitorText=T.label(visitor,'',15,{Bold=true,Wrap=true});self.VisitorText.Position=UDim2.fromOffset(12,4);self.VisitorText.Size=UDim2.new(1,-24,1,-8)
 self:_button('VisitBack','VIEW EXHIBITS','paper','Fish',function()self:open('Visit')end)
 -- A center aim mark indicates capture context only. Exact 3D aim volume
 -- and target ray are drawn by the real capture controller.
 local aim=T.make('Frame',self.Root,{Name='Reticle',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=3});self.Widgets.Reticle=aim
 for i=0,3 do local pivot=T.make('Frame',aim,{BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Rotation=i*90,ZIndex=3});local mark=T.make('Frame',pivot,{BackgroundColor3=P.White,BorderSizePixel=0,Position=UDim2.fromScale(.4,.03),Size=UDim2.fromScale(.2,.035),ZIndex=4});T.round(mark,3);T.edge(mark,P.Deep,1,.2)end
 local dot=T.make('Frame',aim,{BackgroundColor3=P.Foam,BorderSizePixel=0,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(5,5),ZIndex=4});T.round(dot,99)
 self.ModalLayer=T.make('Frame',self.Screen,{Name='InteractionModal',Visible=false,Active=true,BackgroundColor3=P.Shadow,BackgroundTransparency=.38,Size=UDim2.fromScale(1,1),BorderSizePixel=0,ZIndex=10});self.Modal=T.panel(self.ModalLayer,'Dialog','solid');self.Modal.ZIndex=11
 self.ModalTitle=T.label(self.Modal,'',23,{Bold=true,Z=13});self.ModalFeedback=T.panel(self.Modal,'ActualReceipt');self.ModalFeedback.ZIndex=14;self.ModalFeedback.Visible=false;self.ModalFeedbackTitle=rectText(self.ModalFeedback,'',15,12,3,12,22,{Bold=true,Z=16});self.ModalFeedbackBody=rectText(self.ModalFeedback,'',12,12,24,12,24,{Color=P.Muted,Wrap=true,Z=16});self.Close=T.button(self.Modal,'Back','×','paper',nil,function()self:open(nil)end);self.Close.Object.ZIndex=14;self.Close.Text.ZIndex=15;self.Close.Text.TextSize=28
end
function C:_layout()
 if not self.Root then return end;local camera=self.World.CurrentCamera;local size=camera and camera.ViewportSize or self.Root.AbsoluteSize
 local a,b=Gui:GetGuiInset();local inset={Left=a.X,Top=a.Y,Right=b.X,Bottom=b.Y};local mode=self.Model:mode();local m=L.layout(size.X,size.Y,inset,self.Input,mode)
 self.Layout=m;self.ModalLayout=L.modal(size.X,size.Y,inset,self.Model.Panel);for key,w in pairs(self.Widgets)do local r=m[key] or (m.Tabs and m.Tabs[key]);if r then T.place(w,r)end end
 -- Wider buttons have horizontal pictograms and typography; compact controls
 -- retain a stacked, thumb-size icon/short-label arrangement.
 for key,b in pairs(self.Buttons)do local r=m[key] or (m.Tabs and m.Tabs[key]);if r and b.Icon then
  if key=='More' then b.Icon.Position=UDim2.new(.5,-12,.5,-12);b.Text.Visible=false
  elseif r.W>=106 and r.H<=52 then b.Icon.Position=UDim2.new(0,12,.5,-12);b.Text.Position=UDim2.fromOffset(42,2);b.Text.Size=UDim2.new(1,-48,1,-4);b.Text.TextSize=13;b.Text.TextXAlignment=Enum.TextXAlignment.Left
  else b.Icon.Position=UDim2.new(.5,-12,0,5);b.Text.Position=UDim2.new(0,4,0,24);b.Text.Size=UDim2.new(1,-8,1,-26);b.Text.TextSize=11;b.Text.TextXAlignment=Enum.TextXAlignment.Center end
 end end
 T.place(self.Modal,self.ModalLayout.Panel);T.place(self.ModalTitle,self.ModalLayout.Title);T.place(self.Close.Object,self.ModalLayout.Close)
end
function C:_objective()
 local p=self.Model.Private;local v=self.Model.Vehicle;local c=self.Model.Capture;local mode=self.Model:mode()
 if not p then return 'CONNECTING' end
 if mode=='Capture' or mode=='Boss' then return 'LINE UP CAPTURE' end
 if (p.PodCount or 0)>0 or (c and (c.PodCount or 0)>0) then return if v and v.Phase=='Docked' then 'UNLOAD PODS' else 'BRING IT HOME' end
 local specimens=U.specimens(p);for _,d in ipairs(specimens)do if d.Location=='Stored' then return 'DISPLAY A FISH'end end
 if U.indexCount(p)==0 then return if mode=='Dock' then 'BOARD YOUR SUB' else 'FIND A FISH' end
 if mode=='Aquarium' and p.Aquarium and (p.Aquarium.UnclaimedCoins or 0)>0 then return 'COLLECT INCOME' end
 if mode=='Aquarium' and p.Aquarium then local a=p.Aquarium;local r=self.Catalog.Rooms.ReefWing;if r and not a.Rooms.ReefWing then return 'UNLOCK REEF WING' end end
 return 'QUESTS'
end
function C:_render()
 if not self.Live or not self.Root then return end
 local mode=self.Model:mode();local was=self.LastMode;self:_context();if self.Layout==nil or was~=mode then self:_layout()end
 local m=self.Layout;local v=self.Model.Vehicle;local c=self.Model.Capture;local p=self.Model.Private;local target=U.target(c,self:now(),self.Model.Selection and self.Model.Selection.Target);local a=self.Model:primary(self:now());local flight=mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss';local cap=mode=='Capture' or mode=='Boss';local modal=self.Model.Panel~=nil
 for key,w in pairs(self.Widgets)do show(w,false)end
 self.Root.Visible=not modal;self.ModalLayer.Visible=modal
 for _,key in ipairs({'Objective','Wallet','Index','More','Region','Primary'})do show(self.Widgets[key],true)end
 local obj=self:_objective();if m.Compact and m.Objective.W<132 then obj=({["BRING IT HOME"]="RETURN",["DISPLAY A FISH"]="EXHIBIT",["COLLECT INCOME"]="COLLECT",["UNLOCK REEF WING"]="UPGRADE",["LINE UP CAPTURE"]="CAPTURE",["BOARD YOUR SUB"]="BOARD",["FIND A FISH"]="EXPLORE"})[obj] or obj end;self:_setButton('Objective',obj,p~=nil);self.WalletText.Text=U.coins(p and p.Coins);local idx=U.indexCount(p);self:_setButton('Index',if idx then tostring(idx)..' INDEX' else 'INDEX',p~=nil)
 self.RegionText.Text=if flight and v then (pretty(v.RegionId)..'  •  '..tostring(v.WaterType or 'Unknown')..(finite(v.DepthMeters) and ('  •  '..math.floor(v.DepthMeters+.5)..'m') or '')) elseif mode=='Aquarium' then 'MY AQUARIUM' elseif mode=='Visit' then 'VISITOR MODE' else 'THE HARBOR'
 local canPrimary=a.Enabled and ((a.Action~='Capture:Sonar' and not (a.Action and a.Action:sub(1,8)=='Capture:')) or type(self.Actions.capture)=='function');self:_setButton('Primary',a.Label,canPrimary,if a.Action=='Owner:CollectIncome' then 'gold' else 'primary')
 local notice=self.Notice and self.Notice.Until>self:now() and self.Notice or nil
 if notice then self.NoticeTitle.Text=notice.Title;self.NoticeTitle.TextColor3=if notice.Kind=='success' then P.Green else P.Ink;self.NoticeBody.Text=notice.Body;show(self.Widgets.Notice,true)elseif target and flight then show(self.Widgets.Target,true);self.TargetName.Text=target.Name..' · '..target.Rarity;self.TargetName.TextColor3=T.Rarity[target.Rarity] or P.Ink;self.TargetNote.Text=if target.Exposed then string.format('EXPOSED  %.1fs',target.StunSeconds) elseif target.Telegraph then 'INCOMING · MOVE CLEAR' elseif cap then 'Aim into the capture volume' else 'Selected specimen';self.Guard:set(target.GuardRatio,P.Teal);self.Stagger:set(target.StaggerRatio,P.Gold)end
 if flight and v then
  show(self.Widgets.Status,true);show(self.Widgets.Pods,true);local hull=U.safeNumber(v.Hull,0,0,100000);local hmax=U.safeNumber(v.HullMax,0,0,100000);local shield=U.safeNumber(v.Shield,0,0,100000);local smax=U.safeNumber(v.ShieldMax,0,0,100000);local ratio=if hmax>0 then hull/hmax else 0
  self.HullLabel.Text=if hmax>0 then ('HULL  '..math.floor(hull)..' / '..math.floor(hmax)) else 'HULL  —';self.Hull:set(ratio,if ratio<.3 then P.Coral else P.Mint);self.ShieldLabel.Text=if smax>0 then ('SHIELD  '..math.floor(shield)..' / '..math.floor(smax)) else 'SHIELD  —';self.Shield:set(if smax>0 then shield/smax else 0,P.Cyan)
  local podCount=c and c.PodCount or p and p.PodCount;local podMax=c and c.PodCapacity or p and p.PodCapacity;self.PodText.Text=if finite(podCount) and finite(podMax) then ('PODS  '..podCount..' / '..podMax) else 'PODS  —';self.PodText.TextColor3=if finite(podCount) and finite(podMax) and podCount>=podMax then P.CoralDark else P.Ink
  if cap then show(self.Widgets.Secondary,true);self:_setButton('Secondary','CANCEL',true);show(self.Widgets.Reticle,true)
  else show(self.Widgets.Secondary,true);self:_setButton('Secondary','LEVEL',true)end
  if type(self.Actions.capture)=='function' and not cap and a.Action~='Capture:Sonar' then show(self.Widgets.Sonar,true);self:_setButton('Sonar','SCAN',c and finite(c.SonarReadyAt) and self:now()>=c.SonarReadyAt)end
  local weapon=self.Model.Weapon;if not cap and weapon and type(weapon.Slots)=='table' and type(self.Actions.weapon)=='function' then for i=1,2 do local slot=weapon.Slots[i];if slot then show(self.Widgets['Weapon'..i],true);self:_setButton('Weapon'..i,slot.Name or ('SLOT '..i),slot.Ready==true,if weapon.SelectedSlot==i then 'primary' else 'paper')end end end
  if type(self.Actions.useAbility)=='function' and v.AbilityReady==true then show(self.Widgets.Ability,true);self:_setButton('Ability','ABILITY',true)end
  if m.Touch then for _,k in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do show(self.Widgets[k],true)end
  else show(self.Widgets.LeftHint,m.LeftHint~=nil);self.HintText.Text=if cap then 'AIM • GRAB • CANCEL' elseif self.Input=='Gamepad' then 'Sticks move/look · triggers depth · shoulders roll' else 'WASD MOVE   •   SPACE/CTRL DEPTH   •   Q/E ROLL' end
  if a.Reason and not notice and not target and a.Action~='Capture:Sonar' then self.NoticeTitle.Text=a.Label;self.NoticeTitle.TextColor3=P.Ink;self.NoticeBody.Text=reason(a.Reason);show(self.Widgets.Notice,true)end
 else
  if mode=='Aquarium' then for _,k in ipairs({'Build','Animals','Supplies','Manage'})do show(self.Widgets[k],true)end;show(self.Widgets.Quickbar,true);show(self.Widgets.PlotDirectory,not m.Compact);local aq=p and p.Aquarium;self.VisitorText.Text=aq and (tostring(aq.Name or 'My aquarium')..'\nLevel '..tostring(aq.Level or '—')..' · '..tostring(aq.VisitorsPerMin or '—')..' visitors/min') or 'MY AQUARIUM';show(self.Widgets.Visitor,not notice)
  elseif mode=='Visit' then local d=self.Model.ViewedPlot;self.VisitorText.Text=(d and d.Name or 'Aquarium')..'\nRead-only visit';show(self.Widgets.Visitor,not notice);show(self.Widgets.VisitBack,true);show(self.Widgets.PlotDirectory,not m.Compact)
  else show(self.Widgets.Quickbar,true);show(self.Widgets.PlotDirectory,not m.Compact)end
 end
end
function C:open(kind)
 if kind=='More' or kind=='Visit' then self.Model.Panel=kind elseif not self.Model:open(kind) then return false end
 if kind=='Visit' and self.Model:mode()~='Visit' then self.Model.Panel=nil end
 if kind=='Plots' and type(self.Actions.requestPlots)=='function' then self.Actions.requestPlots()end
 self:_context();self:_render();self:refreshModal();return true
end
function C:refreshModal()
 if not self.Live or not self.Modal then return end
 local kind=self.Model.Panel;if not kind then self.ModalLayer.Visible=false;self.ModalFeedback.Visible=false;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer) then Gui.SelectedObject=nil end;return end
 self:_layout();self.ModalLayer.Visible=true;local title=({Index='Discovery index',Quests='Expedition log',Plots='Harbor directory',Build='Build aquarium',Animals='Specimen collection',Supplies='Supplies',Manage='Aquarium management',Hangar='Submarine hangar',Status='Submarine status',Settings='Controls & comfort',Visit='Aquarium visit',More='Quick access'})[kind] or kind
 self.ModalTitle.Text=title;local prior=self.Body and self.Body.CanvasPosition or Vector2.new();local gamepad=self.Input=='Gamepad';local selected=Gui.SelectedObject;local selectedName=selected and selected:IsDescendantOf(self.ModalLayer) and selected.Name or nil
 if self.Body then self.Body:Destroy()end
 if self.Wide then self.Wide:Destroy();self.Wide=nil end
 local bodyRect=self.ModalLayout.Body;local notice=self.Notice and self.Notice.Until>self:now() and self.Notice or nil
 self.ModalFeedback.Visible=notice~=nil;self.HadModalNotice=notice~=nil
 if notice then
  T.place(self.ModalFeedback,{X=bodyRect.X,Y=bodyRect.Y,W=bodyRect.W,H=50});self.ModalFeedbackTitle.Text=notice.Title;self.ModalFeedbackTitle.TextColor3=if notice.Kind=='success' then P.Green else P.Ink;self.ModalFeedbackBody.Text=notice.Body
  bodyRect={X=bodyRect.X,Y=bodyRect.Y+56,W=bodyRect.W,H=math.max(64,bodyRect.H-56)}
 end
 self.Body=T.scroller(self.Modal,'Content',bodyRect);self.Body.ZIndex=12
 if self.Model.Pending then local box=T.panel(self.Body,'PendingTransaction');box.Size=UDim2.new(1,-2,0,98);box.LayoutOrder=-100;local l=T.label(box,'Waiting for confirmation',18,{Bold=true});l.Position=UDim2.fromOffset(12,4);l.Size=UDim2.new(1,-24,0,34);local b=T.button(box,'Retry','RETRY SAME REQUEST','gold',nil,function()self:retryOwner()end);b.Object.Position=UDim2.fromOffset(12,44);b.Object.Size=UDim2.new(1,-24,0,44)end
 if kind=='More' then
  for _,k in ipairs({'Status','Hangar','Plots','Index','Quests','Settings'})do local o=T.button(self.Body,k,pretty(k),'paper',nil,function()self:open(k)end);o.Object.Size=UDim2.new(1,-2,0,52);o.Object.LayoutOrder=#self.Body:GetChildren()end
 else Views.render(self,self.Body,kind,self.ModalLayout)end
 -- Render native GUI descendants above the modal backplate, preserving relative layers.
 for _,d in ipairs(self.Body:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=12 end end
 self.Body.CanvasPosition=prior
 if gamepad then local nextSel=selectedName and self.Body:FindFirstChild(selectedName,true);if nextSel and nextSel:IsA('GuiButton') and nextSel.Selectable then Gui.SelectedObject=nextSel else Gui.SelectedObject=self.Close.Object end end
end
function C:start()
 if self.Live then return end;self.Live=true;self:_create();self.FrameChosen=false;self:_layout();self:_render()
 self:_connect(UIS.LastInputTypeChanged,function()local n=inputMode();if n~=self.Input then self:_releaseAll();self.Input=n;self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end end)
 self:_connect(UIS.InputEnded,function(i)for name,j in pairs(self.Joysticks)do if j.Input==i then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end;for name,h in pairs(self.Held)do if h.Input==i then h.Input=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end end)
 self:_connect(UIS.WindowFocusReleased,function()self:_releaseAll()end)
 self:_connect(UIS.InputBegan,function(i,handled)if handled then return end;if self.Model.Panel and (i.KeyCode==Enum.KeyCode.Escape or i.KeyCode==Enum.KeyCode.ButtonB) then self:open(nil)end end)
 self:_connect(self.Root:GetPropertyChangedSignal('AbsoluteSize'),function()self:_releaseAll();self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end)
 local elapsed=0;self:_connect(Run.RenderStepped,function(dt)
  if not self.Live then return end
  if self.LastContext=='Capture' and self.Input=='Touch' and not self.Model.Panel and type(self.Actions.aimDelta)=='function' then local j=self.Joysticks.RightStick;if j and j.Input then self.Actions.aimDelta(j.X*math.min(dt,.05)*3,j.Y*math.min(dt,.05)*3,0)end end
  elapsed+=dt;if elapsed>=.18 then elapsed=0;self:_render();if self.Model.Panel and self.HadModalNotice and (not self.Notice or self.Notice.Until<=self:now()) then self:refreshModal()end end
 end)
end
function C:destroy()
 if not self.Live then return end;self.Live=false;self:_releaseAll();if type(self.Actions.setContext)=='function' then self.Actions.setContext('Flight')end;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(true)end
 for _,c in ipairs(self.Connections)do c:Disconnect()end;table.clear(self.Connections);if self.Screen then self.Screen:Destroy();self.Screen=nil end;self.Root=nil
end
return C
