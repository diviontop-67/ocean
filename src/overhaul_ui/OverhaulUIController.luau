--!nonstrict
-- Actual V1.2 presentation/input adapter. Bootstrap supplies admitted-session,
-- world-context and remote/controller actions. Never duplicated network listeners.
local Players=game:GetService('Players');local UIS=game:GetService('UserInputService');local Run=game:GetService('RunService');local Gui=game:GetService('GuiService');local Http=game:GetService('HttpService')
local Dialogue=require(script.Parent.HarborDialogue)
local L=require(script.Parent.OverhaulUILayout);local U=require(script.Parent.OverhaulUIModel);local T=require(script.Parent.OverhaulUITheme);local Views=require(script.Parent.OverhaulUIViews);local MapView=require(script.Parent.OverhaulUIMapView);local MapRules=require(script.Parent.OverhaulUIMapRules);local Mini=require(script.Parent.OverhaulUIMiniMapView);local Hud=require(script.Parent.OverhaulUIHudComponents);local DockRules=require(script.Parent.OverhaulDockReceiptRules);local DockCard=require(script.Parent.OverhaulDockReceiptView);local P=T.Colors
local Journal=require(script.Parent.OverhaulUIJournalRules);local JournalViews=require(script.Parent.OverhaulUIJournalViews);local CollectionRules=require(script.Parent.OverhaulUICollectionViewRules)
local C={};C.__index=C
local function inputMode()local ok,pref=pcall(function()return UIS.PreferredInput end);if ok and pref then local name=tostring(pref);if name:find('Touch') then return 'Touch' elseif name:find('Gamepad') then return 'Gamepad' elseif name:find('Keyboard') then return 'Keyboard' end end;local input=UIS:GetLastInputType();if input==Enum.UserInputType.Touch then return 'Touch' elseif tostring(input):find('Gamepad') then return 'Gamepad' elseif UIS.TouchEnabled and not UIS.KeyboardEnabled and not UIS.GamepadEnabled then return 'Touch' end;return 'Keyboard'end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<=1e12 end
local function pretty(s)return type(s)=='string' and (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' ')) or '—'end
local reasons={EquippedVisualUnavailable="Fixed equipment is not ready. Please wait for your submarine to finish loading.",SubmarineUnavailable="Your submarine is loading.",FrameUnavailable="Your selected submarine is loading.",AdmissionUnavailable="Connecting to your submarine.",DockBusy="Your dock transaction is still settling.",RecipeLocked='Bank this fish species first.',CaptureBusy='Finish the current capture first.',LureUnavailable='Bait is unavailable here.',LureCooldown='Wait for the bait to recharge.',LureCooling='Bait is cooling down.',LureActive='Bait is already deployed.',LureHabitat='Move to the matching fish habitat.',LureObstructed='Find clear open water.',LureBusy='Wait a moment and try again.',DimLightRequired='Dim the light and slow down.',StaleVehicle='Return to your active submarine.',InvalidHabitat='Move to a suitable habitat.',OwnerNotReady='Your collection is still loading.',MoneyBenefitUnavailable='Coin bonus verification is unavailable',MerchantUnavailable="Merchant is not ready yet",RateLimited="Please try again",CrashSettlementPending="Waiting for the cargo record",CrashRecoveryRequired="Resolve your cargo first",NoCrashRecovery="Waiting for the recovery record",StaleCrashRecovery="Refreshing your cargo decision",SequenceMismatch="Refreshing your collection",StaleSequence="Refreshing your collection",CaptureWindowExpired="The fish got away",SkillFailed='The fish got away',TimeExpired='The fish got away',CargoWeightFull="Cargo weight full · Return home",CargoOverLimit="Unload your cargo",CaptureCooldown="Choose another fish",FishFled="Choose another fish",WindowClosing="Time is nearly up",MissedVolume="Line up the capture volume",InterruptedByAttack="Move clear of the attack",ReadAttackOrExpose="Dodge, then capture during recovery",OutsideReach="Approach the target",Obstructed="Move around the obstacle",EnergyOverCapacity="That loadout exceeds Energy capacity",GearProficiencyRequired="Earn more gear mastery",GearAlreadyEquipped="Remove the item from its other slot first",DepthRatingExceeded="Depth rating reached",SavePending='Saving your progress…',ProfileBusy='Previous request still settling',OwnerInteractionRequired='Move to the correct station in your aquarium',DockRequired='Return to your dock',PodsFull='Pods full · Return home',ContainmentFull='Containment full',CertificationRequired='Different water certification required',NotInRange='Move nearer to the creature',TargetLocked='Select a visible creature',Guarded='Lower the creature’s guard first',NotStunned='Wait for the exposed window',Miss='Line up your capture and try again',UnloadFirst='Dock and unload your pods',InsufficientCoins='Not enough Coins',ConfirmRareSale='Confirm the specimen sale',PreviewOnly='This room opens in a later expansion',TankOccupied='That tank is occupied',TankLocked='Unlock this tank’s room',IncompatibleWater='This specimen needs different water',ProfileUnavailable='Collection currently unavailable',StalePlot='Your plot changed. Reopen the panel.'}
local function reason(x)return reasons[x] or pretty(x)end
local function show(o,v)if o then local visible=v==true;if o.Visible~=visible then o.Visible=visible end end end
local hudTextContour=Color3.fromRGB(12,43,68)
local function softHudText(label)if label then if label.TextStrokeColor3~=hudTextContour then label.TextStrokeColor3=hudTextContour end;if label.TextStrokeTransparency~=.55 then label.TextStrokeTransparency=.55 end end end
local function softHudButton(rec)local original=rec.set;function rec:set(...)original(self,...);softHudText(self.Text)end;softHudText(rec.Text)end
local function rectText(parent,text,size,x,y,w,h,opts)local l=T.label(parent,text,size,opts);l.Position=UDim2.fromOffset(x,y);l.Size=UDim2.new(1,-x-w,0,h);return l end
function C.new(o)
 assert(type(o)=='table' and type(o.Actions)=='table' and type(o.Catalog)=='table','V12 UI requires injected actions and shared AquariumCatalog')
 local self=setmetatable({},C);self.Player=o.Player or Players.LocalPlayer;self.World=o.World or workspace;self.WorldConfig=o.WorldConfig;local bounds=self.WorldConfig and MapRules.Bounds(self.WorldConfig);self.MapAspect=bounds and bounds.W/bounds.H or nil;self.UserId=if type(o.OwnerUserId)=="number" then o.OwnerUserId else self.Player.UserId;self.Actions=o.Actions;self.Templates=o.Templates;self.AllowLocalHudRasterQA=o.AllowLocalHudRasterQA==true;self.Catalog=o.Catalog;self.Frames=o.Frames or {};self.Abilities=o.Abilities or {};self.Settings=o.Settings or {};self.Model=U.new(self.UserId);self.DockReceipts=DockRules.new();self.Model.Catalog=self.Catalog;self.Widgets={};self.Buttons={};self.Connections={};self.Held={};self.Joysticks={};self.TetherHolds={};self.LastReelAt=0;self.ControlHolds={};self.LastControlAt=0;self.ChallengePointer=setmetatable({},{__mode='k'});self.PrimaryPointerHeld=setmetatable({},{__mode='k'});self.AttackPointerHeld=setmetatable({},{__mode='k'});self.SuppressWeaponUntil={};self.SeenResults={};self.Input=inputMode();self.Live=false;return self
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
-- Local, explicit interaction feedback only. WorldAudio owns accepted
-- gameplay/receipt sounds; never emit from a redraw, replicated snapshot,
-- automatic tutorial/plot/session change, or an unconfirmed purchase.
function C:uiCue(key)
 if not self.Live or (key~='UI.PanelOpen' and key~='UI.PanelClose' and key~='UI.Select') or type(self.Actions.uiCue)~='function' then return false end
 return self.Actions.uiCue(key,if key=='UI.Select' then .48 else .55)
end
function C:invoke(action,value)if self.Model:mode()=='Crash' or self.Model:mode()=='Recovery' then return false end;if type(self.Actions.invoke)=='function' then return self.Actions.invoke(action,value)end;return false end
function C:_capture(action,extra)if (self.Model:mode()=='Crash' or self.Model:mode()=='Recovery') and not (extra and (action=='Control' and extra.Intent=='Release' or action=='ChallengeHold' and extra.Held==false)) then return false end;if type(self.Actions.capture)=='function' then return self.Actions.capture(action,extra or {})end;return false end
function C:visit(id)
 if id==nil or type(self.Actions.visit)~='function'then return false end
 local ok,why=self.Actions.visit(id);if ok==true then self:open(nil,true);return true end
 self:notify(if why=='ReturnToHarbor'then 'Return to harbor'else 'Route unavailable',if why=='ReturnToHarbor'then 'Visit neighbors after docking.'else 'Wait for the harbor marker to load.','info');return false
end
function C:guideCollectionTank(tankId)
 if type(tankId)~='string'or tankId==''then return false end
 local m=self.Model;local p=m.Private;if m.Panel~='Animals'or m:mode()~='Aquarium'or not p or m.Pending or not m.SelectedSpecimen or type(self.Actions.guideStation)~='function'then return false end
 local ctx=CollectionRules.TankContext(p,m.SelectedSpecimen,{OwnerUserId=m.UserId,Generation=p.Generation,PlotId=p.PlotId,Mode=m:mode(),OwnPlot=m.Context.OwnPlot,NearTankId=m.Context.NearTankId,Busy=m.Pending~=nil},self.Catalog)
 if not ctx or ctx.GuideTankId==nil or ctx.GuideTankId~=tankId then return false end
 if self.Actions.guideStation('Tank',tankId)==true then return self:open(nil,true)end
 self:notify('Tank route unavailable','Wait for your aquarium to finish loading.','info');return false
end
local receiptIcons={CollectIncome='Coin',BuyAccreditation='Award',BuyRoom='Build',BuyTank='Build',BuyDecoration='Build',Exhibit='Fish',Sell='Coin',BuyFrame='Sub',LevelFrame='Sub',PromoteFrame='Award',ClaimQuest='Award',ClaimDailyReward='Award',BuyModule='Supplies',EquipModule='Supplies',UpgradeWeapon='Ability',BuyWeapon='Ability',EquipWeapon='Ability'}
local rareTone=Color3.fromRGB(197,170,248)
function C:notify(title,body,kind,visual)
 if not self.Live then return end;visual=visual or {};local now=self:now();local icon=if kind=='success' then visual.Icon or 'Award' else nil;local tone=if icon=='Rare' then rareTone elseif icon=='Coin' or visual.Major then P.Gold else P.Mint
 self.Notice={Title=title,Body=body or '',Kind=kind,Icon=icon,Tone=tone,Major=visual.Major==true,At=now,Until=now+4.5};self:_render()
 if icon then local seal=if self.Model.Panel then self.ModalSeal else self.NoticeSeal;T.pop(seal and seal.Object,'receipt',T.reduced(self.Player,self.Settings))end
end
-- Only actual server-admitted per-plot pass state, and a local platform
-- price quote with matching identity, can create a voluntary paid action.
function C:applyPassState(dto)
 if not self.Model:passState(dto) then return false end
 self:_render();if self.Model.Panel=='Passes' or self.Model.Panel=='More' then self:refreshModal()end;return true
end
function C:applyPassQuote(dto)
 if not self.Model:passQuote(dto) then return false end
 if self.Model.Panel=='Passes' then self:refreshModal()end;return true
end
function C:setPassPending(key,pending)
 if key~='DoubleMoney' then return false end;self.PassPending=if pending==true then key else nil
 if self.Model.Panel=='Passes' then self:refreshModal()end;return true
end
function C:requestPass(key)
 local offer=self.Model:passOffer();if key~='DoubleMoney' or self.Model.Panel~='Passes' or self.PassPending or not offer or not offer.CanPrompt or type(self.Actions.requestPass)~='function' then return false end
 self:setPassPending(key,true);if self.Actions.requestPass(key)~=true then self:setPassPending(key,false);return false end;return true
end
-- Optional bait panel. Selection is local, only explicit Deploy is sent,
-- and a request is never presented as an active lure before the server's
-- matching accepted descriptor. No automatic retries or purchase path.
function C:selectLure(id)
 local state=self.Model:lureState(self:now());if self.Model.Panel~='Bait' or self.LurePending or not state or not state.Unlocked[id] then return false end
 if self.LureSelected~=id then self.LureSelected=id;self.LureError=nil;self:uiCue('UI.Select');self:refreshModal()end;return true
end
function C:deployLure(id)
 local state=self.Model:lureState(self:now());if self.Model.Panel~='Bait' or self.LurePending or self.LureSelected~=id or not state or not self.Model:canDeployLure(id,self:now()) or type(self.Actions.capture)~='function' then return false end
 local pending={SpeciesId=id,SessionId=state.SessionId,Generation=state.Generation,VehicleId=state.VehicleId,PreviousId=state.LastLureId,SinceServerTime=self.Model.Capture.ServerTime,RequestedAt=self:now()};self.LurePending=pending;self.LureError=nil
 local ok,seq=self:_capture('DeployLure',{SpeciesId=id});if ok~=true then if self.LurePending==pending then self.LurePending=nil;self.LureError='Bait unavailable. Try again when ready.' end;self:refreshModal();return false end
 pending.Sequence=if finite(seq) and seq>=1 and seq%1==0 then seq else nil
 if self.Model.Panel=='Bait' then self:refreshModal()end;return true
end
function C:_lureFingerprint()
 local d=self.Model:lureState(self:now());if not d then return 'unavailable' end
 return table.concat({table.concat(d.Recipes,','),tostring(d.Active and d.Active.Id),tostring(d.Active and math.ceil(d.Active.Remaining)),tostring(math.ceil(d.Remaining)),tostring(d.CanDeploy),tostring(self.LurePending~=nil),tostring(self.LureSelected),tostring(self.LureError)},'|')
end
function C:_refreshLurePanel()
 if self.Model.Panel=='Bait' and self.LurePanelKey~=self:_lureFingerprint() then self:refreshModal()end
end
function C:_lureUpdate(snapshot)
 local p=self.LurePending;if not p then if self.LureError then local state=self.Model:lureState(self:now());if state and state.Active then self.LureError=nil end end;return end
 local v=self.Model.Vehicle
 if not v or v.ExpeditionId~=p.SessionId or v.Generation~=p.Generation or v.VehicleId~=p.VehicleId or v.Phase~='Flight' or (snapshot and snapshot.Phase~='IDLE') then self.LurePending=nil;self.LureError=nil;return end
 local state=self.Model:lureState(self:now());local a=state and state.Active
 if a and a.Id~=p.PreviousId and a.SpeciesId==p.SpeciesId and a.StartedAt>=p.SinceServerTime then
  self.LurePending=nil;self.LureError=nil;if self.Model.Panel=='Bait' then self:open(nil)end
  if not self.Model.Panel and self.Model:mode()=='Flight' then self:notify('BAIT DEPLOYED','Nearby matching fish may investigate.','info')end;return
 end
 if snapshot and snapshot.LastRequestError and p.Sequence and snapshot.LastRequestErrorSequence==p.Sequence then
  self.LurePending=nil;self.LureError=reason(snapshot.LastRequestError);return
 end
 if self:now()-p.RequestedAt>=4 then self.LurePending=nil;self.LureError='No confirmation yet. Check bait status.'end
end
function C:resolveMoneyChoice(baseIfUnavailable)
 local c=self.Model.MoneyChoice;if self.Model.Panel~='MoneyChoice' or not self.Model:moneyChoiceValid() or type(baseIfUnavailable)~='boolean' then return false end
 local d=table.clone(c.Payload);d.BaseOnly=if baseIfUnavailable then true else nil
 if not self:owner(c.Action,d) then return false end
 local back=c.Back;self.Model.MoneyChoice=nil;if not self:open(back) then self:open(nil)end;return true
end
function C:_offlineRegister()
 local n=self.Notice;local m=self.Model:mode();local v=self.Model.Vehicle
 if not n or not n.Offline or self:now()>=n.Until or self.Model.Panel or not v or v.Phase~='Docked' or (m~='Dock' and m~='Aquarium') then return false end
 -- This is just an explicit route. The server still requires actual
 -- register proximity and a separate CollectIncome action.
 if type(self.Actions.guideStation)=='function' and self.Actions.guideStation('Register')~=false then self.Notice=nil;self:_render();self:uiCue('UI.Select');return true end
 return false
end
-- Presentation-only feedback follows accepted receipts, never pending requests.
-- The wallet keeps its exact existing rectangle; temporary award amount replaces
-- its income subtitle instead of adding another toast, chip or floating popup.
function C:_updateWalletVisual()
 if not self.Layout or not self.Layout.Wallet or not self.WalletText or (self.Model.Vehicle and (self.Model.Vehicle.Phase=='Flight'or self.Model.Vehicle.Phase=='Capture'))then return end;local p=self.Model.Private;local now=self:now();local coins=p and p.Coins
 if self.WalletMotion and finite(coins) then local d=self.WalletMotion;local t=math.clamp((now-d.At)/.30,0,1);if T.reduced(self.Player,self.Settings) then t=1 end;coins=d.From+(d.To-d.From)*(1-(1-t)^3);if t>=1 then self.WalletMotion=nil end end
 self.WalletText.Text=U.coins(coins);local award=self.WalletReward;if award and now>=award.Until then self.WalletReward=nil;award=nil end
 local income=self.Model:mode()=='Aquarium' and p and p.Aquarium and p.Aquarium.CoinsPerMin;local showRate=self.Layout.Wallet.W>=94 and (award~=nil or finite(income) and income>0)
 show(self.WalletRate,showRate);self.WalletText.Size=UDim2.new(1,-40,if showRate then 0 else 1,if showRate then 24 else -6)
 self.WalletRate.Text=if showRate and award then '+'..U.coins(award.Amount) elseif showRate then '+'..U.coins(income)..'/min' else '';self.WalletRate.TextColor3=if award then P.Gold else P.Mint
 local edge=self.WalletEdge;if edge then local pulse=if award and not T.reduced(self.Player,self.Settings) then 1-math.clamp((now-award.At)/.55,0,1) else 0;edge.Color=if award then P.Gold else P.HudEdge;edge.Thickness=1+pulse*1.3;edge.Transparency=.42-pulse*.18 end
end
-- A confirmed, local presentation cue, not a damage/attack authority.
-- Misses and shields never manufacture hull damage; a real fatal hit still
-- gets its one red cue across the expected input-epoch change into Crash.
local impactColors={Hull=Color3.fromRGB(220,38,50),Shield=Color3.fromRGB(30,197,223)}
local function impactActive(v)return v.Phase=='Flight' or v.Phase=='Capture'end
local function impactSame(a,b)
 return a and a.WorldSessionId==b.WorldSessionId and a.OwnerUserId==b.OwnerUserId
  and a.VehicleId==b.VehicleId and a.Generation==b.Generation and a.ExpeditionId==b.ExpeditionId
  and a.FrameId==b.FrameId and a.HullMax==b.HullMax and a.ShieldMax==b.ShieldMax
end
local function impactLoss(a,b)
 if not impactSame(a,b) or not impactActive(a) or b.Revision<=a.Revision then return nil end
 local fatal=b.Phase=='Crash' and b.Hull==0 and finite(b.CrashSequence) and finite(a.CrashSequence) and b.CrashSequence>a.CrashSequence
 if not fatal and (not impactActive(b) or a.InputEpoch~=b.InputEpoch) then return nil end
 local function loss(key,maxKey)
  if finite(a[key]) and finite(b[key]) and finite(b[maxKey]) and b[maxKey]>0 and b[key]>=0 and a[key]>b[key] then return math.clamp((a[key]-b[key])/b[maxKey],0,1)end
  return 0
 end
 local hull=loss('Hull','HullMax');if hull>0 then return 'Hull',hull end
 local shield=loss('Shield','ShieldMax');if shield>0 and not fatal then return 'Shield',shield end
 return nil
end
function C:_impactReduced()
 return T.reduced(self.Player,self.Settings) or self.Settings.ReducedShake==true or self.Player:GetAttribute('TT_SubReducedShake')==true
end
function C:_impactSample(now)
 local hit=self.Impact;if not hit then return 0,nil end
 local age=math.max(0,now-hit.At);local rise=.065;local duration=.62
 if age>=duration then return 0,hit.Color end
 local level,color
 if age<rise then
  local t=age/rise;t=t*t*(3-2*t);level=hit.From+(hit.Peak-hit.From)*t;color=hit.FromColor:Lerp(hit.Color,t)
 else
  local t=(age-rise)/(duration-rise);level=hit.Peak*(1-t)*(1-t);color=hit.Color
 end
 -- Switching comfort mode during an effect immediately limits it as well.
 if self:_impactReduced() then level=math.min(level,.05)end
 return level,color
end
function C:_updateImpact(now)
 if not self.ImpactScreen then return end
 local strength,color=self:_impactSample(now)
 if self.Impact and now-self.Impact.At>=.62 then self.Impact=nil end
 self.ImpactScreen.Enabled=self.Impact~=nil
 for _,edge in ipairs(self.ImpactEdges)do edge.BackgroundTransparency=1-strength;if color then edge.BackgroundColor3=color end end
end
function C:_startImpact(kind,ratio)
 if not self.Live then return end
 local now=self:now();local prior,color=self:_impactSample(now)
 local peak=if kind=='Hull' then .15+.09*math.sqrt(ratio) else .095+.07*math.sqrt(ratio)
 if self:_impactReduced() then peak=math.min(peak,.05)end
 self.Impact={Kind=kind,At=now,From=prior,FromColor=color or impactColors[kind],Color=impactColors[kind],Peak=math.max(prior,peak)}
 self:_updateImpact(now)
end
function C:_clearDamageFeedback()
 self.Impact=nil;self.DamageUntil=nil;self.DamageKind=nil
 if self.HullRim then self.HullRim.Color=P.Outline;self.HullRim.Thickness=1.7;self.HullRim.Transparency=.04 end
 if self.ShieldRim then self.ShieldRim.Color=P.Outline;self.ShieldRim.Thickness=1.7;self.ShieldRim.Transparency=.04 end
 self:_updateImpact(self:now())
end
function C:_visualStep()
 if not self.Live or not self.Layout then return end
 local now=self:now();local reduced=T.reduced(self.Player,self.Settings)
 if self.Impact then self:_updateImpact(now)end
 if self.Widgets.Challenge and self.Widgets.Challenge.Visible then self:_paintChallenge(now,reduced)end
 if self.WalletMotion or self.WalletReward then self:_updateWalletVisual()end;if reduced and self.WalletCoin then T.pop(self.WalletCoin,'receipt',true)end
 local notice=self.Notice;if notice and notice.Icon and now<notice.Until then local seal=if self.Model.Panel then self.ModalSeal else self.NoticeSeal;if seal and seal.Object.Visible then if reduced then T.pop(seal.Object,'receipt',true)end;seal:animate(now-notice.At,reduced,notice.Major)end end
 if self.DamageUntil and self.HullRim and self.ShieldRim then
  local active=now<self.DamageUntil;local pulse=if active and not reduced then math.clamp((self.DamageUntil-now)/1.25,0,1)else 0
  self.HullRim.Color=if active and self.DamageKind=='Hull' then P.Coral else P.Outline;self.HullRim.Thickness=1.7+(if self.DamageKind=='Hull' then pulse*1.4 else 0);self.HullRim.Transparency=.20
  self.ShieldRim.Color=if active and self.DamageKind=='Shield' then P.Cyan else P.Outline;self.ShieldRim.Thickness=1.7+(if self.DamageKind=='Shield' then pulse*1.4 else 0);self.ShieldRim.Transparency=.20
  if not active then self.DamageUntil=nil;self.DamageKind=nil end
 end
end
function C:setSession(id)
 if self.Model:setSession(id) then self.TripStart=nil;self.DiscoveryPulse=nil;self.Hunt=nil;self.TripFilter=nil;self.DockReceipts:clear();if self.DockReceiptView then self.DockReceiptView:hide()end;self:_hideMini();self:_destroyMapChart();self:_releaseAll();self.SeenResults={};self.SaleConfirm=nil;self.DecorSocket=nil;self.AquariumBuildTab=nil;self.AquariumManageTab=nil;self.JournalPanelKey=nil;self.Notice=nil;self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self.WalletReward=nil;self.WalletMotion=nil;self:_clearDamageFeedback();self.FrameChosen=false;self.ShowroomTab=nil;self.AnimalPage=1;self.LastCapturePhase=nil;self.LastCaptureReason=nil;self.CrashSeen=nil;self.RecoveryFailure=nil;self.LeaveConfirmation=nil;self.Purchase=nil;self.ExpansionRoom=nil;self.OfflineSeenKey=nil;self.OfflinePending=nil;self.PassPending=nil;self.LurePending=nil;self.LureSelected=nil;self.LureError=nil;self.LurePanelKey=nil;self:open(nil);self:_render()end
end
function C:applyVehicle(v)
 local hadBait=self.Model:lureState(self:now())~=nil;local prior=self.Model.Vehicle
 if not self.Model:vehicle(v) then return false end
 if prior and prior.Phase=='Docked' and v.Phase=='Flight' and prior.Generation==v.Generation and self.Model.Private then
  local p=self.Model.Private
  self.TripStart={Expedition=v.ExpeditionId,Owner=p.OwnerUserId,Generation=p.Generation,Index=p.FishIndex}
 end
 if not impactSame(prior,v) or (not impactActive(v) and v.Phase~='Crash') then self:_clearDamageFeedback()end
 local kind,ratio=impactLoss(prior,v)
 if kind then self.DamageUntil=self:now()+1.25;self.DamageKind=kind;self:_startImpact(kind,ratio)end
 if prior and (prior.Generation~=v.Generation or prior.ExpeditionId~=v.ExpeditionId) then self:_releaseAll();self.SeenResults={};self.LastCapturePhase=nil;self.LastCaptureReason=nil;self.CrashSeen=nil;self.LurePending=nil;self.LureSelected=nil;self.LureError=nil;self.LurePanelKey=nil end
 if U.isCrash(v) then
  local key=tostring(v.Generation)..":"..tostring(v.VehicleId)..":"..tostring(v.CrashSequence)
  if self.CrashSeen~=key then
   self.CrashSeen=key;self.RecoveryFailure=nil;self.LeaveConfirmation=nil;self:_releaseAll();if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;self.Model.Panel=nil;self.ShowFullAnimals=false;self.Notice=nil;self:_clearTutorialWorld(true);self:_clearTutorialUI()
   if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.Screen) then Gui.SelectedObject=nil end
  end
 elseif v.Phase=="Docked" and v.LastRecovery=="Crash" and self.CrashSeen and v.DockBusy~=true and v.CrashRecoveryPending~=true then
  local key=tostring(v.Generation)..":"..tostring(v.VehicleId)..":"..tostring(v.CrashSequence)
  if self.CrashSeen==key then self.CrashSeen=nil;self:notify("BACK AT THE DOCK",if v.DockBusy then "Unloading your pods…" else "Your submarine is repaired","info")end
 end
 self:_lureUpdate(nil);self:_render();self:_refreshLurePanel();if self.Model.Panel=='More' and hadBait~=(self.Model:lureState(self:now())~=nil) then self:refreshModal()end;return true
end
function C:applyCapture(v)
 local hadBait=self.Model:lureState(self:now())~=nil;local old=self.Model.Capture
 if not self.Model:capture(v) then return false end
 local prior=old and U.challengeView(old,old.ServerTime);local nextChallenge=U.challengeView(v,v.ServerTime)
 if (prior~=nil)~=(nextChallenge~=nil) or prior and nextChallenge and prior.Id~=nextChallenge.Id then self:_releaseAll();self.ChallengeVisual=nil end
 if nextChallenge then self:_sampleChallenge(nextChallenge) else self.ChallengeVisual=nil end
 if v.Phase~="TETHER" then table.clear(self.TetherHolds);self.TetherLastIntent=nil end
 local result=v.Result
 if v.Phase=='RESULT' and type(result)=='table' and result.Outcome=='Secured' and type(result.ReceiptId)=='string' and not self.SeenResults[result.ReceiptId] then
  if result.FirstDiscovery==true then self.DiscoveryPulse=result.SpeciesId end
  self.Model.Failure=nil; self.SeenResults[result.ReceiptId]=true;local d=self.Catalog.Species[result.SpeciesId];local rare=d and (d.Rarity=='Rare' or d.Rarity=='Apex');local major=rare==true or result.FirstDiscovery==true or result.Quality=='Perfect';self:notify(if rare then string.upper(d.Rarity)..' SPECIMEN SECURED!' elseif result.FirstDiscovery==true then 'NEW SPECIES SECURED!' elseif result.Quality=='Perfect' then 'PERFECT CAPTURE!' else 'SPECIMEN SECURED', (d and d.Name or 'Specimen')..' · '..tostring(result.SizeClass)..(result.Count and result.Count>1 and ' ×'..result.Count or '')..' · In your pod','success',{Icon=if rare or result.FirstDiscovery==true then 'Rare' else 'Fish',Major=major})
 elseif prior and v.Phase=='RETRIEVING' then self:notify('STABILIZED','Retracting capture tool','info')
 elseif v.Phase=='MISSED' and (self.LastCapturePhase~='MISSED' or v.Reason~=self.LastCaptureReason and (v.Reason=='CaptureWindowExpired' or v.Reason=='SkillFailed' or v.Reason=='TimeExpired')) then if v.Reason=='CaptureWindowExpired' or v.Reason=='SkillFailed' or v.Reason=='TimeExpired' then
  self:notify('GOT AWAY',if v.Reason=='SkillFailed' then 'Line up the next catch.' else 'Try a closer approach.','info')
 else
  local fresh,tip=self.Model:attemptFeedback(v.AttemptId or v.Revision,v.Reason,self:now(),self.Player.Character)
  if fresh then self:notify('Try again',tip or reason(v.Reason),'info') end
 end end
 self.LastCapturePhase=v.Phase;self.LastCaptureReason=v.Reason;self:_lureUpdate(v);self:_render();self:_refreshLurePanel()
 if self.Model.Panel=='More' and hadBait~=(self.Model:lureState(self:now())~=nil) then self:refreshModal()end
 if self.Model.Panel=='Inventory' then
  local changed=not old
  if old then for _,key in ipairs({'PodCount','PodCapacity','PodFishCount','PodMassKg','PodMassCapacityKg','LargePodCount','LargePodCapacity','LargePodFishCount','LargePodMassKg','LargePodMassCapacityKg','CargoOverLimit'})do if old[key]~=v[key] then changed=true;break end end end
  if changed then self:refreshModal()end
 end
 return true
end
function C:_walletTransition(before,after)
 if finite(before) and finite(after) and before~=after and not T.reduced(self.Player,self.Settings) then self.WalletMotion={From=before,To=after,At=self:now()}else self.WalletMotion=nil end
end
function C:applyProfile(p)
 local priorState=self.Model.Private;local prior=priorState and priorState.Coins
 if not self.Model:profile(p) then return false end
 if priorState and (priorState.Generation~=p.Generation or priorState.PlotId~=p.PlotId) then self.DiscoveryPulse=nil;self.TripFilter=nil; self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self.PassPending=nil;self.OfflinePending=nil;self.OfflineSeenKey=nil;self.AquariumBuildTab=nil;self.AquariumManageTab=nil;self.DecorSocket=nil;self.JournalPanelKey=nil end
 local away=self.Model:offlineReturn();if away then local key=tostring(self.Model.SessionId)..':'..away.PlotId..':'..tostring(away.Generation);if self.OfflineSeenKey~=key then self.OfflineSeenKey=key;self.OfflinePending=away end end
 self:_syncPreferences(p.Preferences)
 if prior~=p.Coins then self:_walletTransition(prior,p.Coins)end
 if not self.FrameChosen then self.Model.SelectedFrame=p.ActiveFrame or U.FrameOrder[1];self.FrameChosen=true end
 self:_render();local changed=not priorState or priorState.Generation~=p.Generation or priorState.Revision~=p.Revision or (self.Model.Panel=="Manage" and priorState.Aquarium and p.Aquarium and (priorState.Aquarium.UnclaimedCoins~=p.Aquarium.UnclaimedCoins or priorState.Aquarium.CollectPreviewCoins~=p.Aquarium.CollectPreviewCoins)) or (priorState and (self.Model.Panel=='Animals' or self.Model.Panel=='Manage') and tostring(priorState.MoneyBenefit and priorState.MoneyBenefit.Status)~=tostring(p.MoneyBenefit and p.MoneyBenefit.Status));if changed and self.Model.Panel and not UIS:GetFocusedTextBox() then self:refreshModal()end;return true
end
function C:applyUnloadReceipt(dto)
 if not self.Live or not self.DockReceipts:offer(dto,self.Model)then return false end
 self:_render();return true
end
function C:_renderDockReceipt()
 if not self.DockReceiptView then return end
 local m=self.Layout;local mode=self.Model:mode();local view=self.DockReceipts:view(self.Model)
 if not view or not m or self.Model.Panel or (mode~='Dock' and mode~='Aquarium')then self.DockReceiptView:hide();return end
 local blocked={};for _,key in ipairs({'Wallet','Index','More','Map','Region','Objective','Primary','Notice','Target','Visitor','Quickbar','PlotDirectory','Build','Animals','Supplies','Manage'})do
  local w=self.Widgets[key];local r=m[key] or m.Tabs and m.Tabs[key];if w and w.Visible and r then blocked[#blocked+1]=r end
 end
 if self.MapMiniOpen and m.MapMini then blocked[#blocked+1]=m.MapMini end
 if self.TutorialPointer and self.TutorialPointer.Visible then local o=self.TutorialPointer;blocked[#blocked+1]={X=o.Position.X.Offset,Y=o.Position.Y.Offset,W=o.Size.X.Offset,H=o.Size.Y.Offset}end
 self.DockReceiptView:apply(view,m,blocked,{TextExtra=T.textExtra(),HudScale=self.Settings.HudScale,Reduced=T.reduced(self.Player,self.Settings)})
end
function C:applyPublicPlots(rows)
 local prior=self.Model.PublicPlots;local ok=self.Model:plotList(rows);if not ok then return false end
 local current=self.Model.PublicPlots;local changed=not prior or #prior~=#current
 if not changed then for i,d in ipairs(current)do local a=prior[i];if a.PlotId~=d.PlotId or a.Generation~=d.Generation or a.Revision~=d.Revision or a.OwnerUserId~=d.OwnerUserId or a.Occupied~=d.Occupied or a.Loading~=d.Loading or a.Name~=d.Name then changed=true;break end end end
 local viewed=self.Model.ViewedPlot;if viewed then for _,d in ipairs(current)do if d.PlotId==viewed.PlotId and (d.Generation~=viewed.Generation or d.Revision~=viewed.Revision or d.Occupied~=viewed.Occupied or d.OwnerUserId~=viewed.OwnerUserId or d.Loading~=viewed.Loading) then self:setViewedPlot(d);break end end end
 self:_render();if changed and self.Model.Panel=='Plots' then self:refreshModal()end;return true
end
function C:setViewedPlot(dto)
 local mode=self.Model:mode();local prior=self.Model.ViewedPlot;if not self.Model:viewPlot(dto) then return false end;local nextMode=self.Model:mode()
 if not dto or not dto.Occupied or dto.Loading or not prior or prior.Generation~=dto.Generation or prior.OwnerUserId~=dto.OwnerUserId or prior.PlotId~=dto.PlotId then self.Hunt=nil end
 if mode~=nextMode then self:open(nil)elseif self.Model.Panel=="Visit" and (not prior or not self.Model.ViewedPlot or prior.Revision~=self.Model.ViewedPlot.Revision or prior.Generation~=dto.Generation or prior.OwnerUserId~=dto.OwnerUserId or prior.PlotId~=dto.PlotId) then self:refreshModal()end;self:_render();return true
end
function C:_completeMerchantOpen()
 local id=self.PendingMerchant;local state=self.Model.Merchant
 if not id or self.RequestCharacter~=self.Player.Character or not self.MerchantRequestedAt or self:now()-self.MerchantRequestedAt>4 or not state or state.Accepted~=true or state.ActiveMerchantId~=id or not self.Model:merchantValid(id) then return false end
 self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self.Model.SelectedFrame=self.Model.Private.ActiveFrame or self.Model.SelectedFrame;self.Model.SelectedSlot=1;self.ShowroomTab=nil
 self.Met=self.Met or {}
 self.Conversation=Dialogue.begin(self.Model,id,self.Met,self.Player.Character)
 return self:open(U.MerchantPanels[id],true)
end
function C:applyMerchantState(dto)
 if not self.Model:merchantState(dto,self:now()) then return false end
 if dto.Accepted==false and self.PendingMerchant then self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self:notify('Dealer unavailable',reason(dto.Reason),'info')end
 if not self:_completeMerchantOpen() then self:_render();if self.Model.Panel then self:refreshModal()end end;return true
end
function C:requestMerchant(id)
 self.Model:setMerchantClock(self:now());if type(self.Actions.openMerchant)~='function' or not self.Model:nearMerchant(id) then return false end
 if self.PendingMerchant and self.MerchantRequestedAt and self:now()-self.MerchantRequestedAt<=4 then return false end
 self.RequestCharacter=self.Player.Character
 self.PendingMerchant=id;self.MerchantRequestedAt=self:now();if self.Actions.openMerchant(id)==false then self.PendingMerchant=nil;self.MerchantRequestedAt=nil;return false end;self:_render();return true
end
function C:setContext(c)
 self.Model:setContext(c);self.Model:setMerchantClock(self:now());if self:_completeMerchantOpen() then return end;self:_render();if self.Model.Panel and not UIS:GetFocusedTextBox() then self:refreshModal()end
end
function C:applyOwnerReceipt(ack)
 local pending=self.Model.Pending;local before=self.Model.Private and self.Model.Private.Coins;local accepted,moment=self.Model:receipt(ack);if not accepted then return false end;local after=self.Model.Private and self.Model.Private.Coins;if before~=after then self:_walletTransition(before,after)end
 if ack.Ok then self.Model.Failure=nil end
 local result=ack.Result;self.SaleConfirm=nil
 local conversation=self.Conversation
 if conversation and conversation.Browsing and not self.Model.Pending and Dialogue.valid(conversation,self.Model,self.Player.Character) then
  conversation.Motion=if ack.Ok then 'acknowledge' else 'listen'
  self.MerchantReply=Dialogue.feedback(conversation.Id,ack)
 else self.MerchantReply=nil end
 if pending and pending.Action=="UpdatePreferences" and not self.Model.Pending then self.PendingPreference=nil;self:_syncPreferences(self.Model.Private and self.Model.Private.Preferences,true)end
 if pending and pending.Action=='ResolveCrash' then
  if ack.Ok==true then self.RecoveryFailure=nil
  elseif not self.Model.Pending then
   self.RecoveryFailure=reason(ack.Reason)
   if (ack.Reason=='NoCrashRecovery' or ack.Reason=='StaleCrashRecovery' or ack.Reason=='StaleSequence' or ack.Reason=='SequenceMismatch' or ack.Reason=='InsufficientCoins') and type(self.Actions.requestPlots)=='function' then self.Actions.requestPlots()end
  end
 end
 if ack.Ok~=true and pending and not self.Model.Pending and ack.Reason=='MoneyBenefitUnavailable' and (pending.Action=='Sell' or pending.Action=='CollectIncome') then
  local p=self.Model.Private;if p then self.Model.MoneyChoice={Action=pending.Action,Payload=table.clone(pending.Payload or {}),Back=if self.Model.Panel=='MoneyChoice' then nil else self.Model.Panel,Generation=p.Generation,PlotId=p.PlotId}
   if self.Model:moneyChoiceValid() then self.Notice=nil;self:open('MoneyChoice');return true end;self.Model.MoneyChoice=nil end
 end
 if ack.Ok==true and pending.Action=='ResolveCrash' then
  self.CrashSeen=nil;local d=type(result)=='table' and result or {};local recovered=pending.Payload.Choice=='Recover'
  local exact=DockRules.crashDecision(d);self:notify(if exact then exact.Title elseif recovered then 'CARGO RECOVERED' else 'CARGO LEFT BEHIND',if exact then exact.Body elseif finite(d.Count) then tostring(d.Count)..' fish '..(if recovered then 'returned to your collection' else 'lost on this expedition') else (if recovered then 'Returned to your collection' else 'Cargo lost on this expedition'),'info')
 elseif ack.Ok==true then
  local action=pending.Action;local label=({CollectIncome='TREASURY COLLECTED',BuyAccreditation='ACCREDITATION EARNED!',BuyRoom='NEW AQUARIUM WING!',Exhibit='EXHIBIT OPEN!',Sell='SPECIMEN SOLD',BuyFrame='FRAME UNLOCKED!',LevelFrame='FRAME LEVEL UP!',PromoteFrame='RANK PROMOTED!',ClaimQuest='REWARD CLAIMED!',BuyDecoration='DECORATION PLACED',Feature='FEATURED SPECIMEN UPDATED',BuyTank='NEW TANK INSTALLED',RemoveTank='TANK REMOVED',BuyModule='MODULE UPGRADED',EquipModule='MODULE INSTALLED',RemoveModule='MODULE STORED',BuyWeapon='GEAR ACQUIRED',EquipWeapon='LOADOUT UPDATED',RemoveWeapon='GEAR REMOVED',UpgradeWeapon='GEAR UPGRADED',ClaimDailyReward='DAILY REWARD COLLECTED',SkipTutorial='TUTORIAL SKIPPED',UpdatePreferences='PREFERENCE SAVED'})[action] or 'CHANGE CONFIRMED'
  if moment=="Your first fish is home!" and self.Actions.onFirstExhibit then
   self.Actions.onFirstExhibit(self.Model.Private,result.SpecimenId)
  end
  if moment or self.MerchantReply then label=moment or self.MerchantReply end
  local text=if type(result)=='table' and finite(result.CoinsAwarded) and result.CoinsAwarded>0 then '+'..U.coins(result.CoinsAwarded)..' Coins'..(if result.MoneyMultiplier==2 then ' · 2× Money' else '') elseif type(result)=='table' and finite(result.CoinsSpent) and result.CoinsSpent>0 then U.coins(result.CoinsSpent)..' Coins spent' else 'Saved to your collection'
  if type(result)=='table' and finite(result.XPAwarded) and result.XPAwarded>0 then text=if finite(result.CoinsAwarded) and result.CoinsAwarded>0 then text..' · +'..U.exactCoins(result.XPAwarded)..' XP' else '+'..U.exactCoins(result.XPAwarded)..' XP' end
  local awarded=type(result)=='table' and finite(result.CoinsAwarded) and result.CoinsAwarded>0;if awarded then local now=self:now();self.WalletReward={Amount=result.CoinsAwarded,At=now,Until=now+1.8};T.pop(self.WalletCoin,'receipt',T.reduced(self.Player,self.Settings))end;local major=moment~=nil or action=='BuyAccreditation' or action=='BuyRoom' or action=='BuyFrame' or action=='PromoteFrame';self:notify(label,text,'success',{Icon=if awarded then 'Coin' else receiptIcons[action] or 'Award',Major=major})
 else
  local fresh,tip=self.Model:attemptFeedback(pending.RequestId,ack.Reason,self:now(),self.Player.Character)
  if fresh then self:notify(if self.Model.Pending then 'SAVING IN PROGRESS' else self.MerchantReply or 'Could not complete that',tip or reason(ack.Reason),'info') end
 end
 self:_render();self:refreshModal();return true
end
function C:owner(action,payload)
 self.Model:setMerchantClock(self:now());if type(self.Actions.owner)~='function' then return end
 local cmd=self.Model:beginOwner(action,payload,Http:GenerateGUID(false));if not cmd then return end
 self.PendingAt=self:now();self:refreshModal();self:_render();self.Actions.owner(cmd);return true
end
-- Exact immutable pending request replay is deliberately separate from a
-- fresh owner action. A lost acknowledgement after walking away/crashing
-- must be resolvable: server returns its durable receipt before checking
-- current merchant context, or explicitly rejects without a new mutation.
function C:retryOwner()self.Model:setMerchantClock(self:now());local cmd=self.Model:retryOwner();if cmd and type(self.Actions.owner)=='function' and self:now()-(self.PendingAt or 0)>=1.5 then self.PendingAt=self:now();self.Actions.owner(cmd);self:_render()end end
function C:applyWeapons(dto)
 local v=self.Model.Vehicle;if U.isCrash(v) then return false end;if self.Model:mode()=='Recovery' or type(dto)~='table' or not v or (dto.Generation and dto.Generation~=v.Generation) or (dto.WorldSessionId and dto.WorldSessionId~=self.Model.SessionId) then return false end
 if self.Model.Weapon and finite(dto.Revision) and finite(self.Model.Weapon.Revision) and dto.Revision<self.Model.Weapon.Revision then return false end
 self.Model.Weapon=dto;self:_render();return true
end
function C:_primary()
 local a=self.Model:primary(self:now());if not a.Enabled then return false end
 if a.Action=='Merchant:Open' then return self:requestMerchant(a.MerchantId) elseif a.Action and a.Action:sub(1,6)=='Panel:' then local panel=a.Action:sub(7);if panel=='Expansion' then self.ExpansionRoom=a.RoomId;self.ExpansionTank=a.TankId end;if panel=='Animals' and self.Model.Context.NearTankId then local tank=self.Model.Private and self.Model.Private.Aquarium.Tanks[self.Model.Context.NearTankId];local ids=tank and self.Catalog.Occupancy.ReadIds(tank)or {};self.Model.SelectedSpecimen=if #ids==1 then ids[1]else nil;self.AnimalFilter=if #ids>0 then 'Exhibited'else 'Stored';self.AnimalTankFilter=if #ids>0 then self.Model.Context.NearTankId else nil;self.AnimalAcceptTank=nil;if #ids>1 then self.ShowFullAnimals=true end;if #ids==0 and self.Model:tutorial()then local _,id=self.Model:firstCompatibleTank(self.Catalog);self.Model.SelectedSpecimen=id end elseif panel=='Build' then self.DecorSocket=self.Model.Context.NearSocketId end;self:open(panel,true)
 elseif a.Action and a.Action:sub(1,6)=='Guide:' then local kind=a.Action:sub(7);if type(self.Actions.guideStation)=='function' then if self.Actions.guideStation(kind,if kind=='Tank' then a.TargetId or 'TankStarterA' elseif kind=='Merchant' then a.TargetId else nil)==false then self:notify('Marker unavailable','Wait for your harbor to finish loading.','info')end end
 elseif a.Action=='VisitHome' or a.Action=='PlotHome' then local p=self.Model.Private;if p then self:visit(p.PlotId)end
 elseif a.Action and a.Action:sub(1,6)=='Owner:' then self:owner(a.Action:sub(7),{})
 elseif a.Action=='Capture:Reel' or a.Action=='Capture:ChallengeHold' then return false -- Actual press/release owns these controls.
 elseif a.Action=='Capture:Control' then if a.WeaponId=='ArcLance' then return false else self:_capture('Control',{TargetId=a.TargetId,Slot=a.Slot,Intent='Tap'})end
 elseif a.Action and a.Action:sub(1,8)=='Capture:' then local command=a.Action:sub(9);self:_capture(command,if command=='Enter' then {TargetId=a.TargetId} else {})
 elseif a.Action=='Weapon:Fire' and type(self.Actions.weapon)=='function' then self.Actions.weapon('Fire',{TargetId=a.TargetId})
 elseif a.Action then self:invoke(a.Action,a.Value)end
 return true
end
function C:primaryAction()return self:_primary()end
function C:attackAction(slot)
 local a=self.Model:attackPresentation(self:now(),slot);if not a or not a.Enabled or a.Intent~='Tap' then return false end
 return self:_capture('Control',{TargetId=a.TargetId,Slot=a.Slot,Intent='Tap'})
end
function C:attackIntent(active,source)return self:controlIntent(active,source)end
-- A physical desktop gadget binding executes its exact installed slot. It
-- never substitutes another tool or delegates to capture's primary action.
function C:gadgetIntent(slot,active,source)
 if type(source)~='string' or (slot~=1 and slot~=2)then return false end
 if active~=true then return self:controlIntent(false,source)end
 if next(self.ControlHolds) and not self.ControlHolds[source]then return false end
 local a=self.Model:attackPresentation(self:now(),slot);if not a or a.Slot~=slot or not a.Enabled then return false end
 local ok=if a.Intent=='Hold' then self:controlIntent(true,source,slot)elseif a.Intent=='Tap' then self:attackAction(slot)else false
 if ok and self.Model.SelectedWeaponSlot~=slot then self.Model.SelectedWeaponSlot=slot;self:_render()end
 return ok
end
function C:captureAction()
 local a=self.Model:capturePresentation(self:now());if not a or not a.Enabled then return false end
 if a.Action=='Capture:Enter' then return self:_capture('Enter',{TargetId=a.TargetId}) elseif a.Action=='Capture:Grab' then return self:_capture('Grab',{})end
 return false
end
function C:_activatePrimary()
 local rendered=self.PrimaryPresentation
 if not rendered or not rendered.Enabled then return false end
 if rendered.Kind=='Capture' then return self:captureAction()end
 local a=self.Model:primary(self:now());if a.Action~=rendered.Action or not a.Enabled then return false end
 return self:_primary()
end

function C:contextAction()local a=self.Model:primary(self:now());local mode=self.Model:mode();local ctx=self.Model.Context;if a.Enabled and (a.Action=='Board' or a.Action=='Dock' or a.Action=='Merchant:Open' or (a.Action and a.Action:sub(1,6)=='Guide:') or a.Action=='VisitHome' or (mode=='Aquarium' and (ctx.NearRegister or ctx.NearBuild or ctx.NearTankId or ctx.NearSocketId or ctx.NearExpansionRoomId or ctx.NearExpansionTankId))) then return self:_primary()end;return false end
function C:cancelCapture()local c=self.Model.Capture;if self.Model.Panel or not c then return false end;if c.Phase=='CHALLENGE' then return self:cancelChallenge()elseif c.Phase=='AIM' then return self:_capture('Cancel',{})end;return false end
function C:captureToggle()local c=self.Model.Capture;if self.Model.Panel or not c then return false end;if c.Phase=='CHALLENGE' then return self:cancelChallenge() elseif c.Phase=='AIM' then return self:_capture('Cancel',{}) end;if c.Phase=='IDLE' then local a=self.Model:capturePresentation(self:now());if a and a.Action=='Capture:Enter' and a.Enabled then return self:captureAction()end end;return false end
local journalPanels={Quests=true,Research=true,Events=true,DailyRewards=true}
function C:_refreshJournalPanel()
 local kind=self.Model.Panel;if kind~='Research'and kind~='Events'then self.JournalPanelKey=nil;return end
 if not Journal.canOpen(self.Model)then self:open(nil);return end
 local key=JournalViews.fingerprint(self,kind)
 if self.JournalPanelKey~=key then self.JournalPanelKey=key;self:refreshModal()else JournalViews.updateClock(self,self.Body)end
end
function C:applyResearch(snapshot)
 local old=self.Model.Research;if not self.Model:research(snapshot,self.WorldConfig,self:now())then return false end
 local accepted=self.Model.Research
 if old and old.WorldSessionId==accepted.WorldSessionId and old.PlotId==accepted.PlotId and old.PlotGeneration==accepted.PlotGeneration then
  local completed={};for _,d in ipairs(old.Sites)do completed[d.Id]=d.Completed end
  for _,d in ipairs(accepted.Sites)do if d.Completed==true and completed[d.Id]==false then self:notify('SURVEY RECORDED',d.Name,'success',{Icon='Award',Major=true})end end
 end
 self:_render();self:_refreshJournalPanel();return true
end
function C:applyResearchState(snapshot)return self:applyResearch(snapshot)end
function C:applyWorldEvent(snapshot)
 if not self.Model:worldEvent(snapshot,self.WorldConfig,self:now())then return false end
 local e=self.Model.WorldEvent
 local identity=e.EventId and e.WorldSessionId..'/'..e.EventId
 if identity and self.EventWarning~=identity and e.Phase=='Warning' then
  local view=Journal.eventView(self.Model,e,self:now())
  if view and view.Live then
   self.EventWarning=identity
   if not self.Model.Panel and not self.Model:tutorial() and not self.Notice and self.Model:mode()=='Flight' then
    self:notify(view.Live.Name,view.Live.Advice,'info')
   end
  end
 end
 self:_render();self:_refreshJournalPanel();return true
end
-- One deliberate physical source may hold an exact current attempt. A
-- duplicate source is consumed but cannot start a second hold or release
-- the first one. No progress, delta, or outcome ever goes to the server.
function C:_challengeView()return U.challengeView(self.Model.Capture,self:now())end
function C:_challengeActive()local c=self.Model.Capture;return c and c.Phase=='CHALLENGE' end
function C:_releaseChallenge()
 local hold=self.ChallengeHold;if not hold then return false end;self.ChallengeHold=nil;self.SuppressPrimaryUntil=self:now()+.20
 self:_capture('ChallengeHold',{ChallengeId=hold.Id,Held=false});return true
end
function C:challengeIntent(active,source)
 if type(source)~='string' or source=='' then return false end
 local hold=self.ChallengeHold
 if active~=true then if hold and hold.Source==source then self:_releaseChallenge();if self.Live then self:_render()end;return true end;return false end
 local d=self:_challengeView();if not d or not d.CanHold or self.Model.Panel or not self.Live then return false end
 if hold then return true end
 local c=self.Model.Capture;self.ChallengeHold={Id=d.Id,SessionId=c.SessionId,Source=source,LastAt=self:now()}
 if self:_capture('ChallengeHold',{ChallengeId=d.Id,Held=true})==false then self.ChallengeHold=nil;return false end
 self:_render();return true
end
function C:_stepChallenge()
 local hold=self.ChallengeHold;if not hold then return end
 local d=self:_challengeView();local c=self.Model.Capture;local now=self:now()
 if not d or not d.CanHold or self.Model.Panel or hold.Id~=d.Id or not c or hold.SessionId~=c.SessionId then self:_releaseChallenge();return end
 if now-hold.LastAt>=.125 then hold.LastAt=now;self:_capture('ChallengeHold',{ChallengeId=hold.Id,Held=true})end
end
function C:cancelChallenge()
 if not self:_challengeActive() or self.Model.Panel then return false end;self:_releaseChallenge();return self:_capture('Cancel',{})
end
function C:_sampleChallenge(d)
 local v=self.ChallengeVisual;local now=self:now()
 if v and v.Id==d.Id and d.ServerTime==v.ServerTime then return end
 local target,center=d.Target01,d.BandCenter01
 if v and v.Id==d.Id then local t=math.clamp((now-v.At)/.06,0,1);target=v.FromTarget+(v.Target-v.FromTarget)*t;center=v.FromCenter+(v.Center-v.FromCenter)*t end
 self.ChallengeVisual={Id=d.Id,ServerTime=d.ServerTime,FromTarget=target,FromCenter=center,Target=d.Target01,Center=d.BandCenter01,At=now}
end
function C:_paintChallenge(now,reduced)
 local d=self:_challengeView();if not d or not self.ChallengeTrack then return end;local v=self.ChallengeVisual;local target,center=d.Target01,d.BandCenter01
 if v and v.Id==d.Id and not reduced then local t=math.clamp((now-v.At)/.06,0,1);target=v.FromTarget+(v.Target-v.FromTarget)*t;center=v.FromCenter+(v.Center-v.FromCenter)*t end
 local lo=math.clamp(center-d.BandWidth01*.5,0,1);local hi=math.clamp(center+d.BandWidth01*.5,0,1);self.ChallengeBand.Position=UDim2.fromScale(lo,0);self.ChallengeBand.Size=UDim2.fromScale(hi-lo,1);self.ChallengeMarker.Position=UDim2.fromScale(target,.5)
 self.ChallengeProgress:set(d.Progress01)
 local exactInside=d.Target01>=d.BandCenter01-d.BandWidth01*.5 and d.Target01<=d.BandCenter01+d.BandWidth01*.5
 self.ChallengeBandRim.Color=if exactInside then P.White else P.Cyan
end
function C:_tetherActive()local c=self.Model.Capture;return c and c.Phase=='TETHER' and type(c.Tether)=='table' end
function C:_reel(force)
 if not self:_tetherActive() or self.Model.Panel then table.clear(self.TetherHolds);return false end
 local intent='Steady';for _,h in pairs(self.TetherHolds)do if h=='Ease' then intent='Ease';break elseif h=='Pull' then intent='Pull'end end
 if force or intent~=self.TetherLastIntent or (intent~='Steady' and self:now()-self.LastReelAt>=.125) then self.TetherLastIntent=intent;self.LastReelAt=self:now();return self:_capture('Reel',{Intent=intent})end;return false
end
function C:tetherIntent(intent,active,source)
 if not self:_tetherActive() or self.Model.Panel or (intent~='Pull' and intent~='Ease') or type(source)~='string' then return false end
 self.TetherHolds[source]=if active then intent else nil;self:_reel(true);return true
end
function C:selectControlSlot(i)
 if (i~=1 and i~=2) or not self.Model:controlSlot(i) then return false end
 local changed=self.Model.SelectedWeaponSlot~=i;self:_releaseControl();self.Model.SelectedWeaponSlot=i;self:_render();if changed then self:uiCue('UI.Select')end;return true
end
function C:_releaseControl()
 local held=self.ControlHolds;self.ControlHolds={};for _,h in pairs(held)do self:_capture('Control',{TargetId=h.TargetId,Slot=h.Slot,Intent='Release'})end
end
function C:controlIntent(active,source,slot)
 if type(source)~='string' then return false end
 if not active then local old=self.ControlHolds[source];self.ControlHolds[source]=nil;if old then self:_capture('Control',{TargetId=old.TargetId,Slot=old.Slot,Intent='Release'});return true end;return false end
 if self.ControlHolds[source] then return self.ControlHolds[source].Slot==(slot or self.ControlHolds[source].Slot)end
 if next(self.ControlHolds) then return false end
 local a=self.Model:attackPresentation(self:now(),slot);local v,c=self.Model.Vehicle,self.Model.Capture;if not a or a.Action~='Capture:Control' or a.WeaponId~='ArcLance' or a.Intent~='Hold' or not a.Enabled or self.Model.Panel or not v or not c then return false end
 self.ControlHolds[source]={TargetId=a.TargetId,Slot=a.Slot,Session=c.SessionId,VehicleId=v.VehicleId,Generation=v.Generation,Epoch=v.InputEpoch};self.LastControlAt=self:now();if self:_capture('Control',{TargetId=a.TargetId,Slot=a.Slot,Intent='Hold'})==false then self.ControlHolds[source]=nil;return false end;return true
end
function C:_stepControl()
 local c=self.Model.Capture;if not c or (c.Phase~='IDLE' and c.Phase~='AIM') or self.Model.Panel then if next(self.ControlHolds) then self:_releaseControl()end;return end
 if self:now()-self.LastControlAt<.125 then return end;self.LastControlAt=self:now()
 local v=self.Model.Vehicle
 for _,h in pairs(self.ControlHolds)do
  local actual=self.Model:attackPresentation(self:now(),h.Slot)
  if not v or h.Session~=c.SessionId or h.VehicleId~=v.VehicleId or h.Generation~=v.Generation or h.Epoch~=v.InputEpoch or not actual or not actual.Enabled or actual.Intent~='Hold' or actual.TargetId~=h.TargetId or actual.Slot~=h.Slot then self:_releaseControl();return end
  self:_capture('Control',{TargetId=h.TargetId,Slot=h.Slot,Intent='Hold'})
 end
end
function C:_setAxis(axis,value,source)if type(self.Actions.setHeldAxis)=='function' then self.Actions.setHeldAxis(axis,value,source)end end
function C:_releaseAll()
 self:_releaseChallenge()
 if next(self.TetherHolds) then table.clear(self.TetherHolds);if self:_tetherActive() then self:_capture("Reel",{Intent="Steady"})end end
 self.TetherPointer={};self.ControlPointer={};self:_releaseControl()
 for name,j in pairs(self.Joysticks)do if j.Input then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end
 for name,h in pairs(self.Held)do if h.Input then h.Input=nil;h.AimDepth=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end
end
function C:_touchAim()
 return self.LastContext=='Capture' and not self.TouchSteer and self.Model.Capture~=nil and self.Model.Capture.Phase=='AIM'
end
function C:_context()
 local mode=self.Model:mode();local ctx=if self.Model.Panel or mode=='Crash' or mode=='Recovery' then 'InteractionModal' elseif mode=='Capture' or mode=='Boss' then 'Capture' else 'Flight'
 local function activeMode(m)return m=='Flight' or m=='Combat' or m=='Capture' or m=='Boss' end
 -- AIM can end without leaving the vehicle's Capture context. Drop active
 -- contacts before the same stick and depth buttons change their meaning.
 local aiming=ctx=='Capture' and self.Model.Capture~=nil and self.Model.Capture.Phase=='AIM'
 if self.LastAiming~=nil and self.LastAiming~=aiming and ctx==self.LastContext then self:_releaseAll();self.TouchSteer=false end
 self.LastAiming=aiming
 if ctx~=self.LastContext or activeMode(mode)~=activeMode(self.LastMode) then self:_releaseAll();self.TouchSteer=false;if type(self.Actions.setContext)=='function' then self.Actions.setContext(ctx)end end;self.LastContext=ctx;self.LastMode=mode
 local enabled=self.Model.Panel==nil and mode~="Crash" and mode~="Recovery";if enabled~=self.LastInputEnabled then self.LastInputEnabled=enabled;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(enabled)end end
end
function C:_heldButton(name,axis,value)
 local b=self.Buttons[name].Object;local h:any={Axis=axis,Value=value};self.Held[name]=h
 self:_connect(b.InputBegan,function(i)if i.UserInputType~=Enum.UserInputType.Touch or self.Model.Panel or not b.Visible then return end;if h.Input then return end;h.Input=i;h.AimDepth=axis=='Heave' and self:_touchAim();if not h.AimDepth then self:_setAxis(axis,value,'Touch:'..name)end end)
end
function C:_joystick(name,right)
 local b=T.make('Frame',self.Root,{Name=name,Active=true,BackgroundColor3=P.Deep,BackgroundTransparency=.28,BorderSizePixel=0,ZIndex=4});T.round(b,99);T.edge(b,P.Foam,2,.16)
 local ic=T.icon(b,if right then 'Sonar' else 'Sub',P.White);ic.Position=UDim2.fromScale(.29,.29);ic.Size=UDim2.fromScale(.42,.42)
 local knob=T.make('Frame',b,{Name='Thumb',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.48,.48),BackgroundColor3=P.Foam,BackgroundTransparency=.18,BorderSizePixel=0,ZIndex=6});T.round(knob,99);T.edge(knob,P.White,1.5)
 local j:any={Object=b,Knob=knob,LegacyIcon=ic,Right=right,Axes=if right then {'Yaw','Pitch'} else {'Strafe','Surge'},X=0,Y=0};self.Joysticks[name]=j;self.Widgets[name]=b;Hud.StyleJoystick(j,T,right)
 local function update(i)
  local center=b.AbsolutePosition+b.AbsoluteSize*.5;local d=(Vector2.new(i.Position.X,i.Position.Y)-center)/math.max(1,b.AbsoluteSize.X*.38);if d.Magnitude>1 then d=d.Unit end
  j.X=if math.abs(d.X)<.10 then 0 else d.X;j.Y=if math.abs(d.Y)<.10 then 0 else -d.Y;knob.Position=UDim2.fromScale(.5+d.X*.32,.5+d.Y*.32)
  local capture=j.Right and self:_touchAim();if not capture then self:_setAxis(j.Axes[1],j.X,'Touch:'..name);self:_setAxis(j.Axes[2],j.Y,'Touch:'..name)end
 end
 self:_connect(b.InputBegan,function(i)if i.UserInputType==Enum.UserInputType.Touch and not j.Input and b.Visible and not self.Model.Panel then j.Input=i;update(i)end end)
 self:_connect(UIS.InputChanged,function(i)if j.Input==i then update(i)end end)
end
function C:_mapSnapshot()
 if not self.Live or not self.Model:mapAvailable() or type(self.Actions.getNavigationState)~='function' then return nil end
 local v=self.Model.Vehicle;local d=self.Actions.getNavigationState()
 if type(d)~='table' or d.WorldSessionId~=self.Model.SessionId or d.VehicleId~=v.VehicleId or d.Generation~=v.Generation or d.FrameId~=v.FrameId or d.ExpeditionId~=v.ExpeditionId or d.Phase~=v.Phase then return nil end
 return d
end
-- Chart suggestions reuse the hull validation and the manual waypoint commit.
function C:_destination()
 local state=self:_mapSnapshot()
 if not state then return nil end
 local m=self.Model;local now=self:now()
 local list=Journal.surveys(m,m.Research,now)
 local lock=nil
 local function candidate(pos,name,key)
  local ok,why=MapRules.ValidateWaypoint(self.WorldConfig,state,pos)
  if ok then return {Position=pos,Name=name,Key=key} end
  lock=lock or why
  return nil
 end
 if list and list.Live then
  for _,row in ipairs(list.Rows)do
   if row.Status=='Locked' and not lock then lock=row.Detail end
   if row.CanGuide then
    local site=m.Research.SitesById[row.Id]
    local pick=candidate(site.Position,row.Name,'Survey '..row.Id)
    if pick then return pick end
   end
  end
 end
 local event=Journal.eventView(m,m.WorldEvent,now)
 if event and event.Live and event.Live.Phase=='Active' then
  local pick=candidate(m.WorldEvent.Center,event.Live.Name,'Event '..m.WorldEvent.EventId)
  if pick then return pick end
 end
 return nil,lock
end
function C:_chartBody(rect)
 local h=if rect.H>=162 then 48 else 0
 if self.NextStop then
  self.NextStop.Object.Visible=h>0
  T.place(self.NextStop.Object,{X=0,Y=0,W=rect.W-80,H=44})
  self.StopClear.Object.Visible=h>0
  T.place(self.StopClear.Object,{X=rect.W-76,Y=0,W=76,H=44})
 end
 return {X=0,Y=h,W=rect.W,H=rect.H-h}
end
function C:_syncStop()
 if not self.NextStop then return end
 local pick,why=self:_destination()
 self.StopKey=pick and pick.Key
 local state=self:_mapSnapshot()
 local verb=if state and state.Waypoint then 'Replace' else 'Set'
 local prompt=if pick then verb..' · '..pick.Name..(if pick.Key:sub(1,5)=='Event' then ' · Live' else ' · Unfinished') else (if why then reason(why)..' · Journal' else 'Where next? · Journal')
 self.NextStop:set(prompt,true,'primary')
end
function C:_mapReady()return self:_mapSnapshot()~=nil end
function C:isMapOpen()return self.MapMiniOpen==true or self.Model.Panel=='Map'end
function C:_destroyMapChart()
 if self.MapChart then self.MapChart:Destroy();self.MapChart=nil;self.NextStop=nil;self.StopClear=nil;self.StopKey=nil end
end
function C:_hideMini()
 self.MapMiniOpen=false;self.MiniWasAutomatic=false;if self.MapMiniView then self.MapMiniView:SetVisible(false)end
end
function C:_autoMini()
 local v=self.Model.Vehicle
 return self.Layout and self.Layout.VoyageHud and self.Layout.MapMini~=nil and v~=nil and v.Phase=='Flight' and self.Model:mapAvailable()
end
function C:_ensureMini()
 if not self.MapMiniView then
  self.MapMiniView=Mini.new(self.Root,{Input=self.Input,WorldConfig=self.WorldConfig,ZIndex=5,OnExpand=function()return self:open('Map',true)end})
  self.HudTransparencyNodes=nil
  local chip=T.label(self.MapMiniView.Object,'',12,{Name='ActualMapKeyHint',Bold=true,Color=P.White,Z=24,X=Enum.TextXAlignment.Center});chip.Font=Enum.Font.GothamBlack;softHudText(chip);chip.BackgroundColor3=P.Deep;chip.BackgroundTransparency=.10;chip.AnchorPoint=Vector2.new(.5,1);chip.Position=UDim2.new(.5,0,1,-4);chip.Size=UDim2.fromOffset(32,17);chip.Active=false;chip.Selectable=false;chip.Interactable=false;chip.Visible=false;T.round(chip,4);self.MiniKey=chip
 end
 return self.MapMiniView
end
function C:toggleMap()
 if self.Model.Panel=='Map' then self:_hideMini();return self:open(nil,true)end
 if self.Model.Panel~=nil then return false end
 local snapshot=self:_mapSnapshot();if not snapshot then return false end
 -- Every valid live-flight mini opens the true chart directly. Ashore,
 -- voluntary map behavior is preserved.
 if self:_autoMini() or not self.Layout or not self.Layout.MapMini then return self:open('Map',true)end
 if self.MapMiniOpen then self:_hideMini();self:uiCue('UI.PanelClose');return true end
 self.MapMiniOpen=true;self:_updateMaps(snapshot,true);self:uiCue('UI.PanelOpen');return true
end
function C:_updateMaps(snapshot,sampled)
 if self.Model.Panel and self.Model.Panel~='Map' then
  if self.MapMiniView then self.MapMiniView:SetVisible(false)end
  return
 end
 if not sampled then snapshot=self:_mapSnapshot()end
 if not snapshot then
  self:_hideMini();if self.Model.Panel=='Map' then self:open(nil)end;return
 end
 if self.Model.Panel then
  if self.MapMiniView then self.MapMiniView:SetVisible(false)end
 elseif self.Layout and self.Layout.MapMini and (self:_autoMini() or self.MapMiniOpen and not self.MiniWasAutomatic) then
  local view=self:_ensureMini();local r=self.Layout.MapMini;local old=self.LastMiniRect
  if not old or r.X~=old.X or r.Y~=old.Y or r.W~=old.W or r.H~=old.H then view:SetRect(r);self.LastMiniRect=table.clone(r)end
  self.MapMiniOpen=true;self.MiniWasAutomatic=self:_autoMini()==true;view:SetVisible(true);view:Update(snapshot,T.reduced(self.Player,self.Settings));local p=self.Model.Private;local key=p and p.ControlBindings and p.ControlBindings.Map;local chip=self.MiniKey;local hasKey=self.Input=='Keyboard'and type(key)=='string'and #key<=10;if chip then show(chip,hasKey);if hasKey then local k=({LeftShift='SHIFT',RightShift='SHIFT',LeftControl='CTRL',RightControl='CTRL',Space='SPACE',Up='↑',Down='↓',Left='←',Right='→'})[key]or key;if chip.Text~=k then chip.Text=k;chip.Size=UDim2.fromOffset(math.clamp(7+#k*7,18,45),17)end end end
 elseif self.MapMiniOpen then self:_hideMini()end
 if self.Model.Panel=='Map' and self.MapChart then self.MapChart:Update(snapshot)
  if self:now()-(self.LastStop or -10)>=1 then self.LastStop=self:now();self:_syncStop() end
 end
end
function C:_create()
 local pg=self.Player:WaitForChild('PlayerGui');local old=pg:FindFirstChild('TempestTideV12UI');if old then old:Destroy()end
 -- A transparent noninteractive layer below the controls and route indicator.
 -- Four soft gradients affect outer edges only, blending at the corners.
 -- Full strength remains below 43% even at a double-layered corner. No center wash.
 local oldImpact=pg:FindFirstChild('TempestTideV12Impact');if oldImpact then oldImpact:Destroy()end
 self.ImpactScreen=T.make('ScreenGui',pg,{Name='TempestTideV12Impact',Enabled=false,ScreenInsets=Enum.ScreenInsets.DeviceSafeInsets,SafeAreaCompatibility=Enum.SafeAreaCompatibility.None,ClipToDeviceSafeArea=true,DisplayOrder=26,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Global})
 self.ImpactEdges={}
 for _,d in ipairs({{'Top',0,0,1,.12,90},{'Bottom',0,.88,1,.12,270},{'Left',0,0,.09,1,0},{'Right',.91,0,.09,1,180}})do
  local edge=T.make('Frame',self.ImpactScreen,{Name=d[1],Position=UDim2.fromScale(d[2],d[3]),Size=UDim2.fromScale(d[4],d[5]),BackgroundColor3=impactColors.Hull,BackgroundTransparency=1,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false})
  T.make('UIGradient',edge,{Rotation=d[6],Color=ColorSequence.new(Color3.new(1,1,1)),Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.42,.36),NumberSequenceKeypoint.new(1,1)})})
  table.insert(self.ImpactEdges,edge)
 end
 self.Screen=T.make('ScreenGui',pg,{Name='TempestTideV12UI',ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets,SafeAreaCompatibility=Enum.SafeAreaCompatibility.None,ClipToDeviceSafeArea=true,DisplayOrder=28,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Global})
 -- Lazy, optional local presenter. Real verified static atlas availability
 -- is separate from private Studio-only EditableImage opt-in; absent,
 -- failed or late assets must not delay UI start or hide native artwork.
 if self.Templates or self.AllowLocalHudRasterQA then
  local ok,provider=pcall(function()
   local Raster=require(script.Parent.HudRasterPreview)
   return Raster.new({Root=self.Screen,Now=function()return self:now()end,AllowLocalQA=self.AllowLocalHudRasterQA,TemplatesProvider=if self.Templates then function()return self.Templates end else nil})
  end)
  if ok and provider and Hud.BindPrivateRasterProvider(self.Screen,provider)then self.HudRaster=provider
  elseif ok and provider and type(provider.Destroy)=='function'then provider:Destroy()end
 end
 self.HudTransparencyNodes=nil
 self.Root=T.make('Frame',self.Screen,{Name='HUD',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),Active=false})
 self.DockReceiptView=DockCard.new(self.Root,{GoAquarium=function(plot,id)local current=self.DockReceipts:view(self.Model);if current and current.ReceiptId==id and current.PlotId==plot and not self.Model.Panel then
   local receipt=self.DockReceipts.Current
   local ids={}
   for _,key in ipairs(receipt.UnloadedIds)do ids[key]=true end
   self.TripFilter=ids
   if self:open('Inventory',true) then self.DockReceipts:dismiss();self:_render() else self.TripFilter=nil end
  end end,Dismiss=function(id)local current=self.DockReceipts:view(self.Model);if current and current.ReceiptId==id then self.DockReceipts:dismiss();self:_render();self:uiCue('UI.Select')end end})

 local objective=self:_button('Objective','OBJECTIVES','hud','Quest',function()self:_openObjective()end);objective.Text.TextSize=12
 local w=self:_panel('Wallet','hud');T.instrumentLabel(w);self.WalletEdge=w:FindFirstChildOfClass('UIStroke');local ic=T.icon(w,'Coin',P.Gold);self.WalletCoin=ic;ic.Position=UDim2.fromOffset(6,8);ic.Size=UDim2.fromOffset(28,28);self.WalletText=T.label(w,'—',19,{Bold=true,Color=P.HudText});self.WalletText.TextStrokeColor3=P.Outline;self.WalletText.Font=Enum.Font.GothamBlack;self.WalletText.TextStrokeTransparency=.08;self.WalletText.Position=UDim2.fromOffset(36,3);self.WalletText.Size=UDim2.new(1,-40,1,-6);self.WalletRate=T.label(w,'',12,{Bold=true,Color=P.Mint});self.WalletRate.TextStrokeColor3=P.Outline;self.WalletRate.TextStrokeTransparency=.06;self.WalletRate.Position=UDim2.fromOffset(36,25);self.WalletRate.Size=UDim2.new(1,-40,0,15);self.WalletRate.Visible=false
 self:_button('Journal','JOURNAL','hud','Quest',function()self:open('Quests',true)end);self:_button('Cargo','CARGO','hud','Cargo',function()self:open('Inventory',true)end);self:_button('Index','INDEX','hud','Index',function()local v=self.Model.Vehicle;self:open(if not (self.Layout and self.Layout.VoyageHud) and v and (v.Phase=='Flight' or v.Phase=='Capture') then 'Inventory' else 'Index',true)end);self:_button('More','','hud','More',function()self:open('More',true)end);self:_button('Map','','hud','Map',function()self:toggleMap()end);local flightMenu=self:_button('FlightMenu','MENU','hud',nil,function()local v,c=self.Model.Vehicle,self.Model.Capture;if self.Layout and self.Layout.Touch and v and v.Phase=='Flight'and(not c or(c.Phase=='IDLE'or c.Phase=='RESULT'or c.Phase=='MISSED')and not c.Hold and not c.Saving)and not self.Model.Panel then self:open('More',true)end end);flightMenu.Text.Font=Enum.Font.GothamBlack;softHudButton(flightMenu)
 local region=self:_panel('Region','dark');T.instrumentLabel(region);self.RegionText=T.label(region,'THE HARBOR',16,{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center});self.RegionText.TextStrokeColor3=P.Outline;self.RegionText.TextStrokeTransparency=.13;self.RegionText.Size=UDim2.new(1,-12,1,-4);self.RegionText.Position=UDim2.fromOffset(6,2)
 local target=self:_panel('Target','hud');self.TargetEdge=target:FindFirstChildOfClass('UIStroke');self.TargetInset=target:FindFirstChild('InsetRim');self.TargetName=rectText(target,'',17,12,3,12,24,{Bold=true,Color=P.HudText});self.TargetNote=rectText(target,'',13,12,26,12,26,{Color=P.HudMuted});self.TargetName.TextStrokeColor3=P.Outline;self.TargetName.TextStrokeTransparency=.15;self.TargetNote.TextStrokeColor3=P.Outline;self.TargetNote.TextStrokeTransparency=.25
 self.CaptureCountdown=T.label(target,'',19,{Bold=true,Color=P.Gold,X=Enum.TextXAlignment.Right});self.CaptureCountdown.Position=UDim2.new(1,-72,0,3);self.CaptureCountdown.Size=UDim2.fromOffset(60,27);self.CaptureCountdown.Visible=false
 self.CaptureTime=T.bar(target,'CaptureTime',P.Gold,4);self.CaptureTime.Object.Position=UDim2.new(0,12,1,-6);self.CaptureTime.Object.Size=UDim2.new(1,-24,0,4);self.CaptureTime.Object.Visible=false
 self.Guard=T.bar(target,'Guard',P.Teal,7);self.Guard.Object.Position=UDim2.new(0,12,1,-14);self.Guard.Object.Size=UDim2.new(.63,-14,0,7);self.Stagger=T.bar(target,'Stagger',P.Gold,7);self.Stagger.Object.Position=UDim2.new(.63,3,1,-14);self.Stagger.Object.Size=UDim2.new(.37,-15,0,7)
 -- Compact, conditional skill instrument. Neutral marker and independent
 -- progress/time strips use shape and labels as well as color.
 self.HudChallenge=Hud.CreateChallenge(self.Root,T);self.Widgets.Challenge=self.HudChallenge.Object
 for _,key in ipairs({'ChallengeTrack','ChallengeBand','ChallengeBandRim','ChallengeMarker','ChallengeProgress','ChallengeProgressLabel'})do self[key]=self.HudChallenge[key]end
 local n=self:_panel('Notice','hud');self.NoticeTitle=rectText(n,'',16,12,5,12,22,{Bold=true,Color=P.HudText});self.NoticeBody=rectText(n,'',13,12,26,12,28,{Color=P.HudMuted,Wrap=true});self.NoticeSeal=T.receiptSeal(n,'RewardSeal');self.NoticeSeal.Object.Position=UDim2.fromOffset(8,12);self.NoticeSeal.Object.Size=UDim2.fromOffset(32,32);self.OfflineRegister=T.button(n,'OfflineRegister','REGISTER','gold',nil,function()self:_offlineRegister()end);self.OfflineRegister.Object.Position=UDim2.new(1,-112,0,6);self.OfflineRegister.Object.Size=UDim2.fromOffset(104,44);self.OfflineRegister.Object.Visible=false;self.OfflineRegister.Text.TextSize=14
 -- Transparent survival/cargo instruments: the component owns three
 -- separate colored bars, real numeric values, and no enclosing frame.
 local status=Hud.CreateStatus(self.Root,T);self.HudStatus=status
 self.Widgets.Status=status.Status;self.Widgets.Pods=status.Pods
 for _,key in ipairs({'Hull','Shield','HullRim','ShieldRim','HullLabel','HullNumber','ShieldLabel','ShieldNumber','PodText'})do self[key]=status[key]end
 self:_button('Primary','SCAN','primary','Sonar',function()if self:now()>(self.SuppressPrimaryUntil or -1) then self:_activatePrimary()end end);self:_button('Secondary','EXIT','hud','Close',function()if self:now()<=(self.SuppressSecondaryUntil or -1) or self:_tetherActive() then return elseif self:_challengeActive() then self:cancelChallenge() elseif self.LastContext=='Capture' then self:_capture('Cancel',{})else self:invoke('ReLevel')end end)
 self.TetherPointer={};self.ControlPointer={}
 local attack=self:_button('Attack','ATTACK','primary','Ability',function()if self:now()>(self.SuppressAttackUntil or -1) then self:attackAction()end end)
 self:_connect(attack.Object.InputBegan,function(i)
  if i.UserInputType~=Enum.UserInputType.Touch and i.UserInputType~=Enum.UserInputType.MouseButton1 then return end
  if self.AttackPointerHeld[i] or not attack.Object.Visible or self.Model.Panel then return end
  local a=self.Model:attackPresentation(self:now());local v=self.Model.Vehicle;self.AttackPointerHeld[i]={Session=self.Model.SessionId,Trip=v and v.ExpeditionId,VehicleId=v and v.VehicleId,Generation=v and v.Generation,Epoch=v and v.InputEpoch,Phase=self.Model.Capture and self.Model.Capture.Phase,TargetId=a and a.TargetId,Slot=a and a.Slot,WeaponId=a and a.WeaponId,Enabled=a and a.Enabled==true}
  if a and a.Enabled and a.Intent=='Hold' then
   self.AttackPointerSerial=(self.AttackPointerSerial or 0)+1;local source='Pointer:Attack:'..self.AttackPointerSerial
   if self:attackIntent(true,source)then self.ControlPointer[i]=source;self.SuppressAttackUntil=self:now()+.20 end
  end
 end)
 for _,pair in ipairs({{'Primary','Pull'},{'Secondary','Ease'}})do local button=self.Buttons[pair[1]].Object;local intent=pair[2]
  self:_connect(button.InputBegan,function(i)if i.UserInputType==Enum.UserInputType.Touch or i.UserInputType==Enum.UserInputType.MouseButton1 then if intent=='Pull' then if self.PrimaryPointerHeld[i] then return end;local presented=self.PrimaryPresentation;local v=self.Model.Vehicle;self.PrimaryPointerHeld[i]={Phase=self.Model.Capture and self.Model.Capture.Phase,Session=self.Model.SessionId,Trip=v and v.ExpeditionId,VehicleId=v and v.VehicleId,Generation=v and v.Generation,Epoch=v and v.InputEpoch,Action=presented and presented.Action,TargetId=presented and presented.TargetId}end;if intent=='Pull' and self:_challengeActive() then if not self.ChallengePointer[i] then self.ChallengePointerSerial=(self.ChallengePointerSerial or 0)+1;local source='Pointer:Challenge:'..self.ChallengePointerSerial;if self:challengeIntent(true,source) then self.ChallengePointer[i]=source;self.SuppressPrimaryUntil=self:now()+.20 end end;return elseif self:_tetherActive() then local source='Pointer:'..intent;self.TetherPointer[i]=source;if intent=='Pull' then self.SuppressPrimaryUntil=self:now()+.20 else self.SuppressSecondaryUntil=self:now()+.20 end;self:tetherIntent(intent,true,source)elseif intent=='Pull' and self.PrimaryPresentation and self.PrimaryPresentation.Action=='Capture:Control' and self:controlIntent(true,'Pointer:Control') then self.ControlPointer[i]='Pointer:Control';self.SuppressPrimaryUntil=self:now()+.20 end end end)
 end
 self:_button('Sonar','SCAN','hud','Sonar',function()local d=self.Model:sonarPresentation(self:now());if d and d.Enabled then self:_capture('Sonar',{})end end);self:_button('Ability','ABILITY','hud','Ability',function()local d=self.Model:abilityPresentation(self:now());if d and d.Enabled and type(self.Actions.useAbility)=='function' then self.Actions.useAbility()end end)
 for i=1,2 do
  local button=self:_button('Weapon'..i,'ATTACK '..i,'hud','Weapon'..i,function()
   if self.Layout and self.Layout.DirectAttacks then local a=self.Model:attackPresentation(self:now(),i);if self:now()>(self.SuppressWeaponUntil[i]or -1)and a and a.Enabled and a.Intent=='Tap'then self:gadgetIntent(i,true,'Activate:Slot'..i)end
   else self:selectControlSlot(i)end
  end)
  self:_connect(button.Object.InputBegan,function(input)
   if not self.Layout or not self.Layout.DirectAttacks or (input.UserInputType~=Enum.UserInputType.Touch and input.UserInputType~=Enum.UserInputType.MouseButton1)or self.AttackPointerHeld[input]or not button.Object.Visible or self.Model.Panel then return end
   local a=self.Model:attackPresentation(self:now(),i);local v=self.Model.Vehicle;self.AttackPointerHeld[input]={RequestedSlot=i,Session=self.Model.SessionId,Trip=v and v.ExpeditionId,VehicleId=v and v.VehicleId,Generation=v and v.Generation,Epoch=v and v.InputEpoch,Phase=self.Model.Capture and self.Model.Capture.Phase,TargetId=a and a.TargetId,Slot=a and a.Slot,WeaponId=a and a.WeaponId,Enabled=a and a.Enabled==true}
   if a and a.Enabled and a.Intent=='Hold'then self.AttackPointerSerial=(self.AttackPointerSerial or 0)+1;local source='Pointer:Gadget:'..i..':'..self.AttackPointerSerial;if self:gadgetIntent(i,true,source)then self.ControlPointer[input]=source;self.SuppressWeaponUntil[i]=self:now()+.20 end end
  end)
 end
 self:_button('Rise','RISE','dark','Up');self:_button('Dive','DIVE','dark','Down');self:_button('RollLeft','L ROLL','dark','RollLeft');self:_button('RollRight','R ROLL','dark','RollRight')
 self:_button('AimToggle','AIM','hud','Sonar',function()self:_releaseAll();self.TouchSteer=not self.TouchSteer;self:_render();self:uiCue('UI.Select')end)
 self:_heldButton('Rise','Heave',1);self:_heldButton('Dive','Heave',-1);self:_heldButton('RollLeft','Roll',-1);self:_heldButton('RollRight','Roll',1);self:_joystick('LeftStick',false);self:_joystick('RightStick',true)
 local hint=self:_panel('LeftHint','dark');self.HintText=T.label(hint,'',12,{Wrap=true,Color=P.White,X=Enum.TextXAlignment.Center});self.HintText.Size=UDim2.new(1,-14,1,-6);self.HintText.Position=UDim2.fromOffset(7,3)
 for _,pair in ipairs({{'Build','BUILDER','Build'},{'Animals','ANIMALS','Fish'},{'Supplies','SUPPLIES','Supplies'},{'Manage','MANAGE','Manage'}})do local name=pair[1];self:_button(name,pair[2],'hud',pair[3],function()if name=='Build' then if type(self.Actions.guideStation)=='function' then self.Actions.guideStation('Merchant','AquariumContractor')end else self:open(name,true)end end)end
 self:_button('PlotDirectory','HARBOR','hud','Home',function()self:open('Plots',true)end);self:_button('Quickbar','MERCHANTS','hud','Hangar',function()self:open('Merchants',true)end)
 local visitor=self:_panel('Visitor','hud');T.instrumentLabel(visitor);self.VisitorText=T.label(visitor,'',15,{Bold=true,Wrap=true,Color=P.HudText});self.VisitorText.TextStrokeColor3=P.Outline;self.VisitorText.TextStrokeTransparency=.13;self.VisitorText.Position=UDim2.fromOffset(12,4);self.VisitorText.Size=UDim2.new(1,-24,1,-8)
 self:_button('VisitBack','VIEW EXHIBITS','hud','Fish',function()self:open('Visit',true)end)
 -- A center aim mark indicates capture context only. Exact 3D aim volume
 -- and target ray are drawn by the real capture controller.
 local aim=T.make('Frame',self.Root,{Name='Reticle',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=3});self.Widgets.Reticle=aim
 for i=0,3 do local pivot=T.make('Frame',aim,{BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Rotation=i*90,ZIndex=3});local mark=T.make('Frame',pivot,{BackgroundColor3=P.White,BorderSizePixel=0,Position=UDim2.fromScale(.4,.03),Size=UDim2.fromScale(.2,.035),ZIndex=4});T.round(mark,3);T.edge(mark,P.Deep,1,.2)end
 local dot=T.make('Frame',aim,{BackgroundColor3=P.Foam,BorderSizePixel=0,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(5,5),ZIndex=4});T.round(dot,99)
 self.HudKeys={}
 for _,key in ipairs({'Map','Attack','Primary','Secondary','Weapon1','Weapon2','Sonar','Ability'})do
  local parent=self.Buttons[key].Object;local chip=T.label(parent,'',10,{Name='ActualKeyHint',Bold=true,Color=P.White,Z=9,X=Enum.TextXAlignment.Center});chip.BackgroundColor3=P.Outline;chip.BackgroundTransparency=.10;chip.BorderSizePixel=0;softHudText(chip);chip.Active=false;chip.Selectable=false;chip.Interactable=false;chip.Visible=false;T.round(chip,4);self.HudKeys[key]=chip
 end
 self.TutorialPointer=T.make('Frame',self.Root,{Name='TutorialPointer',Visible=false,Active=false,BackgroundTransparency=1,BorderSizePixel=0,ZIndex=9})
 self.TutorialArrowText=T.label(self.TutorialPointer,'',12,{Bold=true,Color=P.Gold,X=Enum.TextXAlignment.Center,Z=10});self.TutorialArrowText.Size=UDim2.new(1,0,0,17);self.TutorialArrowText.TextStrokeColor3=P.Deep;self.TutorialArrowText.TextStrokeTransparency=.12
 self.TutorialFallback=T.label(self.TutorialPointer,'›',29,{Bold=true,Color=P.Gold,Z=12,X=Enum.TextXAlignment.Center});self.TutorialFallback.Visible=false;self.TutorialFallback.Size=UDim2.fromScale(1,1);self.TutorialFallback.TextStrokeColor3=P.Deep;self.TutorialFallback.TextStrokeTransparency=.04
 self.ArrowMark=T.make('Frame',self.TutorialPointer,{Name='Chevron',BackgroundTransparency=1,Size=UDim2.fromOffset(24,16),ZIndex=10});for i=1,2 do local line=T.make('Frame',self.ArrowMark,{BackgroundColor3=P.Gold,BorderSizePixel=0,Position=UDim2.fromOffset(if i==1 then 2 else 10,5),Size=UDim2.fromOffset(13,4),Rotation=if i==1 then 40 else -40,ZIndex=11});T.round(line,2);T.edge(line,P.Deep,1,.25)end
 -- A genuinely crashed vehicle stays visible while its server-driven sink
 -- plays. Only a small recovery caption and very light vignette are shown.
 self.CrashLayer=T.make('Frame',self.Screen,{Name='CrashRecovery',Visible=false,Active=true,BackgroundColor3=P.Deep,BackgroundTransparency=.80,BorderSizePixel=0,Size=UDim2.fromScale(1,1),ZIndex=20})
 self.CrashCaption=T.make('Frame',self.CrashLayer,{Name='CrashCaption',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=21})
 self.CrashTitle=T.label(self.CrashCaption,'Your submarine crashed',26,{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center,Z=22,Wrap=true});self.CrashTitle.Size=UDim2.new(1,0,0,48);self.CrashTitle.TextStrokeColor3=P.Deep;self.CrashTitle.TextStrokeTransparency=.06
 self.CrashNote=T.label(self.CrashCaption,'Returning to harbor…',14,{Color=P.HudText,X=Enum.TextXAlignment.Center,Z=22});self.CrashNote.Position=UDim2.fromOffset(0,49);self.CrashNote.Size=UDim2.new(1,0,0,24);self.CrashNote.TextStrokeColor3=P.Deep;self.CrashNote.TextStrokeTransparency=.1
 local accent=T.make('Frame',self.CrashCaption,{BackgroundColor3=P.Coral,BorderSizePixel=0,Position=UDim2.new(.5,-24,0,79),Size=UDim2.fromOffset(48,3),ZIndex=22});T.round(accent,2)
 -- Recovery decisions live in the owner's durable profile, not the
 -- temporary carrier snapshot. The actual server quote gates both buttons.
 self.RecoveryPanel=T.panel(self.CrashLayer,'CargoRecovery','solid');self.RecoveryPanel.Visible=false;self.RecoveryPanel.ZIndex=21;self.RecoveryPanel.BackgroundTransparency=0
 self.RecoveryTitle=T.label(self.RecoveryPanel,'Your submarine crashed',23,{Bold=true,Color=P.Ink,Wrap=true,X=Enum.TextXAlignment.Center,Z=23});self.RecoveryTitle.Position=UDim2.fromOffset(10,7);self.RecoveryTitle.Size=UDim2.new(1,-20,0,42)
 self.RecoveryText=T.label(self.RecoveryPanel,'Checking cargo…',14,{Color=P.Muted,Wrap=true,X=Enum.TextXAlignment.Center,Z=23});self.RecoveryText.Position=UDim2.fromOffset(12,51);self.RecoveryText.Size=UDim2.new(1,-24,0,50)
 self.RecoverButton=T.button(self.RecoveryPanel,'RecoverCargo','RECOVER','gold',nil,function()self:resolveCrashRecovery(true)end);self.RecoverButton.Object.ZIndex=24;self.RecoverButton.Text.ZIndex=25
 self.LeaveButton=T.button(self.RecoveryPanel,'LeaveCargo','LEAVE CARGO','paper',nil,function()self:resolveCrashRecovery(false)end);self.LeaveButton.Object.ZIndex=24;self.LeaveButton.Text.ZIndex=25
 self.RecoveryRetry=T.button(self.RecoveryPanel,'RetryRecovery','RETRY SAME REQUEST','paper',nil,function()self:retryOwner()end);self.RecoveryRetry.Object.ZIndex=24;self.RecoveryRetry.Text.ZIndex=25
 self.RecoveryRefresh=T.button(self.RecoveryPanel,'RefreshRecovery','CHECK STATUS','paper',nil,function()self:refreshRecovery()end);self.RecoveryRefresh.Object.ZIndex=24;self.RecoveryRefresh.Text.ZIndex=25
 self.ModalLayer=T.make('Frame',self.Screen,{Name='InteractionModal',Visible=false,Active=true,BackgroundColor3=P.Shadow,BackgroundTransparency=.38,Size=UDim2.fromScale(1,1),BorderSizePixel=0,ZIndex=10});self.Modal=T.panel(self.ModalLayer,'Dialog','solid');self.Modal.ZIndex=11
 self.ModalHeader=T.panel(self.Modal,'Header','dark');self.ModalHeader.ZIndex=12;self.ModalHeader.BackgroundTransparency=0;self.ModalHeader.Size=UDim2.new(1,0,0,54);self.ModalHeadingIcon=T.icon(self.ModalHeader,'Quest',P.Gold);self.ModalHeadingIcon.Position=UDim2.fromOffset(13,11);self.ModalHeadingIcon.Size=UDim2.fromOffset(31,31);self.ModalTitle=T.label(self.Modal,'',24,{Bold=true,Z=17,Color=P.White});self.ModalTitle.Font=Enum.Font.GothamBlack;self.ModalTitle.TextStrokeTransparency=.05;self.ModalFeedback=T.panel(self.Modal,'ActualReceipt');self.ModalFeedback.ZIndex=14;self.ModalFeedback.Visible=false;self.ModalFeedbackTitle=rectText(self.ModalFeedback,'',15,12,3,12,22,{Bold=true,Z=16});self.ModalFeedbackBody=rectText(self.ModalFeedback,'',12,12,24,12,24,{Color=P.Muted,Wrap=true,Z=16});self.ModalSeal=T.receiptSeal(self.ModalFeedback,'ModalRewardSeal');self.ModalSeal.Object.Position=UDim2.fromOffset(8,9);self.ModalSeal.Object.Size=UDim2.fromOffset(32,32);self.Close=T.button(self.Modal,'Back','','danger','Close',function()self:open(nil,true)end);local closeShift=14-self.Close.Object.ZIndex;self.Close.Object.ZIndex=14;for _,d in ipairs(self.Close.Object:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=closeShift end end;self.Close.Text.Visible=false;self.Close.Icon.AnchorPoint=Vector2.new(.5,.5);self.Close.Icon.Position=UDim2.fromScale(.5,.5);self.Close.Icon.Size=UDim2.fromOffset(28,28)
 self.ChartMenu=T.button(self.Modal,'ChartMenu','MENU','hud',nil,function()if self.Model.Panel=='Map' and self:_mapReady()then self:open('More',true)end end);local delta=14-self.ChartMenu.Object.ZIndex;self.ChartMenu.Object.ZIndex=14;for _,child in ipairs(self.ChartMenu.Object:GetDescendants())do if child:IsA('GuiObject')then child.ZIndex+=delta end end;self.ChartMenu.Text.Font=Enum.Font.GothamBlack;softHudButton(self.ChartMenu);self.ChartMenu.Text.TextSize=14;self.ChartMenu.Object.Visible=false
end
function C:_giantCargo()
 local c,p=self.Model.Capture,self.Model.Private;local cap=if c and finite(c.LargePodCapacity) then c.LargePodCapacity else p and p.LargePodCapacity
 return finite(cap) and cap>0
end
function C:_statusExtra()return T.textExtra()+math.floor((math.clamp(self.Settings.HudScale or 1,1,1.15)-1)*14+.5)end
function C:_layout()
 if not self.Root then return end;local camera=self.World.CurrentCamera;local size=self.Root.AbsoluteSize;local inset={}
 if size.X<=0 or size.Y<=0 then local full=camera and camera.ViewportSize or Vector2.new(1280,720);local a,b=Gui:GetGuiInset();size=full-a-b end;local mode=self.Model:mode();local m=L.layout(size.X,size.Y,inset,self.Input,mode,{Challenge=self:_challengeActive()==true,GiantCargo=self:_giantCargo()})
 self.Layout=m;local flying=mode=='Flight'or mode=='Combat'or mode=='Capture'or mode=='Boss';if m.Recovery then T.place(self.RecoveryPanel,m.Recovery);local h=m.Recovery.H;self.RecoverButton.Object.Position=UDim2.new(.5,-math.floor(m.Recovery.W*.45),1,-104);self.RecoverButton.Object.Size=UDim2.new(.90,0,0,46);self.LeaveButton.Object.Position=UDim2.new(.5,-math.floor(m.Recovery.W*.45),1,-52);self.LeaveButton.Object.Size=UDim2.new(.90,0,0,44);self.RecoveryRetry.Object.Position=self.LeaveButton.Object.Position;self.RecoveryRetry.Object.Size=self.LeaveButton.Object.Size;self.RecoveryRefresh.Object.Position=self.RecoverButton.Object.Position;self.RecoveryRefresh.Object.Size=self.RecoverButton.Object.Size;self.RecoveryText.Size=UDim2.new(1,-24,0,math.max(24,h-163))end;if m.Crash then T.place(self.CrashCaption,m.Crash);self.CrashTitle.TextSize=if m.Crash.W<340 then 21 else 26 end;local exhibitCount=0;for _ in pairs(self.Model.ViewedPlot and self.Model.ViewedPlot.Tanks or {})do exhibitCount+=1 end;local tutorial=self.Model:tutorial();local baitView=if self.Model.Panel=='Bait' then self.Model:lureState(self:now()) else nil;local shortTutorial=self.Model.Panel=="Animals" and tutorial and (tutorial.Id=="Choose" or (tutorial.Id=="Income" and tutorial.Target=="OwnAquarium")) and self.Model.Context.NearTankId and not self.ShowFullAnimals;self.ModalLayout=L.modal(size.X,size.Y,inset,self.Model.Panel,{Touch=self.Input=='Touch' or (UIS.TouchEnabled==true and size.X>size.Y*1.1 and size.Y<520),MapAspect=self.MapAspect,ChartMenu=flying,Exhibits=exhibitCount,CompactTutorial=shortTutorial,BaitRecipes=baitView and #baitView.Recipes or nil,BaitExtra=T.textExtra(),SelectedOwned=self.Model.Private~=nil and self.Model.Private.OwnedFrames~=nil and self.Model.Private.OwnedFrames[self.Model.SelectedFrame]~=nil});for key,w in pairs(self.Widgets)do local r=m[key] or (m.Tabs and m.Tabs[key]);if r then T.place(w,r)end end
 for _,pair in ipairs({{self.TargetName,.15,P.Outline},{self.TargetNote,.25,P.Outline},{self.NoticeTitle,.24,P.Outline},{self.NoticeBody,.72,P.Outline},{self.TutorialArrowText,.12,P.Deep},{self.TutorialFallback,.04,P.Deep}})do local label=pair[1];if label then if flying then softHudText(label)else label.TextStrokeColor3=pair[3];label.TextStrokeTransparency=pair[2]end end end
 softHudText(self.WalletText);softHudText(self.WalletRate)
 if m.FlightMenu then self.Buttons.FlightMenu.Text.TextSize=if m.FlightMenu.W>=70 then 15 else 11 end
 if self.ChartMenu then local r=self.ModalLayout.ChartMenu;show(self.ChartMenu.Object,self.Model.Panel=='Map' and r~=nil);if r then T.place(self.ChartMenu.Object,r)end end
 -- Wider buttons have horizontal pictograms and typography; compact controls
 -- retain a stacked, thumb-size icon/short-label arrangement.
 if self.HudStatus then self.HudStatus:layout(m.Status,m.Pods,self:_statusExtra())end;if self.HudChallenge and m.Challenge then self.HudChallenge:layout(m.Challenge,self:_statusExtra())end
 local uniform={Attack=true,Primary=true,Secondary=true,Weapon1=true,Weapon2=true,Sonar=true,Ability=true,AimToggle=true}
 local roles={Attack='Attack',Primary='Capture',Secondary='Secondary',Weapon1='Tool',Weapon2='Tool',Sonar='Tool',Ability='Tool',AimToggle='Tool',Rise='Secondary',Dive='Secondary',RollLeft='Secondary',RollRight='Secondary',Journal='Nav',Cargo='Nav',Index='Nav',Map='Nav',More='Nav'}
 for key,b in pairs(self.Buttons)do local r=m[key] or (m.Tabs and m.Tabs[key]);if not m.VoyageHud and b.HudVisual and type(Hud.ResetAction)=='function' then Hud.ResetAction(b)end;if r and b.Icon then
  if m.VoyageHud and roles[key] then
   show(b.Text,key~='More' and key~='Map');Hud.StyleAction(b,T,if m.DirectAttacks and(key=='Weapon1'or key=='Weapon2')then 'Attack'else roles[key],r,m.UniformActions==true and uniform[key]==true and not(m.Challenge and (key=='Primary'or key=='Secondary')))
  elseif key=='More' or key=='Map' then b.Icon.Position=UDim2.new(.5,-14,.5,-14);b.Icon.Size=UDim2.fromOffset(28,28);b.Text.Visible=false
  elseif key=='Primary' and r.W>=122 then
   b.Icon.Position=UDim2.new(0,9,.5,-16);b.Icon.Size=UDim2.fromOffset(32,32)
   b.Text.Position=UDim2.fromOffset(46,2);b.Text.Size=UDim2.new(1,-52,1,-4);b.Text.TextSize=if r.W>=165 then 19 else 16;b.Text.TextXAlignment=Enum.TextXAlignment.Center
  elseif r.W>=106 and r.H<=52 then b.Icon.Position=UDim2.new(0,10,.5,-13);b.Icon.Size=UDim2.fromOffset(26,26);b.Text.Position=UDim2.fromOffset(41,2);b.Text.Size=UDim2.new(1,-48,1,-4);b.Text.TextSize=14;b.Text.TextXAlignment=Enum.TextXAlignment.Left
  else
   b.Icon.Position=UDim2.new(.5,-13,0,4);b.Icon.Size=UDim2.fromOffset(26,26);b.Text.Position=UDim2.new(0,3,0,27);b.Text.Size=UDim2.new(1,-6,1,-29);b.Text.TextSize=if key=='Primary' then 15 else 12;b.Text.TextXAlignment=Enum.TextXAlignment.Center
  end
 end end
 T.place(self.Modal,self.ModalLayout.Panel);T.place(self.ModalTitle,self.ModalLayout.Title);T.place(self.Close.Object,self.ModalLayout.Close)
end
function C:_openObjective()
 -- Objective buttons name a specific tutorial goal. The independent
 -- contextual Talk/Interact button may legitimately refer to a nearby
 -- merchant, but an objective must never dispatch that unrelated action.
 local m=self.Model;local tutorial=m:tutorial();local mode=m:mode();local p,v,c=m.Private,m.Vehicle,m.Capture
 if m.Panel or mode=="Crash"or mode=="Recovery"then return false end
 local function go(kind,id)
  if type(self.Actions.guideStation)=='function' and self.Actions.guideStation(kind,id)==true then return true end
  self:notify('Marker unavailable','Wait for your harbor to finish loading.','info');return false
 end
 local function merchant(id)
  if m:nearMerchant(id)then return self:requestMerchant(id)end
  return go('Merchant',id)
 end
 local function board()
  if not v or v.Phase~='Docked'or v.DockBusy==true or mode=='Recovery'or mode=='Crash'then return false end
  if v.CanBoard==true then return self:invoke('Board')end
  if v.BoardReason=='EquippedVisualUnavailable'then self:notify('EQUIPMENT LOADING',reason(v.BoardReason),'info');return false end
  return go('Board')
 end
 local function aquarium()
  if not p then return false end
  if mode~='Aquarium'then return self:visit(p.PlotId)end
  local tank=m:firstCompatibleTank(self.Catalog)
  if tank and m.Context.NearTankId~=tank then return go('Tank',tank)end
  local a=m:primary(self:now())
  if a.Enabled and a.Action=='Panel:Animals'then return self:_primary()end
  return self:open('Animals',true)
 end
 local function register()
  local a=m:primary(self:now())
  if mode=='Aquarium'and m.Context.NearRegister==true and a.Action=='Owner:CollectIncome'and a.Enabled then return self:_primary()end
  return go('Register')
 end
 if tutorial then
  if tutorial.Explore then return self:open('Research',true) end
  if tutorial.Target=='BoardingPoint' and v and v.Phase=='Docked' and (p.PodCount or 0)>0 then return false end
  local goal=m:dockObjective()
  if goal then
   if not goal.Enabled then return false end
   if goal.Action=='Merchant:Open' then return self:requestMerchant(goal.TargetId) end
   if goal.Action=='Guide:Merchant' then return go('Merchant',goal.TargetId) end
   return board()
  end
  local guidance=m:guidance(self.Input,self:now(),self.Catalog)
  if guidance and guidance.Widget=='Objective' and guidance.Text=='CLAIM REWARD' then return self:open('Quests',true)end
  if guidance and guidance.ReviewId then
   -- Show the normal specimen detail. Only an explicit sale can open confirmation.
   self.AnimalTankFilter=nil;self.AnimalAcceptTank=nil;self.AnimalFilterMenu=nil
   self.AnimalSearch=nil;self.AnimalFilter='Stored';self.AnimalSpecies='All';self.AnimalWater='All';self.AnimalRarity='All'
   self.ShowFullAnimals=true;self.SaleConfirm=nil;m.SelectedSpecimen=guidance.ReviewId
   if self:open('Animals',true) then m.ReviewedFish=guidance.ReviewId;return true end
   m.SelectedSpecimen=nil;return false
  end
  local id,target=tutorial.Id,tutorial.Target
  local earnAgain=(id=='Income'or id=='Upgrade')and target=='BoardingPoint'
  if id=='Board'or earnAgain and v and v.Phase=='Docked'then return board()end
  if id=='Return'or earnAgain and v and v.Phase=='Flight'and ((p and(p.PodCount or 0)>0)or(c and(c.PodCount or 0)>0)) then
   if v and v.Phase=='Flight'then if v.CanDock==true then return self:invoke('Dock')end;if p then return self:visit(p.PlotId)end end
   return false
  end
  if id=='Choose'or id=='Income'and target=='OwnAquarium'then
   if v and v.Phase=='Docked'then return aquarium()end;return false
  end
  if (id=='Income'or id=='Upgrade')and target=='OwnRegister'then if v and v.Phase=='Docked'then return register()end;return false end
  if id=='Upgrade' and v and v.Phase=='Docked'then
   local dealer=if target=='OwnAquariumContractor'or target=='OwnBuildTerminal'then 'AquariumContractor'elseif target=='UtilityDealer'or target=='GarageButton'or target=='ServicesPoint'then 'UtilityDealer'elseif target=='FrameEngineer'then 'FrameEngineer'else nil
   if dealer then return merchant(dealer)end
  end
 end
 local obj=self:_objective()
 if m.Goal and p and (p.PodCount or 0)==0 and (not c or (c.PodCount or 0)==0) and not tutorial then
  if m.Goal.Kind=='Survey' then return self:open('Research',true) end
  self.IndexSelectedSpecies=m.Goal.Id;return self:open('Index',true)
 end
 if obj=='BOARD YOUR SUB'then return board()end
 if obj=='SURVEY' then return self:open('Research',true)end
 -- Read-only route guidance, never movement or an unvalidated purchase.
 -- The ordinary at-sea objective may be hidden; its explicit callback still
 -- routes cargo home correctly if reached through an existing context.
 if obj=='BRING IT HOME' and p then return self:visit(p.PlotId)end
 if mode=='Aquarium' then
  if obj=='DISPLAY A FISH' then return self:open('Animals',true)end
  if obj=='UNLOCK REEF WING' then
   if self.Model:nearMerchant('AquariumContractor') then return self:requestMerchant('AquariumContractor')end
   return go('Merchant','AquariumContractor')
  end
  if obj=='COLLECT INCOME' then
   local primary=self.Model:primary(self:now())
   if self.Model.Context.NearRegister==true and primary.Action=='Owner:CollectIncome' and primary.Enabled then return self:_primary()end
   return go('Register')
  end
 end
 return self:open('Quests',true)
end
function C:_objective()
 local goal=self.Model:dockObjective()
 if goal then return goal.Label end
 local p=self.Model.Private;local v=self.Model.Vehicle;local c=self.Model.Capture;local mode=self.Model:mode()
 if not p then return 'CONNECTING' end
 local tutorial=self.Model:tutorial();if tutorial then if tutorial.Explore then return string.upper(tutorial.Title) end;
 if tutorial.Target=='BoardingPoint' and (tutorial.Id=='Upgrade' or tutorial.BuildFunds) and mode=='Aquarium' and self.Model.ReviewCandidate and self.Model.ReviewCandidate~=self.Model.ReviewedFish and (p.PodCount or 0)==0 then return 'REVIEW FISH' end;if (tutorial.Id=='Income' or tutorial.Id=='Upgrade') and tutorial.Target=='OwnRegister' and p.Aquarium and (p.Aquarium.UnclaimedCoins or 0)<=0 then return 'WAIT FOR COINS' end;return string.upper(tutorial.Title or 'FIRST EXPEDITION')end
 if mode=='Capture' or mode=='Boss' then return 'LINE UP CAPTURE' end
 if (p.PodCount or 0)>0 or (c and (c.PodCount or 0)>0) then return if v and v.Phase=='Docked' then 'UNLOAD PODS' else 'BRING IT HOME' end
 local tracked=self.Model.Goal
 if tracked then return if tracked.Done then 'GOAL COMPLETE' else string.upper(tracked.Action) end
 if self.Model:nearResearch(self:now()) then return 'SURVEY' end
 -- Only existence matters here; don't copy/sort the entire collection.
 for id,d in pairs(if type(p.Specimens)=='table' then p.Specimens else {})do if type(id)=='string' and id~='' and #id<=128 and type(d)=='table' and d.Location=='Stored' then return 'DISPLAY A FISH'end end
 if U.indexCount(p)==0 then return if mode=='Dock' then 'BOARD YOUR SUB' else 'FIND A FISH' end
 if mode=='Aquarium' and p.Aquarium and (p.Aquarium.UnclaimedCoins or 0)>0 then return 'COLLECT INCOME' end
 if mode=='Aquarium' and p.Aquarium then local a=p.Aquarium;local r=self.Catalog.Rooms.ReefWing;if r and not a.Rooms.ReefWing then return 'UNLOCK REEF WING' end end
 return 'QUESTS'
end
function C:_clearTutorialWorld(active)
 active=active==true;if (self.TutorialRouteKey or self.TutorialSuppressManual~=active) and type(self.Actions.clearTutorialGuide)=='function' then self.Actions.clearTutorialGuide(active)end;self.TutorialRouteKey=nil;self.TutorialSuppressManual=active
end
function C:_clearTutorialUI()
 if self.TutorialOutline then self.TutorialOutline:Destroy();self.TutorialOutline=nil;self.TutorialOutlined=nil end
 show(self.TutorialPointer,false)
end
function C:_updateTutorial()
 local guide=self.Model:guidance(self.Input,self:now(),self.Catalog,self.TouchSteer)
 if guide and self:_challengeActive() and self.ChallengeHold then guide.Text='RELEASE' end
 if guide and guide.Widget=='Capture' then guide.Widget='Primary' end
 if guide and self.Layout and not self.Layout.VoyageHud and (guide.Widget=='Attack' or guide.Widget=='Sonar') and not self.Widgets[guide.Widget].Visible then guide.Widget='Primary'end
 if guide and self.Layout and self.Layout.VoyageHud and guide.Widget=='Primary' then local a=self.Model:primary(self:now());if a.Action=='Capture:Sonar' and self.Widgets.Sonar.Visible then guide.Widget='Sonar' elseif a.Action=='Capture:Control' and self.Layout.DirectAttacks and(a.Slot==1 or a.Slot==2)and self.Widgets['Weapon'..a.Slot].Visible then guide.Widget='Weapon'..a.Slot end end
 if not guide then self:_clearTutorialWorld(self.Model.Panel~=nil and self.Model:tutorial()~=nil);self:_clearTutorialUI();return end
 if guide.Kind=='World' then
  self:_clearTutorialUI()
  local position=guide.Position;local key=guide.Target..':'..tostring(guide.TargetId)
  if typeof(position)=='Vector3' then key..=string.format(':%d:%d:%d',math.floor(position.X/4),math.floor(position.Y/4),math.floor(position.Z/4))end
  if self.TutorialRouteKey~=key and self:now()-(self.LastGuideAttempt or -100)>=.5 then
   self.LastGuideAttempt=self:now();if type(self.Actions.guideTutorial)=='function' and self.Actions.guideTutorial(guide.Target,guide.TargetId,position,guide.Text)==true then self.TutorialRouteKey=key;self.TutorialSuppressManual=true else self:_clearTutorialWorld(true)end
  end
  return
 end
 self:_clearTutorialWorld(true);local w=self.Widgets[guide.Widget];if not w or not w.Visible then self:_clearTutorialUI();return end
 if self.TutorialOutlined~=w then self:_clearTutorialUI();self.TutorialOutlined=w;self.TutorialOutline=T.edge(w,P.Gold,3,0)end
 if self.TutorialOutline then self.TutorialOutline.Transparency=if T.reduced(self.Player,self.Settings) then 0 else .15+.13*math.sin(self:now()*5)end
 local visible={};for k,widget in pairs(self.Widgets)do visible[k]=widget.Visible end;if self.MapMiniOpen then visible.MapMini=true end
 -- The valid capture action is circular and occupies less than the
 -- reserved Primary lane. Point to the actual displayed touch target.
 local targetRect=nil
 if guide.Widget=='Primary' and self.Buttons.Primary and not self.Buttons.Primary.Text.Visible then targetRect={X=w.Position.X.Offset,Y=w.Position.Y.Offset,W=w.Size.X.Offset,H=w.Size.Y.Offset}end
 local r=L.tutorialPointer(self.Layout,guide.Widget,visible,targetRect);self.TutorialPointer.Visible=true;self.TutorialArrowText.Visible=r~=nil;self.ArrowMark.Visible=r~=nil;self.TutorialFallback.Visible=r==nil
 if r then T.place(self.TutorialPointer,r);self.TutorialArrowText.Text=guide.Text;self.ArrowMark.Rotation=({Down=0,Up=180,Left=90,Right=-90})[r.Direction] or 0
  self.ArrowMark.Position=if r.Direction=='Up' then UDim2.new(.5,-12,0,0) else UDim2.new(.5,-12,0,17);self.TutorialArrowText.Position=if r.Direction=='Up' then UDim2.fromOffset(0,17) else UDim2.fromOffset(0,0)
 else local target=targetRect or self.Layout[guide.Widget] or (self.Layout.Tabs and self.Layout.Tabs[guide.Widget]);if target then T.place(self.TutorialPointer,{X=target.X,Y=target.Y-2,W=26,H=24});self.ArrowMark.Rotation=-90;self.ArrowMark.Position=UDim2.fromOffset(1,4)else self.TutorialPointer.Visible=false end end
end
function C:_tutorialModalFocus(container)
 if not self.Model:tutorial() or not container then return end
 local button=container:FindFirstChild('TutorialExhibit',true) or container:FindFirstChild('TutorialUpgrade',true)
 if button and button:IsA('GuiButton') and button.Selectable then
  local edge=T.edge(button,P.Gold,3,0);edge.Name='TutorialOutline'
  local mark=T.label(button,'›',27,{Bold=true,Color=P.GoldDark,Z=button.ZIndex+4,X=Enum.TextXAlignment.Center});mark.Position=UDim2.new(0,3,0,0);mark.Size=UDim2.new(0,22,1,0)
  if self.Input=='Gamepad' then Gui.SelectedObject=button end
 end
end
local preferenceKeys={GamepadPreset=true,CameraSensitivity=true,RollFollow=true,ReducedMotion=true,ReducedShake=true,AimAssist=true,HighContrast=true,HudScale=true,AutoStabilise=true,MusicVolume=true,SfxVolume=true,AmbienceVolume=true,Subtitles=true}
function C:_localPreference(key,value)
 if not preferenceKeys[key] then return false end
 if key=='GamepadPreset' then if value~='Standard' and value~='Southpaw' then return false end;self.Settings.GamepadPreset=value
 elseif key=='CameraSensitivity' then if not finite(value) then return false end;value=math.clamp(value,.25,2);self.Settings.Sensitivity=value
 elseif key=='HudScale' then if not finite(value) then return false end;value=math.clamp(value,1,1.15);self.Settings.HudScale=value
 elseif key=='MusicVolume' or key=='SfxVolume' or key=='AmbienceVolume' then if not finite(value) then return false end;value=math.clamp(value,0,1);self.Settings[key]=value;self.Player:SetAttribute('TT_'..key,value)
 else if type(value)~='boolean' then return false end;self.Settings[key]=value
  if key=='ReducedMotion' then self.Player:SetAttribute('TT_ReducedMotion',value)
  elseif key=='RollFollow' then self.Player:SetAttribute('TT_SubCameraRollFollow',value)
  elseif key=='ReducedShake' then self.Player:SetAttribute('TT_SubReducedShake',value)
  elseif key=='AimAssist' then self.Player:SetAttribute('TT_SubAimAssist',value)
  elseif key=='Subtitles' then self.Player:SetAttribute('TT_Subtitles',value)end
 end
 if type(self.Actions.setPreference)=='function' then self.Actions.setPreference(key,value)end
 return true
end
function C:_syncPreferences(p,force)
 if type(p)~='table' then return end
 for key in pairs(preferenceKeys)do if p[key]~=nil and (force or not self.PendingPreference or self.PendingPreference.Key~=key) then self:_localPreference(key,p[key])end end
 self:_applyComfort()
end
function C:changeSetting(key,value)
 if not preferenceKeys[key] or self.Model.Pending or not self.Model:canOwnerAction('UpdatePreferences',{Key=key,Value=value}) then return false end
 if not self.Model.Private or type(self.Model.Private.Preferences)~='table' or type(self.Actions.owner)~='function' then return false end
 if not self:_localPreference(key,value) then return false end;self.PendingPreference={Key=key,Value=value}
 local sent=self:owner('UpdatePreferences',{Key=key,Value=value});if not sent then self.PendingPreference=nil;self:_syncPreferences(self.Model.Private.Preferences,true);return false end
 self:_layout();self:_applyComfort();self:refreshModal();return true
end
function C:_applyComfort()
 if not self.Root then return end;local opaque=self.Settings.HighContrast==true;local alpha=if opaque then 0 else T.transparency()
 -- HUDTransparency is assigned by the persistent theme panels/buttons.
 -- The tree only gains such a node when the minimap is constructed (which
 -- invalidates this list). Dynamic icon art and tutorial strokes don't
 -- carry this attribute; modal contents live outside the HUD.
 if not self.HudTransparencyNodes then
  local nodes={};for _,d in ipairs(self.Root:GetDescendants())do if d:IsA('GuiObject') and type(d:GetAttribute('HUDTransparency'))=='number' then table.insert(nodes,d)end end
  self.HudTransparencyNodes=nodes
 end
 for _,d in ipairs(self.HudTransparencyNodes)do
  local base=d:GetAttribute('HUDTransparency');if type(base)=='number' then local desired=base*alpha;if math.abs(d.BackgroundTransparency-desired)>1e-6 then d.BackgroundTransparency=desired end end
 end
 local scale=math.clamp(self.Settings.HudScale or 1,1,1.15);local m=self.Layout
 for _,pair in ipairs({{self.WalletText,if m and m.Touch then 20 else 23},{self.RegionText,16},{self.TargetName,18},{self.TargetNote,13},{self.NoticeTitle,17},{self.NoticeBody,13}})do
  local label=pair[1];if label then local desired=math.floor(pair[2]*scale+.5)
   if m and m.Challenge and label==self.RegionText and m.Region and m.Region.W<360 then desired=math.min(desired,16)end
   if label.TextSize~=desired then label.TextSize=desired end
  end
 end
 if self.HudStatus and m then self.HudStatus:layout(m.Status,m.Pods,self:_statusExtra())end;if self.HudChallenge and m and m.Challenge then self.HudChallenge:layout(m.Challenge,self:_statusExtra())end
end
function C:refreshRecovery()
 if self.Model:mode()~="Recovery"or type(self.Actions.requestPlots)~="function"or self:now()-(self.RecoveryRefreshAt or -math.huge)<1.5 then return false end
 self.RecoveryRefreshAt=self:now();self.Actions.requestPlots();self:_render();return true
end
local function sameLeave(conf,offer,p)
 return conf~=nil and offer~=nil and p~=nil and conf.EscrowId==offer.EscrowId and conf.Generation==p.Generation and conf.PlotId==p.PlotId and conf.Count==offer.Count and conf.Cost==offer.Cost and conf.MassKg==offer.MassKg
end
function C:cancelLeaveConfirmation()
 if not self.LeaveConfirmation then return false end;self.LeaveConfirmation=nil;self:_render();return true
end
function C:_renderCrashRecovery()
 local offer=self.Model:crashOffer();local pending=self.Model.Pending;local p=self.Model.Private
 if pending or not sameLeave(self.LeaveConfirmation,offer,p)then self.LeaveConfirmation=nil end
 show(self.RecoverButton.Object,offer~=nil and pending==nil);show(self.LeaveButton.Object,offer~=nil and pending==nil)
 show(self.RecoveryRetry.Object,pending~=nil);show(self.RecoveryRefresh.Object,pending~=nil or offer==nil)
 self.RecoveryRefresh.Object.Position=if pending then self.RecoverButton.Object.Position else self.LeaveButton.Object.Position
 self.RecoveryRefresh.Object.Size=if pending then self.RecoverButton.Object.Size else self.LeaveButton.Object.Size
 self.RecoveryRefresh:set("CHECK STATUS",type(self.Actions.requestPlots)=="function"and self:now()-(self.RecoveryRefreshAt or -math.huge)>=1.5,"paper")
 if pending then
  self.RecoveryText.Text=if pending.Action=="ResolveCrash"then "Saving your decision…"else "Confirming previous change…"
  self.RecoveryRetry:set("RETRY SAME REQUEST",self:now()-(self.PendingAt or 0)>=1.5,"paper")
  if self.Input=="Gamepad"and self.RecoveryRetry.Enabled and Gui.SelectedObject~=self.RecoveryRetry.Object and Gui.SelectedObject~=self.RecoveryRefresh.Object then Gui.SelectedObject=self.RecoveryRetry.Object end
  return
 end
 if not offer then
  self.RecoveryText.Text=self.RecoveryFailure or "Checking cargo…"
  if self.Input=="Gamepad"and self.RecoveryRefresh.Enabled then Gui.SelectedObject=self.RecoveryRefresh.Object end
  return
 end
 local detail=DockRules.crashOffer(offer);local count=if detail then detail.CountText else tostring(offer.Count)..' fish';local kg=detail and detail.MassText
 local summary=count..(if kg then ' · '..kg else '')
 if self.LeaveConfirmation then
  self.RecoveryText.Text=summary..'\nPermanently lose this cargo?'
  self.RecoverButton:set('GO BACK',true,'paper');self.LeaveButton:set('CONFIRM LEAVE · FREE',self.Model:canOwnerAction('ResolveCrash',{EscrowId=offer.EscrowId,Choice='Leave'}) and self:now()-self.LeaveConfirmation.At>=.30,'danger')
 else
  self.RecoveryText.Text=summary..(if self.RecoveryFailure then '\n'..self.RecoveryFailure elseif offer.CanAfford then '\nHeld for recovery'else '\nNot enough Coins to recover')
  self.RecoverButton:set('RECOVER · '..U.exactCoins(offer.Cost)..' COINS',self.Model:canOwnerAction('ResolveCrash',{EscrowId=offer.EscrowId,Choice='Recover'}),'gold')
  self.LeaveButton:set('LEAVE CARGO · FREE',self.Model:canOwnerAction('ResolveCrash',{EscrowId=offer.EscrowId,Choice='Leave'}),'paper')
 end
 if self.Input=='Gamepad' and (not Gui.SelectedObject or not Gui.SelectedObject:IsDescendantOf(self.RecoveryPanel))then Gui.SelectedObject=if self.RecoverButton.Enabled then self.RecoverButton.Object else self.LeaveButton.Object end
end
function C:resolveCrashRecovery(recover)
 local offer=self.Model:crashOffer();local p=self.Model.Private;if not offer or not p or self.Model:mode()~='Recovery' or self.Model.Pending then return false end
 if recover and self.LeaveConfirmation then return self:cancelLeaveConfirmation()end
 local payload={EscrowId=offer.EscrowId,Choice=if recover then 'Recover' else 'Leave'}
 if not self.Model:canOwnerAction('ResolveCrash',payload)then return false end
 if not recover then
  if not sameLeave(self.LeaveConfirmation,offer,p)then
   self.LeaveConfirmation={EscrowId=offer.EscrowId,Generation=p.Generation,PlotId=p.PlotId,Count=offer.Count,Cost=offer.Cost,MassKg=offer.MassKg,At=self:now()};self:_render()
   if self.Input=='Gamepad' then Gui.SelectedObject=self.RecoverButton.Object end
   return true
  end
  if self:now()-self.LeaveConfirmation.At<.30 then return false end
 end
 self.LeaveConfirmation=nil;local sent=self:owner('ResolveCrash',payload);if sent then self.RecoveryFailure=nil end;return sent
end
-- The accepted contextual action stays accessible on touch/keyboard/pad
-- without a persistent labeled capture button. Use the actual icon and exact
-- existing callback only while the authoritative action is available.
function C:_primaryAppearance(iconOnly)
 local b=self.Buttons.Primary;local r=self.Layout.Primary
 if not b or not r then return end
 local inner=b.Object:FindFirstChild('ButtonInset');local innerRound=inner and inner:FindFirstChildOfClass('UICorner')
 if iconOnly then
  local diameter=math.min(60,r.W,r.H)
  T.place(b.Object,{X=math.floor(r.X+(r.W-diameter)/2+.5),Y=math.floor(r.Y+(r.H-diameter)/2+.5),W=diameter,H=diameter})
  show(b.Text,false);b.Icon.AnchorPoint=Vector2.new(.5,.5);b.Icon.Position=UDim2.fromScale(.5,.5);b.Icon.Size=UDim2.fromOffset(math.floor(diameter*.72),math.floor(diameter*.72));b.Round.CornerRadius=UDim.new(0,math.floor(diameter/2))
  if innerRound then innerRound.CornerRadius=UDim.new(0,math.floor(diameter/2)-3)end
 else
  T.place(b.Object,r);show(b.Text,true);b.Icon.AnchorPoint=Vector2.zero;b.Round.CornerRadius=UDim.new(0,13);if innerRound then innerRound.CornerRadius=UDim.new(0,10)end
  if r.W>=122 then b.Icon.Position=UDim2.new(0,9,.5,-16);b.Icon.Size=UDim2.fromOffset(32,32);b.Text.Position=UDim2.fromOffset(46,2);b.Text.Size=UDim2.new(1,-52,1,-4);b.Text.TextSize=if r.W>=165 then 19 else 16
  else b.Icon.Position=UDim2.new(.5,-13,0,4);b.Icon.Size=UDim2.fromOffset(26,26);b.Text.Position=UDim2.new(0,3,0,27);b.Text.Size=UDim2.new(1,-6,1,-29);b.Text.TextSize=15 end
  b.Text.TextXAlignment=Enum.TextXAlignment.Center
 end
end
function C:_hudKeyHints(a,skill)
 local m=self.Layout;local p=self.Model.Private;local v=self.Model.Vehicle;local c=self.Model.Capture;local bindings=p and p.ControlBindings;local keys={}
 if m and m.VoyageHud and m.Safe.W>=1000 and m.Safe.H>=500 and self.Input=='Keyboard' and type(bindings)=='table' and not self.Model.Panel then
  local function bound(id)local k=bindings[id];if type(k)~='string' then return nil end;return ({LeftShift='SHIFT',RightShift='SHIFT',LeftControl='CTRL',RightControl='CTRL',Space='SPACE',Up='↑',Down='↓',Left='←',Right='→'})[k] or k end
  keys.Map=bound('Map');keys.Sonar=bound('Sonar');keys.Weapon1=bound('GadgetLeft');keys.Weapon2=bound('GadgetRight')
  if not(v and v.CanDock==true and v.Phase=='Flight')then keys.Ability=bound('Ability')end
  if a.Action=='Capture:Control' then keys.Attack='LMB'end
  if self.PrimaryPresentation then local action=self.PrimaryPresentation.Action
   if action=='Capture:Enter' or action=='Capture:Grab' then keys.Primary=bound('CaptureToggle') elseif action=='Dock' then keys.Primary=bound('Ability')elseif action=='SearchLight' then keys.Primary=bound('SearchLight')elseif action=='Capture:Reel' then keys.Primary='LMB'end
  end
  if c and c.Phase=='TETHER' then keys.Secondary='RMB'elseif c and (c.Phase=='AIM' or c.Phase=='CHALLENGE') then keys.Secondary=bound('CaptureCancel')elseif not skill and v and v.Phase=='Flight' then keys.Secondary=bound('ReLevel')end
 end
 for key,chip in pairs(self.HudKeys or {})do local text=keys[key];local button=self.Widgets[key];local visible=type(text)=='string'and #text>0 and #text<=10 and button and button.Visible
  show(chip,visible);if visible and chip.Text~=text then chip.Text=text;local w=math.max(15,math.min(42,7+#text*6));chip.Size=UDim2.fromOffset(w,13);chip.Position=UDim2.new(1,-w-2,0,2)end
 end
end
function C:_render()
 if not self.Live or not self.Root then return end
 local delivered=self.DockReceipts:reconcile(self.Model)
 if delivered then
  local start=self.TripStart;self.TripStart=nil
  local p=self.Model.Private
  if start and start.Expedition and start.Expedition==delivered.ExpeditionId and start.Owner==p.OwnerUserId and start.Generation==p.Generation and start.Index and p.FishIndex and not delivered.BossReward and delivered.ReturnReason~='RecoveredPods' then
   for _,id in ipairs(delivered.UnloadedIds)do
    local fish=p.Specimens and p.Specimens[id]
    if fish and fish.ExpeditionId==start.Expedition and not start.Index[fish.SpeciesId] and p.FishIndex[fish.SpeciesId] then
     self.DockReceipts.CurrentView.Title='NEW DISCOVERY'
     break
    end
   end
  end
 end
 if delivered or self.TripFilter and self.Model:mode()~="Dock" and self.Model:mode()~="Aquarium" then self.TripFilter=nil end;if delivered and type(self.Actions.onUnloadReceipt)=='function' then self.Actions.onUnloadReceipt(delivered)end
 if self.Model.Panel=='Bait' and not self.Model:lureState(self:now()) then self.Model.Panel=nil;self.LurePanelKey=nil;self.LureError=nil elseif self.Model.Panel=='Passes' and not self.Model:passHarbor() then self.Model.Panel=nil;self.PassPending=nil elseif self.Model.Panel=='MoneyChoice' and not self.Model:moneyChoiceValid() then self.Model.Panel=nil;self.Model.MoneyChoice=nil end
 if self.PendingMerchant and (self.RequestCharacter~=self.Player.Character or not self.Model:nearMerchant(self.PendingMerchant)) then self.PendingMerchant=nil;self.MerchantRequestedAt=nil end
 if self.Conversation and self.Conversation.Character~=self.Player.Character then self.Model.Panel=nil;self.Conversation=nil end
 self.Model:setMerchantClock(self:now());if self.Model.Panel and journalPanels[self.Model.Panel]and not Journal.canOpen(self.Model)then self.Model.Panel=nil;self.JournalPanelKey=nil;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer)then Gui.SelectedObject=nil end end;if self.Model.Panel and not self.Model:merchantPanelValid(self.Model.Panel) then self.Model.Panel=nil;self.Purchase=nil;self.ExpansionRoom=nil;self.ExpansionTank=nil;if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer) then Gui.SelectedObject=nil end end;if self.PendingMerchant and self.MerchantRequestedAt and self:now()-self.MerchantRequestedAt>4 then self.PendingMerchant=nil;self.MerchantRequestedAt=nil end;local mode=self.Model:mode();local was=self.LastMode;self:_context();if self.Layout==nil or was~=mode or (self.Layout.Challenge~=nil)~=(self:_challengeActive()==true) or self.Layout.GiantCargo~=self:_giantCargo() then self:_layout()end
 local m=self.Layout;local v=self.Model.Vehicle;local c=self.Model.Capture;local p=self.Model.Private;local skill=self:_challengeView();local target=if skill or not c or c.ManualTargetVisible~=true then nil else U.target(c,self:now(),self.Model.Selection and self.Model.Selection.Target);local a=self.Model:primary(self:now());local flight=mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss';local cap=mode=='Capture' or mode=='Boss';local modal=self.Model.Panel~=nil
 -- Compose desired visibility once; avoid hiding and immediately showing
 -- the same controls (invalidating the GUI layer for every snapshot).
 local wanted={}
 local function want(w,visible)if w then wanted[w]=visible==true end end
 local function flush()
  for _,w in pairs(self.Widgets)do show(w,wanted[w]);wanted[w]=nil end
  for w,visible in pairs(wanted)do show(w,visible)end
 end
 local recovery=mode=='Recovery';local crashing=mode=='Crash';show(self.CrashLayer,crashing or recovery)
 show(self.Root,not modal and not crashing and not recovery);show(self.ModalLayer,modal and not crashing and not recovery)
 show(self.CrashCaption,crashing);show(self.RecoveryPanel,recovery);self.CrashLayer.BackgroundTransparency=if recovery then .23 else .80
 if crashing or recovery then
  flush();if self.DockReceiptView then self.DockReceiptView:hide()end;if self.OfflineRegister then show(self.OfflineRegister.Object,false)end
  self.Model.Panel=nil;self:_hideMini();self:_destroyMapChart();self:_clearTutorialWorld(true);self:_clearTutorialUI()
  if recovery then self:_renderCrashRecovery()end;return
 end
 want(self.Widgets.Wallet,not flight);want(self.Widgets.More,not flight);want(self.Widgets.Index,not flight or not m.Touch)
 want(self.Widgets.Region,not flight);want(self.Widgets.Journal,flight and m.Journal~=nil);want(self.Widgets.Cargo,flight and m.Cargo~=nil);self:_setButton('Journal','JOURNAL',p~=nil);self:_setButton('Cargo','CARGO',p~=nil)
 local navigation=nil
 if (not modal and (m.Map~=nil or self:_autoMini())) or self.MapMiniOpen or self.Model.Panel=='Map' then navigation=self:_mapSnapshot()end
 want(self.Widgets.Map,m.Map~=nil and navigation~=nil and not flight);local safeMenu=flight and m.Touch and m.FlightMenu~=nil and v and v.Phase=='Flight' and (not c or (c.Phase=='IDLE'or c.Phase=='RESULT'or c.Phase=='MISSED')and not c.Hold and not c.Saving);want(self.Widgets.FlightMenu,safeMenu and (not navigation or not self:_autoMini()))
 if not flight then
 local goal=self.Model:dockObjective()
  local obj=if goal then goal.Label else self:_objective()
  local onboarding=self.Model:tutorial()
  if obj=='REVIEW FISH' and m.Compact and m.Objective.W<132 then obj='REVIEW'
  elseif goal and m.Compact and m.Objective.W<132 then obj=goal.Compact
  elseif m.Compact and m.Objective.W<132 and onboarding and onboarding.Explore then obj='EXPLORE'
  elseif m.Compact and m.Objective.W<132 and onboarding then obj=({Board="BOARD SUB",Move="MOVE",Sonar="SCAN",Capture="CATCH FISH",Return="RETURN",Choose="EXHIBIT",Income=if onboarding.Target=="BoardingPoint" then "CATCH FISH" elseif onboarding.Target=="OwnAquarium" then "EXHIBIT" else "COLLECT",Upgrade=if onboarding.Target=="BoardingPoint" then U.compactCoinGoal(onboarding) elseif onboarding.Target=="OwnBuildTerminal" or onboarding.Target=="OwnAquariumContractor" then "BUILD" elseif onboarding.Target=="OwnRegister" then "COLLECT" else "UPGRADE"})[onboarding.Id] or obj end;if m.Compact and m.Objective.W<132 then obj=({["BRING IT HOME"]="RETURN",["DISPLAY A FISH"]="EXHIBIT",["COLLECT INCOME"]="COLLECT",["UNLOCK REEF WING"]="UPGRADE",["LINE UP CAPTURE"]="CAPTURE",["BOARD YOUR SUB"]="BOARD",["FIND A FISH"]="EXPLORE",["LEARN PILOTING"]="PILOT",["SCAN FISH"]="SCAN",["SECURE A FISH"]="CAPTURE",["RETURN HOME"]="RETURN",["EXHIBIT OR SELL"]="EXHIBIT",["FIRST UPGRADE"]="UPGRADE"})[obj] or obj end;self:_setButton('Objective',obj,p~=nil and (not goal or goal.Enabled));want(self.Widgets.Objective,true)
 end
 self:_updateWalletVisual();local idx=U.indexCount(p);self.Buttons.Index:setIcon(if flight and not m.VoyageHud then 'Cargo' else 'Index');local total=0;for _ in pairs(self.Catalog.Species or {})do total+=1 end;self:_setButton('Index',if flight and m.VoyageHud then 'INDEX' elseif flight then 'CARGO' elseif idx and total>0 then tostring(idx)..'/'..total else 'INDEX',p~=nil)
 -- Region identity is no longer a permanent flight banner. Honest depth
 -- stays in the local mini/chart/status; actual event and safety notices
 -- use the contextual lane below, never a generic objective wall.
 if not flight then self.RegionText.TextColor3=P.HudText;self.RegionText.Text=if mode=='Aquarium' then 'MY AQUARIUM' elseif mode=='Visit' then 'VISITOR MODE' else 'THE HARBOR'end
 local event=Journal.nearbyEvent(self.Model,self.Model.WorldEvent,self.WorldConfig,self:now());local sameEvent=flight and event~=nil
 local waitingCapture=flight and c and (c.Phase=='DEPLOY' or c.Phase=='RETRIEVING' or c.Phase=='MISSED' or c.Saving==true)
 local shown=a;local presentationKind='Context';local modern=flight and m.VoyageHud
 local attack=if modern and m.Attack and type(self.Actions.capture)=='function' then self.Model:attackPresentation(self:now())else nil
 if attack then
  self.Buttons.Attack:setIcon(attack.WeaponId or 'Ability');self:_setButton('Attack',if next(self.ControlHolds) then 'RELEASE' elseif attack.Intent=='Hold' then 'HOLD ARC' else 'ATTACK',attack.Enabled==true,'primary');want(self.Widgets.Attack,true)
 end
 if modern then
  local capture=self.Model:capturePresentation(self:now())
  -- Dock/return, dim-light, boss tether and accepted skill take precedence
  -- over an ordinary capture. Attack is independently explicit.
  if a.Action=='Capture:ChallengeHold' or a.Action=='Capture:Reel' or a.Action=='Dock' or a.Action=='PlotHome' or a.Action=='SearchLight' then shown=a
  elseif capture and capture.Enabled then shown=capture;presentationKind='Capture'
  elseif a.Action=='Capture:Enter' or a.Action=='Capture:Grab' or a.Action=='Capture:Control' or a.Action=='Capture:Sonar' or waitingCapture then shown=nil end
 end
 local action=shown and shown.Action
 local canPrimary=shown~=nil and shown.Enabled==true and (not action or action:sub(1,6)~='Guide:' or type(self.Actions.guideStation)=='function') and (action~='Merchant:Open' or type(self.Actions.openMerchant)=='function') and (not action or action:sub(1,8)~='Capture:' or type(self.Actions.capture)=='function')
 local captureAction=action=='Capture:Enter' or action=='Capture:Grab' or action=='Capture:Control'
 if captureAction and c and c.WindowActive==true and finite(c.CaptureDeadline) and self:now()>=c.CaptureDeadline then canPrimary=false end
 self.PrimaryPresentation=if shown then {Kind=presentationKind,Action=action,TargetId=shown.TargetId,Enabled=canPrimary} else nil
 if shown then
  local primaryIcon=({Board='Sub',Dock='Home',PlotHome='Home',VisitHome='Home',SearchLight='Sonar',['Merchant:Open']='Merchant',['Owner:CollectIncome']='Coin',['Capture:Enter']='Grab',['Capture:Grab']='Grab',['Capture:Sonar']='Sonar',['Capture:Reel']='Cargo',['Capture:ChallengeHold']='Grab',['Capture:Control']='Ability',['Panel:Animals']='Fish',['Panel:Visit']='Fish',['Panel:Expansion']='Build'})[action] or (action and action:sub(1,6)=='Guide:' and 'Map') or 'Quest'
  if action=='Capture:Enter' or action=='Capture:Grab' then primaryIcon=if v and v.FrameId=='TORTOISE-03' then 'Net' elseif v and v.FrameId=='KRAKEN-04' then 'TetherHarpoon' else 'Grab' elseif action=='Capture:Control' then primaryIcon=shown.WeaponId or 'Ability'end
  self.Buttons.Primary:setIcon(primaryIcon)
  local label=shown.Label or '';local quiet=not modern and (captureAction or waitingCapture==true)
  if modern then
   if presentationKind=='Capture' then label=if action=='Capture:Enter' then 'CAPTURE' else 'GRAB' elseif action=='PlotHome' then label='HOME' elseif action=='SearchLight' then label='DIM' elseif action=='Capture:Reel' then label='PULL'end
   show(self.Buttons.Primary.Text,true);T.place(self.Buttons.Primary.Object,m.Primary)
  else self:_primaryAppearance(quiet);if captureAction and action~='Capture:Control' then self.PrimaryPresentation.Kind='Capture'end end
  self:_setButton('Primary',if quiet then '' else label,canPrimary,if action=='Owner:CollectIncome' or action=='Panel:Expansion' then 'gold' else 'primary')
  want(self.Widgets.Primary,if modern then (not waitingCapture and (canPrimary or action=='Capture:ChallengeHold')) else not quiet or canPrimary)
 end
 if skill and not modal then
  want(self.Widgets.Challenge,true);self:_paintChallenge(self:now(),T.reduced(self.Player,self.Settings))
  local held=self.ChallengeHold~=nil;local prompt=if not skill.CanHold then 'WAIT…' elseif held then 'RELEASE' elseif self.Input=='Keyboard' then 'HOLD LMB' elseif self.Input=='Gamepad' then 'HOLD R2' else 'HOLD'
  self:_setButton('Primary',prompt,skill.CanHold and type(self.Actions.capture)=='function',if held then 'gold' else 'primary');want(self.Widgets.Primary,true)
 end
 if waitingCapture then want(self.Widgets.Primary,false)end
 if a.Action=='Merchant:Open' and self.PendingMerchant==a.MerchantId then self:_setButton('Primary','TALKING…',false,'primary')end
 -- Welcome back only once for a real acquired offline base amount. Wait
 -- for the actual dock and no competing modal/receipt, never auto-collect.
 if self.Notice and self.Notice.Offline and (not v or v.Phase~='Docked' or (mode~='Dock' and mode~='Aquarium')) then self.Notice=nil end
 local welcomeTutorial=self.Model:tutorial();local welcomeAllowed=not welcomeTutorial or welcomeTutorial.Id=='Choose' or welcomeTutorial.Id=='Income' or welcomeTutorial.Id=='Upgrade'
 if self.OfflinePending and welcomeAllowed and not modal and (mode=='Dock' or mode=='Aquarium') and v and v.Phase=='Docked' and not v.DockBusy and (self.Model.Context.NearHarbor==true or self.Model.Context.OwnPlot==true) and (not self.Notice or self.Notice.Until<=self:now()) then
  local d=self.OfflinePending;self.OfflinePending=nil
  if p and d.Generation==p.Generation and d.PlotId==p.PlotId and p.Aquarium and finite(p.Aquarium.UnclaimedCoins) and p.Aquarium.UnclaimedCoins>0 then local at=self:now();self.Notice={Title='Welcome back',Body=U.exactCoins(d.BaseCoinsEarned)..' base Coins while away',Kind='info',Offline=true,At=at,Until=at+8}end
 end
 local timer=U.captureTimer(c,self:now());local notice=if timer or skill then nil else self.Notice and self.Notice.Until>self:now() and self.Notice or nil;local hold=c and c.Hold;local tether=self:_tetherActive() and c.Tether or nil
 if type(hold)=='table' then notice=nil;want(self.Widgets.Target,true);self.TargetName.Text='CLAMPED!';self.TargetName.TextColor3=P.Coral;local side=hold.ExpectedSide;self.TargetNote.Text=if side==-1 or side=='Left' or side=='L' then 'ROLL LEFT + THRUST' elseif side==1 or side=='Right' or side=='R' then 'ROLL RIGHT + THRUST' else 'ROLL + THRUST';want(self.Guard.Object,true);want(self.Stagger.Object,false);self.Guard:set(U.safeNumber(hold.Progress,0,0,1),P.Gold)
 elseif tether then notice=nil;want(self.Widgets.Notice,false);want(self.Widgets.Target,true);self.TargetName.Text='TETHER · Plate '..tostring(tether.Stage)..'/2';self.TargetName.TextColor3=P.Gold;self.TargetNote.Text=string.format('TENSION %d%% · %s · HOLD %d%%',math.floor(100*(tether.Tension or 0)),tostring(tether.State),math.floor(100*(tether.Progress or 0)));want(self.Guard.Object,true);want(self.Stagger.Object,true);self.Guard:set(tether.Tension,if tether.State=='DANGER' then P.Coral elseif tether.State=='WARNING' then P.Gold else P.Mint);self.Stagger:set(tether.Progress,P.Cyan)end
 if type(hold)=='table' or tether then -- Actual restraint/tether meters own the combat cue.
 elseif notice then
  self.NoticeTitle.Text=notice.Title;self.NoticeTitle.TextColor3=if notice.Icon then notice.Tone else P.HudText;self.NoticeBody.Text=notice.Body;want(self.Widgets.Notice,true)
 elseif target and flight then
  local enemy=target.GuardMax>0 and (target.SpeciesId~='PEBBLEFIN' and target.SpeciesId~='GLOWGILL' or target.Exposed)
  local flee=finite(target.CaptureCooldownUntil) and target.CaptureCooldownUntil>self:now()
  local threat=target.Telegraph and (target.State=='TELL' or target.State=='ACTIVE')
  local full=c and c.Reason=='CargoWeightFull'
  if threat or flee or full or target.Exposed or enemy then
   want(self.Widgets.Target,true)
   self.TargetName.Text=if threat then 'MOVE CLEAR' elseif flee then 'FLED' elseif full then 'WEIGHT FULL' elseif target.Exposed then 'EXPOSED' else 'GUARD'
   self.TargetName.TextColor3=if threat or full then P.Coral elseif target.Exposed then P.Gold else P.HudText
   self.TargetNote.Text=if threat then 'Incoming attack' elseif flee then 'Choose another' elseif full then 'Return home' elseif enemy and not target.Exposed then string.format('Guard %d · Stagger %d%%',math.floor(target.Guard),math.floor(target.StaggerRatio*100)) else ''
   want(self.Guard.Object,enemy);want(self.Stagger.Object,enemy and target.StaggerThreshold>0);self.Guard:set(target.GuardRatio,P.Mint);self.Stagger:set(target.StaggerRatio,P.Gold)
  else
   self.TargetName.Text='';self.TargetNote.Text='';want(self.Guard.Object,false);want(self.Stagger.Object,false)
  end
 end
 -- Server deadline and miss/recovery still apply, but no on-screen time
 -- number, progress countdown, or ordinary targeted fish identity.
 want(self.CaptureCountdown,false);self.CaptureCountdown.Text='';want(self.CaptureTime.Object,false);self.TargetName.Size=UDim2.new(1,-24,0,24)
 if self.Widgets.Target:GetAttribute('HUDTransparency')~=.20 then self.Widgets.Target:SetAttribute('HUDTransparency',.20)end;self.TargetEdge.Transparency=.03;want(self.TargetInset,true);self.TargetName.TextXAlignment=Enum.TextXAlignment.Left;want(self.TargetNote,true);self.TargetName.Position=UDim2.fromOffset(12,3);T.place(self.Widgets.Target,m.Target)

 if flight and v then
  want(self.Widgets.Status,true);want(self.Widgets.Pods,true)
  local function cargo(key)local value=c and c[key];if finite(value)then return value end;return p and p[key]end
  self.HudStatus:set({Health=v.Hull,HealthMax=v.HullMax,Shield=v.Shield,ShieldMax=v.ShieldMax,PodCount=cargo('PodCount'),PodCapacity=cargo('PodCapacity'),MassKg=cargo('PodMassKg'),MassCapacityKg=cargo('PodMassCapacityKg'),LargePodCount=cargo('LargePodCount'),LargePodCapacity=cargo('LargePodCapacity'),LargeMassKg=cargo('LargePodMassKg'),LargeMassCapacityKg=cargo('LargePodMassCapacityKg'),CargoOverLimit=(c and c.CargoOverLimit==true) or (p and p.CargoOverLimit==true),DamageKind=self.DamageKind,DamageActive=self.DamageUntil~=nil and self:now()<self.DamageUntil})
  if cap then want(self.Widgets.Secondary,true);self.Buttons.Secondary:setIcon(if tether then 'Down' else 'Close');self:_setButton('Secondary',if tether then 'EASE' elseif skill then 'CANCEL' else 'EXIT',true);if skill and m.Secondary.W<58 then self.Buttons.Secondary.Text.TextSize=10 end;if m.Touch and not skill and c and c.Phase=='AIM' then want(self.Widgets.AimToggle,true);self:_setButton('AimToggle',if self.TouchSteer then 'STEER' else 'AIM',true,if self.TouchSteer then 'gold' else 'hud')end;if not skill and c and typeof(c.ReticleScreenPosition)=='Vector2' then want(self.Widgets.Reticle,true);local topInset=Gui:GetGuiInset();self.Widgets.Reticle.Position=UDim2.fromOffset(math.floor(c.ReticleScreenPosition.X-topInset.X-44),math.floor(c.ReticleScreenPosition.Y-topInset.Y-44))end
  else want(self.Widgets.Secondary,true);self.Buttons.Secondary:setIcon('ReLevel');self:_setButton('Secondary','LEVEL',true)end
  local sonar=self.Model:sonarPresentation(self:now());if type(self.Actions.capture)=='function' and sonar and (modern or a.Action~='Capture:Sonar') then want(self.Widgets.Sonar,true);local remaining=sonar.Remaining;self:_setButton('Sonar',if finite(remaining) and remaining>0 then tostring(math.ceil(remaining))..'s' else 'SCAN',sonar.Enabled==true)end
  if modern and m.DirectAttacks and c and (c.Phase=='IDLE'or c.Phase=='AIM')and not skill and self.Model:actionScope(self:now())and not c.Hold then
   for i=1,2 do
    local id='Weapon'..i;local slot=self.Model:controlSlot(i);local present=self.Model:attackPresentation(self:now(),i);local known=self.Model.Weapon and type(self.Model.Weapon.Slots)=='table';local name=slot and ({BubbleRepeater='BUBBLE',SonicDisruptor='SONIC',TetherHarpoon='TETHER',ArcLance='ARC'})[slot.WeaponId];local label=name or 'UNAVAILABLE';local activeHold=false
    for _,controlHold in pairs(self.ControlHolds)do if controlHold.Slot==i then activeHold=true;break end end
    if not slot then label=if known then 'UNAVAILABLE' else 'LOADING' elseif activeHold then label='RELEASE '..(name or 'ARC') elseif present and present.Intent=='Hold'and present.Enabled then label='HOLD '..(name or 'ARC') elseif present and present.Phase=='Overheat' then label='HOT' elseif present and finite(present.Remaining)and present.Remaining>0 then label=(name or 'TOOL')..' '..math.ceil(present.Remaining)..'s'end
    self.Buttons[id]:setIcon(slot and slot.WeaponId or id);want(self.Widgets[id],true);self:_setButton(id,label,present~=nil and present.Enabled==true,'primary');local status=if present and present.Enabled then 'Ready'else 'Unavailable';if self.Widgets[id]:GetAttribute('TT_SlotStatus')~=status then self.Widgets[id]:SetAttribute('TT_SlotStatus',status)end
   end
  elseif not(modern and m.DirectAttacks)then
   local weapon=self.Model.Weapon;if weapon and c and (c.Phase=='IDLE' or c.Phase=='AIM') then
   for i=1,2 do local slot=self.Model:controlSlot(i);if slot then local cd=finite(slot.ReadyAt) and math.max(0,slot.ReadyAt-self:now()) or 0;local selected=self.Model.SelectedWeaponSlot==i;want(self.Widgets['Weapon'..i],true);local icon=({BubbleRepeater='BubbleRepeater',SonicDisruptor='SonicDisruptor',TetherHarpoon='TetherHarpoon',ArcLance='ArcLance'})[slot.WeaponId] or 'Weapon'..i;self.Buttons['Weapon'..i]:setIcon(icon);self:_setButton('Weapon'..i,if slot.Phase=='Overheat' then 'HOT' elseif slot.Phase=='Charge' then 'CHG' elseif slot.Phase=='Channel' then 'HOLD' elseif cd>0 then tostring(i)..' · '..math.ceil(cd)..'s' else (({BubbleRepeater='BUB',SonicDisruptor='SON',TetherHarpoon='TETH',ArcLance='ARC'})[slot.WeaponId] or 'TOOL'),true,if selected then 'primary' else 'hud')end end
  end
  end
  local ability=self.Model:abilityPresentation(self:now());if ability and type(self.Actions.useAbility)=='function' then
   want(self.Widgets.Ability,true);local remaining=ability.Remaining;local active=ability.ActiveRemaining
   self:_setButton('Ability',if ability.ActiveAbility then (if finite(active) then 'ON '..math.ceil(active)..'s' else 'ACTIVE') elseif finite(remaining) and remaining>0 then tostring(math.ceil(remaining))..'s' else 'SKILL',ability.Enabled==true,'hud')
  end
  if m.Touch then for _,k in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do want(self.Widgets[k],true)end;local aimDepth=self:_touchAim();self:_setButton('Rise',if aimDepth then 'FAR' else 'RISE',true);self:_setButton('Dive',if aimDepth then 'NEAR' else 'DIVE',true)
  else want(self.Widgets.LeftHint,false);self.HintText.Text=if skill then 'HOLD • RELEASE' elseif cap then 'AIM • GRAB • CANCEL' elseif self.Input=='Gamepad' then 'Sticks move/look · triggers depth · shoulders roll' else (if p and p.ControlBindings then string.format('%s%s%s%s MOVE · %s/%s DEPTH',p.ControlBindings.Forward,p.ControlBindings.StrafeLeft,p.ControlBindings.Reverse,p.ControlBindings.StrafeRight,p.ControlBindings.Rise:gsub('LeftControl','Ctrl'):gsub('RightControl','Ctrl'),p.ControlBindings.Dive:gsub('LeftControl','Ctrl'):gsub('RightControl','Ctrl')) else 'WASD MOVE • SPACE/CTRL DEPTH')end
  local site=self.Model:nearResearch(self:now());local research=self.Model.Research
  if not cap and site and not notice and not target and research then want(self.Widgets.Notice,true);self.NoticeTitle.Text=string.upper(site.Name or pretty(site.Id));self.NoticeTitle.TextColor3=P.HudText;self.NoticeBody.Text=if research.SavePending then 'Recording your survey…' elseif research.NeedsSonar then 'Use Sonar at this research marker' else string.format('Hold position · %.1f / %.1fs',research.ProgressSeconds or 0,research.RequiredSeconds or 3)
  elseif not skill and not notice and not target and type(v.BlockReason)=='string' and v.BlockReason~='' then self.NoticeTitle.Text='NAVIGATION LIMIT';self.NoticeTitle.TextColor3=P.Gold;self.NoticeBody.Text=reason(v.BlockReason);want(self.Widgets.Notice,true)
  elseif sameEvent and not cap and not notice and not target then self.NoticeTitle.Text=string.upper(event.Title);self.NoticeTitle.TextColor3=P.Gold;self.NoticeBody.Text=event.Body;want(self.Widgets.Notice,true)
  elseif not skill and a.Reason and not notice and not target and a.Action~='Capture:Sonar' and self.Model:tutorial()==nil then self.NoticeTitle.Text=a.Label;self.NoticeTitle.TextColor3=P.HudText;self.NoticeBody.Text=reason(a.Reason);want(self.Widgets.Notice,true)end
 else
  if mode=='Aquarium' then for _,k in ipairs({'Build','Animals','Supplies','Manage'})do want(self.Widgets[k],true)end;want(self.Widgets.Quickbar,false);want(self.Widgets.PlotDirectory,false);local aq=p and p.Aquarium;self.VisitorText.Text=aq and (tostring(aq.Name or 'My aquarium')..'\nLevel '..tostring(aq.Level or '—')..' · '..tostring(aq.VisitorsPerMin or '—')..' visitors/min') or 'MY AQUARIUM';want(self.Widgets.Visitor,not notice)
  elseif mode=='Visit' then want(self.Widgets.Quickbar,false);local d=self.Model.ViewedPlot;self.VisitorText.Text=(d and d.Name or 'Aquarium')..'\nRead-only visit';want(self.Widgets.Visitor,not notice);want(self.Widgets.VisitBack,true);want(self.Widgets.PlotDirectory,false)
  else want(self.Widgets.Quickbar,false);want(self.Widgets.PlotDirectory,false)end
 end
 flush()
 if m.DesktopGearRow and not m.Challenge then
  local visible={};local signature=0;for i,key in ipairs({'Sonar','Ability'})do visible[key]=self.Widgets[key].Visible==true;if visible[key] then signature+=2^(i-1)end end
  if m.PackedGearSignature~=signature then m.PackedGearSignature=signature;for key,r in pairs(L.packDesktopGear(m,visible))do m[key]=r;local widget=self.Widgets[key];if widget.Position~=UDim2.fromOffset(r.X,r.Y)then T.place(widget,r)end end end
 end
 self:_hudKeyHints(a,skill)
 local offlineRoute=notice and notice.Offline and self.Widgets.Notice.Visible and not modal and (mode=='Dock' or mode=='Aquarium') and type(self.Actions.guideStation)=='function'
 if self.OfflineRegister then show(self.OfflineRegister.Object,offlineRoute)end
 local earned=notice and notice.Icon and self.Widgets.Notice.Visible;show(self.NoticeSeal.Object,earned~=nil and earned~=false);if earned then self.NoticeSeal:set(notice.Icon,notice.Tone);self.NoticeSeal:animate(self:now()-notice.At,T.reduced(self.Player,self.Settings),notice.Major)end;self.NoticeTitle.Position=UDim2.fromOffset(if earned then 48 else 12,5);self.NoticeTitle.Size=UDim2.new(1,if earned then -60 else -24,0,22);self.NoticeBody.Position=UDim2.fromOffset(if earned then 48 else 12,26);self.NoticeBody.Size=UDim2.new(1,if earned then -60 else -24,0,28);if offlineRoute then self.NoticeTitle.Size=UDim2.new(1,-124,0,22);self.NoticeBody.Size=UDim2.new(1,-124,0,28)end
 self:_updateTutorial()
 self:_updateMaps(navigation,true);self:_renderDockReceipt();self:_applyComfort()
end
function C:confirmPurchase(action,payload,price,title,back)
 if (action~="BuyFrame" and action~="BuyAccreditation") or not finite(price) or not self.Model:canOwnerAction(action,payload) then return false end
 self.Purchase={Action=action,Payload=table.clone(payload),Price=price,Title=title,Back=back or 'Hangar'}
 return self:open('Purchase',true)
end
function C:commitPurchase()
 local d=self.Purchase;local p=self.Model.Private
 if not d or not p or self.Model.Panel~='Purchase' or not self.Model:canOwnerAction(d.Action,d.Payload) then return false end
 if d.Action=='BuyFrame' then
  local req=p.FrameRequirements and p.FrameRequirements[d.Payload.FrameId];local def=self.Catalog.Frames[d.Payload.FrameId]
  if not def or (req and (req.Owned or req.Unlocked~=true)) or (p.Coins or 0)<d.Price or def.Price~=d.Price then return false end
 elseif d.Action=='BuyAccreditation' then
  local quote=p.Aquarium and p.Aquarium.AccreditationView
  if not quote or quote.NextTier~=d.Payload.ExpectedTier or quote.Cost~=d.Price or quote.CanBuy~=true or (p.Coins or 0)<d.Price then return false end
 else return false end
 if self:owner(d.Action,d.Payload) then local back=d.Back;self.Purchase=nil;self:open(back);return true end;return false
end
function C:open(kind,userInitiated)
 self.PendingMerchant=nil;self.MerchantRequestedAt=nil
 if self.Conversation and kind~=self.Conversation.Panel then self.Conversation=nil end
 self.Model:setMerchantClock(self:now());if kind and (self.Model:mode()=="Crash" or self.Model:mode()=="Recovery") then return false end
 local before=self.Model.Panel;if kind=='Map' and not self:_mapReady() then return false end;if kind and kind~='Map' then self:_hideMini()end;if before=='Map' and kind~='Map' then self:_destroyMapChart();self:_hideMini()end;if kind=='Map' then self:_hideMini()end;if kind==nil then self.ShowFullAnimals=false;self.Purchase=nil;self.ExpansionRoom=nil;self.ExpansionTank=nil;self.Model.MoneyChoice=nil end;if kind=='More' or kind=='Visit' then self.Model.Panel=kind elseif not self.Model:open(kind) then return false end
 if self.Model.Panel~='Inventory' then self.TripFilter=nil end
 if before=='Animals'and self.Model.Panel~='Animals'then self.SaleConfirm=nil;self.AnimalTankFilter=nil;self.AnimalAcceptTank=nil end
 if kind=='Visit' and self.Model:mode()~='Visit' then self.Model.Panel=nil end
 if kind=='Plots' and type(self.Actions.requestPlots)=='function' then self.Actions.requestPlots()end
 self:_context();self:_render();self:refreshModal();if kind=='Passes' and before~='Passes' and type(self.Actions.refreshPassQuote)=='function' then local offer=self.Model:passOffer();if offer and offer.Status~='Owned' then self.Actions.refreshPassQuote('DoubleMoney')end end;if kind and kind~=before then T.pop(self.Modal,'open',T.reduced(self.Player,self.Settings))end;if userInitiated==true and before~=self.Model.Panel then self:uiCue(if self.Model.Panel then 'UI.PanelOpen' else 'UI.PanelClose')end;return true
end
-- Restore focus by an exact, unique ancestor path only. Many independent
-- purchase/claim rows legitimately use the same generic Action child name.
-- A missing/ambiguous path must never highlight a different paid action.
local function focusPath(root,node)
 if not root or not node or not node:IsDescendantOf(root) then return nil end
 local path={}
 while node~=root do
  local parent=node.Parent;if not parent then return nil end
  local matches=0;for _,child in ipairs(parent:GetChildren())do if child.Name==node.Name and child.ClassName==node.ClassName then matches+=1 end end
  if matches~=1 then return nil end;table.insert(path,1,{Name=node.Name,ClassName=node.ClassName});node=parent
 end
 return path
end
local function focusAt(root,path)
 if not root or not path then return nil end
 local node=root
 for _,p in ipairs(path)do local found=nil;for _,child in ipairs(node:GetChildren())do if child.Name==p.Name and child.ClassName==p.ClassName then if found then return nil end;found=child end end;if not found then return nil end;node=found end
 return if node:IsA('GuiButton') and node.Selectable then node else nil
end
function C:refreshModal()
 if not self.Live or not self.Modal then return end
 self.AbilityTooltipDismiss=nil
 if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end
 local kind=self.Model.Panel;if not kind then Hud.ClearSprite(self.ModalHeadingIcon);Hud.ClearSprite(self.Close.Icon);self:_destroyMapChart();self.RenderedPanelKind=nil;self.ModalLayer.Visible=false;self.ModalFeedback.Visible=false;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer) then Gui.SelectedObject=nil end;return end
 self:_layout()
 if kind=='Map' and self.MapChart and self.Body then
  self.ModalFeedback.Visible=false;self.HadModalNotice=false
  local r=self.ModalLayout.Body;T.place(self.Body,r);self.MapChart:SetRect(self:_chartBody(r));self:_syncStop();self.MapChart:Update(self:_mapSnapshot());return
 end
 self:_destroyMapChart();self.ModalLayer.Visible=true;local garage=kind=='Hangar' or kind=='FrameEngineer' or kind=='Utility' or kind=='Gear';local modalGradient=self.Modal:FindFirstChildOfClass('UIGradient');local modalStroke=self.Modal:FindFirstChildOfClass('UIStroke');if modalGradient then modalGradient.Color=if garage then ColorSequence.new(Color3.fromRGB(18,39,53),Color3.fromRGB(6,18,28)) elseif kind=='Inventory'then ColorSequence.new(Color3.fromRGB(20,94,164),Color3.fromRGB(8,35,85)) else ColorSequence.new(P.PanelTop,P.PanelBottom)end;if modalStroke then modalStroke.Color=if garage then P.HudEdge elseif kind=='Inventory'then Color3.fromRGB(110,218,255)else P.Edge;modalStroke.Transparency=if garage then .22 else .08 end;local title=({Research='Research sites',Events='Ocean events',DailyRewards='Daily rewards',Index='Discovery index',Quests='Expedition log',Plots='Harbor directory',Build='Build aquarium',Animals='Specimen collection',Supplies='Supplies',Manage='Aquarium management',Inventory='CARGO',Hangar='Submarine dealer',FrameEngineer='Frame engineer',Utility='Module specialist',Gear='Equipment upgrades',Merchants='Harbor merchants',Expansion='Expand aquarium',Purchase='Confirm purchase',Status='Submarine status',Passes='Passes',MoneyChoice='Coin reward verification',Bait='Species bait',Settings='Controls & comfort',Visit='Aquarium visit',More='Quick access',Map='Ocean chart'})[kind] or kind
 if kind=='Map' and self.ModalLayout.ChartMenu and self.ModalLayout.Title.W<154 then title='Chart'end
 local heading=({Map='Map',Index='Index',Animals='Fish',Inventory='Cargo',Quests='Quest',DailyRewards='Calendar',Research='Sonar',Events='Award',Hangar='Sub',FrameEngineer='Sub',Utility='Supplies',Gear='Ability',Merchants='Merchant',Build='Build',Expansion='Build',Purchase='Coin',Supplies='Supplies',Manage='Manage',Visit='Fish',Plots='Home',Settings='Settings',Status='Sub',Passes='Coin',MoneyChoice='Coin',Bait='Fish',More='More'})[kind] or 'Quest'
 if self.ModalHeadingKey~=heading then Hud.ClearSprite(self.ModalHeadingIcon);self.ModalHeadingIcon:Destroy();self.ModalHeadingIcon=T.icon(self.ModalHeader,heading,P.Gold);self.ModalHeadingIcon.Position=UDim2.fromOffset(13,11);self.ModalHeadingIcon.Size=UDim2.fromOffset(31,31);self.ModalHeadingKey=heading end
 if kind=='Inventory'then Hud.MarkSprite(self.ModalHeadingIcon,'Cargo',true);Hud.MarkSprite(self.Close.Icon,'Close',true)else Hud.ClearSprite(self.ModalHeadingIcon);Hud.ClearSprite(self.Close.Icon)end
 local accents=if kind=='Inventory'then {Color3.fromRGB(62,201,255),Color3.fromRGB(13,81,207)}else T.Category[heading] or T.Category.More
 local hg=self.ModalHeader:FindFirstChildOfClass('UIGradient');if hg then hg.Color=ColorSequence.new(accents[1],accents[2])end
 local rim=self.ModalHeader:FindFirstChildOfClass('UIStroke');if rim then rim.Color=P.Outline;rim.Thickness=3.3;rim.Transparency=0 end
 self.ModalTitle.TextSize=if self.ModalLayout.Title.W<250 then 20 else 25
 self.ModalTitle.Text=title;if kind=='Map'and self.ModalLayout.ChartMenu then softHudText(self.ModalTitle)else self.ModalTitle.TextStrokeColor3=P.Outline;self.ModalTitle.TextStrokeTransparency=.05 end;local same=self.RenderedPanelKind==kind;local prior=if same and self.Body and self.Body:IsA('ScrollingFrame') then self.Body.CanvasPosition else Vector2.new();local gamepad=self.Input=='Gamepad';local oldContent=self.Wide or self.Body;local selected=Gui.SelectedObject;local selectedPath=if same and selected and selected.Name~='ConfirmPermanentSale' and selected.Name~='SellSpecimen' then focusPath(oldContent,selected) else nil
 self.RestoreFish=nil
 if same and gamepad and kind=='Animals' and selected and selected.Name=='Details' and selected.Parent and selected:IsDescendantOf(oldContent) then
  self.RestoreFish=selected.Parent.Name
 end
 self.RenderedPanelKind=kind
 if self.Body then self.Body:Destroy();self.Body=nil end
 if self.Wide then self.Wide:Destroy();self.Wide=nil end
 local bodyRect=self.ModalLayout.Body;local notice=if kind=='Map' or (kind=='Passes' and self.Notice and self.Notice.Kind=='success') or (kind=='Bait' and self.Notice and (self.Notice.Kind=='success' or self.Notice.Title=='BAIT DEPLOYED')) then nil else self.Notice and not self.Notice.Offline and self.Notice.Until>self:now() and self.Notice or nil
 self.ModalFeedback.Visible=notice~=nil;self.HadModalNotice=notice~=nil
 if notice then
  T.place(self.ModalFeedback,{X=bodyRect.X,Y=bodyRect.Y,W=bodyRect.W,H=50});self.ModalFeedbackTitle.Text=notice.Title;self.ModalFeedbackTitle.TextColor3=if notice.Icon=='Rare' then T.Rarity.Rare elseif notice.Major or notice.Icon=='Coin' then P.GoldDark elseif notice.Icon then P.Green else P.Ink;self.ModalFeedbackBody.Text=notice.Body;self.ModalSeal.Object.Visible=notice.Icon~=nil;if notice.Icon then self.ModalSeal:set(notice.Icon,notice.Tone);self.ModalSeal:animate(self:now()-notice.At,T.reduced(self.Player,self.Settings),notice.Major)end;self.ModalFeedbackTitle.Position=UDim2.fromOffset(if notice.Icon then 48 else 12,3);self.ModalFeedbackTitle.Size=UDim2.new(1,if notice.Icon then -60 else -24,0,22);self.ModalFeedbackBody.Position=UDim2.fromOffset(if notice.Icon then 48 else 12,24);self.ModalFeedbackBody.Size=UDim2.new(1,if notice.Icon then -60 else -24,0,24)
  bodyRect={X=bodyRect.X,Y=bodyRect.Y+56,W=bodyRect.W,H=math.max(64,bodyRect.H-56)}
 end
 if kind=='Map' then
  self.Body=T.make('Frame',self.Modal,{Name='ChartBody',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=13});T.place(self.Body,bodyRect)
  self.MapChart=MapView.new(self.Body,{Mode='Chart',Compact=false,Input=self.Input,WorldConfig=self.WorldConfig,ZIndex=14,OnWaypoint=function(position,name)
   if not self:_mapReady() or type(self.Actions.setWaypoint)~='function' then return false,'NavigationUnavailable'end
   local ok,why=self.Actions.setWaypoint(position,name);if ok==true then self:uiCue('UI.Select');self:_updateMaps()end;return ok,why
  end,OnClear=function()
   if not self:_mapReady() or type(self.Actions.clearWaypoint)~='function' then return false end
   local ok=self.Actions.clearWaypoint();if ok~=false then self:uiCue('UI.Select');self:_updateMaps()end;return ok
  end})
  self.NextStop=T.button(self.Body,'WhereNext','WHERE NEXT','primary',nil,function()
   local nextStop=self:_destination()
   if not nextStop or type(self.Actions.setWaypoint)~='function' then self:open('Research',true);return end
   if nextStop.Key~=self.StopKey then self:_syncStop();return end
   local ok,why=self.Actions.setWaypoint(nextStop.Position,nextStop.Name)
   if ok then self:_updateMaps();self:uiCue('UI.Select') else self:notify('Route unavailable',reason(why),'info') end
   self:_syncStop()
  end)
  self.StopClear=T.button(self.Body,'ClearStop','CLEAR','dark',nil,function()if self.MapChart then self.MapChart:ClearWaypoint();self:_syncStop() end end)
  self.MapChart:SetRect(self:_chartBody(bodyRect));self:_syncStop();self.MapChart:Update(self:_mapSnapshot())
  if gamepad then Gui.SelectedObject=self.MapChart.Hit or self.Close.Object end;return
 end
 local chat=self.Conversation
 local talking=chat and not chat.Browsing and Dialogue.valid(chat,self.Model,self.Player.Character)
 if garage and self.ModalLayout.Wide and not talking then
  local layout=table.clone(self.ModalLayout)
  if notice then
   if layout.CompactLandscape then
    -- Short-lived receipt feedback occupies the central hero only. The
    -- fixed overview stats and 44px action/rail never move or disappear.
    local r=layout.Preview;T.place(self.ModalFeedback,{X=r.X,Y=r.Y,W=r.W,H=50});layout.Preview={X=r.X,Y=r.Y+56,W=r.W,H=r.H-56}
   else
    for _,key in ipairs({'Detail','Rail'})do local r=layout[key];layout[key]={X=r.X,Y=r.Y+56,W=r.W,H=r.H-56}end
    local r=layout.Preview;layout.Preview={X=r.X,Y=r.Y+56,W=r.W,H=r.H-56}
   end
  end
  self.Wide=T.make('Frame',self.Modal,{Name='WideHangar',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),ZIndex=12})
  Views.renderHangarWide(self,self.Wide,layout,kind)
  for _,d in ipairs(self.Wide:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=12 end end
  if gamepad then local nextSel=focusAt(self.Wide,selectedPath);Gui.SelectedObject=nextSel or self.Close.Object end;self:_tutorialModalFocus(self.Wide)
  return
 end
 self.Body=T.scroller(self.Modal,'Content',bodyRect);self.Body.ZIndex=12
 if self.Model.Pending then local box=T.panel(self.Body,'PendingTransaction');box.Size=UDim2.new(1,-2,0,98);box.LayoutOrder=-100;local l=T.label(box,'Waiting for confirmation',18,{Bold=true});l.Position=UDim2.fromOffset(12,4);l.Size=UDim2.new(1,-24,0,34);local b=T.button(box,'Retry','RETRY SAME REQUEST','gold',nil,function()self:retryOwner()end);b.Object.Position=UDim2.fromOffset(12,44);b.Object.Size=UDim2.new(1,-24,0,44)end
 if kind=='More' then
  local pages={'Status','Merchants','Plots','Index','Settings'};local journalOpen=Journal.canOpen(self.Model);if journalOpen then table.insert(pages,5,'Quests')end;if self:_mapReady() then table.insert(pages,2,'Map')end;local v=self.Model.Vehicle;if v and (v.Phase=='Flight' or v.Phase=='Capture') then table.insert(pages,2,'Inventory')end;if v and v.Phase=='Flight' and self.Model.Private and type(self.Actions.visit)=='function' then table.insert(pages,1,'HomeDock')end;if journalOpen and self.Model.Private and self.Model.Private.DailyRewards then table.insert(pages,'DailyRewards')end;if self.Model:hasPasses() and type(self.Actions.refreshPassQuote)=='function' then table.insert(pages,'Passes')end;if self.Model:lureState(self:now()) and type(self.Actions.capture)=='function' then table.insert(pages,'Bait')end;local names={HomeDock={'Home dock','Home'},Status={'Sub status','Sub'},Merchants={'Merchants','Merchant'},Plots={'Harbor','Home'},Index={'Fish index','Index'},Quests={'Journal','Quest'},Settings={'Settings','Settings'},Inventory={'Cargo','Cargo'},DailyRewards={'Daily reward','Calendar'},Passes={'Passes','Coin'},Bait={'Bait','Fish'},Research={'Research','Sonar'},Events={'Ocean events','Award'},Map={'Chart','Map'}}
  local cols=if bodyRect.W>=352 then 3 else 2
  local row
  for i,k in ipairs(pages)do
   local col=(i-1)%cols;if col==0 then row=T.make('Frame',self.Body,{Name='MenuRow_'..tostring(i),Size=UDim2.new(1,-2,0,77),BackgroundTransparency=1,BorderSizePixel=0,LayoutOrder=#self.Body:GetChildren(),ZIndex=5})end
   local d=names[k] or {pretty(k),'Quest'};local txt=d[1]
   if k=='Quests' then local ready=Journal.questReady(self.Model);if ready>0 then txt..=' · '..tostring(ready)end elseif k=='DailyRewards' and self.Model.Private and self.Model.Private.DailyRewards and self.Model.Private.DailyRewards.CanClaim==true then txt='Daily · ready'end
   local o=T.button(row,k,txt,'paper',d[2],function()
    if k=='HomeDock' then
     local own=self.Model.Private;local current=self.Model.Vehicle
     if own and current and current.Phase=='Flight' then return self:visit(own.PlotId)end
     return false
    end
    return self:open(k,true)
   end)
   o.Object.Position=UDim2.new(col/cols,3,0,3);o.Object.Size=UDim2.new(1/cols,-6,0,71)
   o.Icon.Position=UDim2.new(.5,-17,0,6);o.Icon.Size=UDim2.fromOffset(34,34);o.Text.Position=UDim2.new(0,3,0,44);o.Text.Size=UDim2.new(1,-6,0,23);o.Text.TextSize=14
  end
 elseif talking then
  Views.conversation(self.Body,chat,function(option)
   self.Model:setMerchantClock(self:now())
   if self.Conversation~=chat or not Dialogue.choose(chat,self.Model,self.Player.Character,option) then return end
   if option=='leave' then self:open(nil,true);self:notify(U.MerchantNames[chat.Id],chat.Role.Goodbye,'info')
   else self:uiCue('UI.Select');self:refreshModal() end
  end)
 else Views.render(self,self.Body,kind,self.ModalLayout);if kind=='Bait' then self.LurePanelKey=self:_lureFingerprint()end end
 if kind=='Research'or kind=='Events'then self.JournalPanelKey=JournalViews.fingerprint(self,kind)else self.JournalPanelKey=nil end
 -- Render native GUI descendants above the modal backplate, preserving relative layers.
 for _,d in ipairs(self.Body:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=12 end end
 self.Body.CanvasPosition=prior
 if gamepad then
  local nextSel=focusAt(self.Body,selectedPath)
  if self.RestoreFish then
   local tile=self.Body:FindFirstChild(self.RestoreFish,true)
   nextSel=tile and tile:FindFirstChild('Details')
  end
  Gui.SelectedObject=nextSel or (talking and self.Body:FindFirstChild('Choice_shop',true)) or self.Close.Object end;self:_tutorialModalFocus(self.Body)
end
function C:start()
 if self.Live then return end;self.Live=true;self:_create();self.FrameChosen=false;self:_layout();self:_render()
 local function inputChanged()local n=inputMode();if n~=self.Input then self:_releaseAll();self.Input=n;self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end end;self:_connect(UIS.LastInputTypeChanged,inputChanged)
 local ok,signal=pcall(function()return UIS:GetPropertyChangedSignal('PreferredInput')end);if ok then self:_connect(signal,inputChanged)end
 for _,key in ipairs({'PreferredTransparency','PreferredTextSize','ReducedMotionEnabled'})do local yes,ev=pcall(function()return Gui:GetPropertyChangedSignal(key)end);if yes then self:_connect(ev,function()self:_applyComfort();self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end)end end
 self:_connect(UIS.InputEnded,function(i)local attackPointer=self.AttackPointerHeld[i];if attackPointer then self.AttackPointerHeld[i]=nil;local a=self.Model:attackPresentation(self:now(),attackPointer.RequestedSlot);local v=self.Model.Vehicle;if not attackPointer.Enabled or not v or attackPointer.Trip~=v.ExpeditionId or attackPointer.VehicleId~=v.VehicleId or attackPointer.Generation~=v.Generation or attackPointer.Epoch~=v.InputEpoch or not a or not a.Enabled or attackPointer.Session~=self.Model.SessionId or attackPointer.Phase~=(self.Model.Capture and self.Model.Capture.Phase) or attackPointer.TargetId~=a.TargetId or attackPointer.Slot~=a.Slot or attackPointer.WeaponId~=a.WeaponId or a.Intent=='Hold' then if attackPointer.RequestedSlot then self.SuppressWeaponUntil[attackPointer.RequestedSlot]=self:now()+.20 else self.SuppressAttackUntil=self:now()+.20 end end end;local heldPointer=self.PrimaryPointerHeld[i];if heldPointer then self.PrimaryPointerHeld[i]=nil;local phase=self.Model.Capture and self.Model.Capture.Phase;local presented=self.PrimaryPresentation;local v=self.Model.Vehicle;if not v or heldPointer.Trip~=v.ExpeditionId or heldPointer.VehicleId~=v.VehicleId or heldPointer.Generation~=v.Generation or heldPointer.Epoch~=v.InputEpoch or heldPointer.Session~=self.Model.SessionId or heldPointer.Phase~=phase or phase=='CHALLENGE' or heldPointer.Action~=(presented and presented.Action) or heldPointer.TargetId~=(presented and presented.TargetId) then self.SuppressPrimaryUntil=self:now()+.20 end end;local skillSource=self.ChallengePointer[i];if skillSource then self.ChallengePointer[i]=nil;self.SuppressPrimaryUntil=self:now()+.20;self:challengeIntent(false,skillSource)end;local source=self.TetherPointer and self.TetherPointer[i];if source then self.TetherPointer[i]=nil;self.TetherHolds[source]=nil;if source=='Pointer:Pull' then self.SuppressPrimaryUntil=self:now()+.20 else self.SuppressSecondaryUntil=self:now()+.20 end;self:_reel(true)end;local control=self.ControlPointer and self.ControlPointer[i];if control then self.ControlPointer[i]=nil;if attackPointer then if attackPointer.RequestedSlot then self.SuppressWeaponUntil[attackPointer.RequestedSlot]=self:now()+.20 else self.SuppressAttackUntil=self:now()+.20 end else self.SuppressPrimaryUntil=self:now()+.20 end;self:controlIntent(false,control)end;for name,j in pairs(self.Joysticks)do if j.Input==i then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end;for name,h in pairs(self.Held)do if h.Input==i then h.Input=nil;h.AimDepth=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end end)
 self:_connect(UIS.WindowFocusReleased,function()self:_releaseAll()end)
 self:_connect(UIS.InputBegan,function(i,handled)
  if UIS:GetFocusedTextBox() then return end
  if self.Model.Panel=='Map' and self.MapChart and (i.KeyCode==Enum.KeyCode.Delete or i.KeyCode==Enum.KeyCode.Backspace) and not UIS:GetFocusedTextBox() then self.MapChart:ClearWaypoint();return end
  if self.Model.Panel=='Map' and self.MapChart and i.UserInputType==Enum.UserInputType.Gamepad1 then
   local v=({[Enum.KeyCode.DPadUp]={0,-1},[Enum.KeyCode.DPadDown]={0,1},[Enum.KeyCode.DPadLeft]={-1,0},[Enum.KeyCode.DPadRight]={1,0}})[i.KeyCode]
   if v and Gui.SelectedObject==self.MapChart.Hit then self.MapChart:MoveCursor(v[1],v[2]);return
   elseif i.KeyCode==Enum.KeyCode.ButtonX then self.MapChart:ClearWaypoint();return end
  end
  if handled then return end;if self.Model:mode()=='Recovery' and self.LeaveConfirmation and (i.KeyCode==Enum.KeyCode.Escape or i.KeyCode==Enum.KeyCode.ButtonB)then self:cancelLeaveConfirmation();return end;if self.Model.Panel and (i.KeyCode==Enum.KeyCode.Escape or i.KeyCode==Enum.KeyCode.ButtonB) then if self.AbilityTooltipDismiss and self.AbilityTooltipDismiss()then return end;self:open(nil,true)end
 end)
 self:_connect(self.Root:GetPropertyChangedSignal('AbsoluteSize'),function()self:_releaseAll();self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end)
 local elapsed=0;self:_connect(Run.RenderStepped,function(dt)
  if not self.Live then return end;self:_visualStep()
  if self:_touchAim() and self.Input=='Touch' and not self.Model.Panel and type(self.Actions.aimDelta)=='function' then local j=self.Joysticks.RightStick;local depth=0;for _,h in pairs(self.Held)do if h.Input and h.AimDepth then depth+=h.Value end end;if (j and j.Input) or depth~=0 then local d=math.min(dt,.05)*3;self.Actions.aimDelta(if j and j.Input then j.X*d else 0,if j and j.Input then j.Y*d else 0,math.clamp(depth,-1,1)*d)end end
  if self.ChallengeHold then self:_stepChallenge()end;if self:_tetherActive() and next(self.TetherHolds) then self:_reel(false)end;if next(self.ControlHolds) then self:_stepControl()end
  elapsed+=dt;if elapsed>=.18 then elapsed=0;
   if self.HudRaster then
    if not self.Screen or not self.Screen.Parent then self:_stopHudRaster()
    else local ok=pcall(self.HudRaster.Update,self.HudRaster);if not ok then self:_stopHudRaster()end end
   end
   self:_lureUpdate(nil);self:_render();self:_refreshLurePanel();self:_refreshJournalPanel();if self.Model.Panel and self.HadModalNotice and (not self.Notice or self.Notice.Until<=self:now()) then self:refreshModal()end end
 end)
end
function C:_stopHudRaster()
 local provider=self.HudRaster;self.HudRaster=nil
 Hud.UnbindPrivateRasterProvider(self.Screen)
 if provider then pcall(provider.Destroy,provider)end
end
function C:destroy()
 if not self.Live then return end;self.Live=false;self:_stopHudRaster();self:_destroyMapChart();if self.MapMiniView then self.MapMiniView:Destroy();self.MapMiniView=nil end;self.MapMiniOpen=false;if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;if self.DockReceiptView then self.DockReceiptView:Destroy();self.DockReceiptView=nil end;self.DockReceipts:clear();self:_clearTutorialWorld(false);self:_clearTutorialUI();self:_releaseAll();if type(self.Actions.setContext)=='function' then self.Actions.setContext('Flight')end;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(true)end
 for _,c in ipairs(self.Connections)do c:Disconnect()end;table.clear(self.Connections);if self.Screen then self.Screen:Destroy();self.Screen=nil end;self:_clearDamageFeedback();if self.ImpactScreen then self.ImpactScreen:Destroy();self.ImpactScreen=nil end;self.ImpactEdges={};self.HudTransparencyNodes=nil;self.Root=nil
end
return C
