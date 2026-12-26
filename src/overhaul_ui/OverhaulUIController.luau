--!nonstrict
-- Actual V1.2 presentation/input adapter. Bootstrap supplies admitted-session,
-- world-context and remote/controller actions. Never duplicated network listeners.
local Players=game:GetService('Players');local UIS=game:GetService('UserInputService');local Run=game:GetService('RunService');local Gui=game:GetService('GuiService');local Http=game:GetService('HttpService')
local L=require(script.Parent.OverhaulUILayout);local U=require(script.Parent.OverhaulUIModel);local T=require(script.Parent.OverhaulUITheme);local Views=require(script.Parent.OverhaulUIViews);local P=T.Colors
local C={};C.__index=C
local function inputMode()local ok,pref=pcall(function()return UIS.PreferredInput end);if ok and pref then local name=tostring(pref);if name:find('Touch') then return 'Touch' elseif name:find('Gamepad') then return 'Gamepad' elseif name:find('Keyboard') then return 'Keyboard' end end;local input=UIS:GetLastInputType();if input==Enum.UserInputType.Touch then return 'Touch' elseif tostring(input):find('Gamepad') then return 'Gamepad' elseif UIS.TouchEnabled and not UIS.KeyboardEnabled and not UIS.GamepadEnabled then return 'Touch' end;return 'Keyboard'end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<=1e12 end
local function pretty(s)return type(s)=='string' and (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' ')) or '—'end
local reasons={MerchantUnavailable="Merchant is not ready yet",RateLimited="Please try again",CrashSettlementPending="Waiting for the cargo record",CrashRecoveryRequired="Resolve your cargo first",NoCrashRecovery="Waiting for the recovery record",StaleCrashRecovery="Refreshing your cargo decision",SequenceMismatch="Refreshing your collection",StaleSequence="Refreshing your collection",CaptureWindowExpired="The fish got away",CargoWeightFull="Cargo weight full · Return home",CargoOverLimit="Unload your cargo",CaptureCooldown="Choose another fish",FishFled="Choose another fish",WindowClosing="Time is nearly up",MissedVolume="Line up the capture volume",InterruptedByAttack="Move clear of the attack",ReadAttackOrExpose="Dodge, then capture during recovery",OutsideReach="Approach the target",Obstructed="Move around the obstacle",EnergyOverCapacity="That loadout exceeds Energy capacity",GearProficiencyRequired="Earn more gear mastery",GearAlreadyEquipped="Remove the item from its other slot first",DepthRatingExceeded="Depth rating reached",SavePending='Saving your progress…',ProfileBusy='Previous request still settling',OwnerInteractionRequired='Move to the correct station in your aquarium',DockRequired='Return to your dock',PodsFull='Pods full · Return home',ContainmentFull='Containment full',CertificationRequired='Different water certification required',NotInRange='Move nearer to the creature',TargetLocked='Select a visible creature',Guarded='Lower the creature’s guard first',NotStunned='Wait for the exposed window',Miss='Line up your capture and try again',UnloadFirst='Dock and unload your pods',InsufficientCoins='Not enough Coins',ConfirmRareSale='Confirm the specimen sale',PreviewOnly='This room opens in a later expansion',TankOccupied='That tank is occupied',TankLocked='Unlock this tank’s room',IncompatibleWater='This specimen needs different water',ProfileUnavailable='Collection currently unavailable',StalePlot='Your plot changed. Reopen the panel.'}
local function reason(x)return reasons[x] or pretty(x)end
local function show(o,v)if o then o.Visible=v==true end end
local function rectText(parent,text,size,x,y,w,h,opts)local l=T.label(parent,text,size,opts);l.Position=UDim2.fromOffset(x,y);l.Size=UDim2.new(1,-x-w,0,h);return l end
function C.new(o)
 assert(type(o)=='table' and type(o.Actions)=='table' and type(o.Catalog)=='table','V12 UI requires injected actions and shared AquariumCatalog')
 local self=setmetatable({},C);self.Player=o.Player or Players.LocalPlayer;self.World=o.World or workspace;self.UserId=if type(o.OwnerUserId)=="number" then o.OwnerUserId else self.Player.UserId;self.Actions=o.Actions;self.Catalog=o.Catalog;self.Frames=o.Frames or {};self.Settings=o.Settings or {};self.Model=U.new(self.UserId);self.Model.Catalog=self.Catalog;self.Widgets={};self.Buttons={};self.Connections={};self.Held={};self.Joysticks={};self.TetherHolds={};self.LastReelAt=0;self.ControlHolds={};self.LastControlAt=0;self.SeenResults={};self.Input=inputMode();self.Live=false;return self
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
function C:_capture(action,extra)if (self.Model:mode()=='Crash' or self.Model:mode()=='Recovery') and not (action=='Control' and extra and extra.Intent=='Release') then return false end;if type(self.Actions.capture)=='function' then return self.Actions.capture(action,extra or {})end;return false end
function C:visit(id)if id~=nil and type(self.Actions.visit)=='function' then local ok=self.Actions.visit(id);if ok~=false then self:open(nil,true);return true end;self:notify('Route unavailable','Wait for the harbor marker to load.','info')end;return false end
local receiptIcons={CollectIncome='Coin',BuyAccreditation='Award',BuyRoom='Build',BuyTank='Build',BuyDecoration='Build',Exhibit='Fish',Sell='Coin',BuyFrame='Sub',LevelFrame='Sub',PromoteFrame='Award',ClaimQuest='Award',ClaimDailyReward='Award',BuyModule='Supplies',EquipModule='Supplies',UpgradeWeapon='Ability',BuyWeapon='Ability',EquipWeapon='Ability'}
local rareTone=Color3.fromRGB(197,170,248)
function C:notify(title,body,kind,visual)
 if not self.Live then return end;visual=visual or {};local now=self:now();local icon=if kind=='success' then visual.Icon or 'Award' else nil;local tone=if icon=='Rare' then rareTone elseif icon=='Coin' or visual.Major then P.Gold else P.Mint
 self.Notice={Title=title,Body=body or '',Kind=kind,Icon=icon,Tone=tone,Major=visual.Major==true,At=now,Until=now+4.5};self:_render()
 if icon then local seal=if self.Model.Panel then self.ModalSeal else self.NoticeSeal;T.pop(seal and seal.Object,'receipt',T.reduced(self.Player,self.Settings))end
end
-- Presentation-only feedback follows accepted receipts, never pending requests.
-- The wallet keeps its exact existing rectangle; temporary award amount replaces
-- its income subtitle instead of adding another toast, chip or floating popup.
function C:_updateWalletVisual()
 if not self.Layout or not self.WalletText then return end;local p=self.Model.Private;local now=self:now();local coins=p and p.Coins
 if self.WalletMotion and finite(coins) then local d=self.WalletMotion;local t=math.clamp((now-d.At)/.30,0,1);if T.reduced(self.Player,self.Settings) then t=1 end;coins=d.From+(d.To-d.From)*(1-(1-t)^3);if t>=1 then self.WalletMotion=nil end end
 self.WalletText.Text=U.coins(coins);local award=self.WalletReward;if award and now>=award.Until then self.WalletReward=nil;award=nil end
 local income=self.Model:mode()=='Aquarium' and p and p.Aquarium and p.Aquarium.CoinsPerMin;local showRate=self.Layout.Wallet.W>=94 and (award~=nil or finite(income) and income>0)
 self.WalletRate.Visible=showRate;self.WalletText.Size=UDim2.new(1,-40,if showRate then 0 else 1,if showRate then 24 else -6)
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
 if self.HullRim then self.HullRim.Color=P.HudEdge;self.HullRim.Thickness=1.2 end
 if self.ShieldRim then self.ShieldRim.Color=P.HudEdge;self.ShieldRim.Thickness=1 end
 self:_updateImpact(self:now())
end
function C:_visualStep()
 if not self.Live or not self.Layout then return end
 local now=self:now();local reduced=T.reduced(self.Player,self.Settings)
 if self.Impact then self:_updateImpact(now)end
 if self.WalletMotion or self.WalletReward then self:_updateWalletVisual()end;if reduced and self.WalletCoin then T.pop(self.WalletCoin,'receipt',true)end
 local notice=self.Notice;if notice and notice.Icon and now<notice.Until then local seal=if self.Model.Panel then self.ModalSeal else self.NoticeSeal;if seal and seal.Object.Visible then if reduced then T.pop(seal.Object,'receipt',true)end;seal:animate(now-notice.At,reduced,notice.Major)end end
 if self.DamageUntil and self.HullRim and self.ShieldRim then
  local active=now<self.DamageUntil;local pulse=if active and not reduced then math.clamp((self.DamageUntil-now)/1.25,0,1)else 0
  self.HullRim.Color=if active and self.DamageKind=='Hull' then P.Coral else P.HudEdge;self.HullRim.Thickness=1.2+(if self.DamageKind=='Hull' then pulse*1.3 else 0);self.HullRim.Transparency=.20
  self.ShieldRim.Color=if active and self.DamageKind=='Shield' then P.Cyan else P.HudEdge;self.ShieldRim.Thickness=1+(if self.DamageKind=='Shield' then pulse*1.3 else 0);self.ShieldRim.Transparency=.42
  if not active then self.DamageUntil=nil;self.DamageKind=nil end
 end
end
function C:setSession(id)
 if self.Model:setSession(id) then self:_releaseAll();self.SeenResults={};self.SaleConfirm=nil;self.DecorSocket=nil;self.Notice=nil;self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self.WalletReward=nil;self.WalletMotion=nil;self:_clearDamageFeedback();self.FrameChosen=false;self.AnimalPage=1;self.LastCapturePhase=nil;self.CrashSeen=nil;self.RecoveryFailure=nil;self.Purchase=nil;self.ExpansionRoom=nil;self:open(nil);self:_render()end
end
function C:applyVehicle(v)
 local prior=self.Model.Vehicle
 if not self.Model:vehicle(v) then return false end
 if not impactSame(prior,v) or (not impactActive(v) and v.Phase~='Crash') then self:_clearDamageFeedback()end
 local kind,ratio=impactLoss(prior,v)
 if kind then self.DamageUntil=self:now()+1.25;self.DamageKind=kind;self:_startImpact(kind,ratio)end
 if prior and (prior.Generation~=v.Generation or prior.ExpeditionId~=v.ExpeditionId) then self:_releaseAll();self.SeenResults={};self.LastCapturePhase=nil;self.CrashSeen=nil end
 if U.isCrash(v) then
  local key=tostring(v.Generation)..":"..tostring(v.VehicleId)..":"..tostring(v.CrashSequence)
  if self.CrashSeen~=key then
   self.CrashSeen=key;self.RecoveryFailure=nil;self:_releaseAll();if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;self.Model.Panel=nil;self.ShowFullAnimals=false;self.Notice=nil;self:_clearTutorialWorld(true);self:_clearTutorialUI()
   if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.Screen) then Gui.SelectedObject=nil end
  end
 elseif v.Phase=="Docked" and v.LastRecovery=="Crash" and self.CrashSeen and v.DockBusy~=true and v.CrashRecoveryPending~=true then
  local key=tostring(v.Generation)..":"..tostring(v.VehicleId)..":"..tostring(v.CrashSequence)
  if self.CrashSeen==key then self.CrashSeen=nil;self:notify("BACK AT THE DOCK",if v.DockBusy then "Unloading your pods…" else "Your submarine is repaired","info")end
 end
 self:_render();return true
end
function C:applyCapture(v)
 if not self.Model:capture(v) then return false end
 if v.Phase~="TETHER" then table.clear(self.TetherHolds);self.TetherLastIntent=nil end
 local result=v.Result
 if v.Phase=='RESULT' and type(result)=='table' and result.Outcome=='Secured' and type(result.ReceiptId)=='string' and not self.SeenResults[result.ReceiptId] then
  self.SeenResults[result.ReceiptId]=true;local d=self.Catalog.Species[result.SpeciesId];local rare=d and (d.Rarity=='Rare' or d.Rarity=='Apex');local major=rare==true or result.FirstDiscovery==true or result.Quality=='Perfect';self:notify(if rare then string.upper(d.Rarity)..' SPECIMEN SECURED!' elseif result.FirstDiscovery==true then 'NEW SPECIES SECURED!' elseif result.Quality=='Perfect' then 'PERFECT CAPTURE!' else 'SPECIMEN SECURED', (d and d.Name or 'Specimen')..' · '..tostring(result.SizeClass)..(result.Count and result.Count>1 and ' ×'..result.Count or '')..' · In your pod','success',{Icon=if rare or result.FirstDiscovery==true then 'Rare' else 'Fish',Major=major})
 elseif v.Phase=='MISSED' and self.LastCapturePhase~='MISSED' then if v.Reason=='CaptureWindowExpired' then self:notify('GOT AWAY','Find another fish','info')else self:notify('Try again',reason(v.Reason),'info')end end
 self.LastCapturePhase=v.Phase;self:_render();return true
end
function C:_walletTransition(before,after)
 if finite(before) and finite(after) and before~=after and not T.reduced(self.Player,self.Settings) then self.WalletMotion={From=before,To=after,At=self:now()}else self.WalletMotion=nil end
end
function C:applyProfile(p)
 local priorState=self.Model.Private;local prior=priorState and priorState.Coins
 if not self.Model:profile(p) then return false end
 if priorState and (priorState.Generation~=p.Generation or priorState.PlotId~=p.PlotId) then self.PendingMerchant=nil;self.MerchantRequestedAt=nil end
 self:_syncPreferences(p.Preferences)
 if prior~=p.Coins then self:_walletTransition(prior,p.Coins)end
 if priorState and p.Trophies and p.Trophies.MiremawKeeper==true and not (priorState.Trophies and priorState.Trophies.MiremawKeeper==true) then self:notify("MIREMAW KEEPER","Trophy banked at the dock", "success",{Icon='Award',Major=true})end
 if not self.FrameChosen then self.Model.SelectedFrame=p.ActiveFrame or U.FrameOrder[1];self.FrameChosen=true end
 self:_render();local changed=not priorState or priorState.Generation~=p.Generation or priorState.Revision~=p.Revision or (self.Model.Panel=="Manage" and priorState.Aquarium and p.Aquarium and priorState.Aquarium.UnclaimedCoins~=p.Aquarium.UnclaimedCoins);if changed and self.Model.Panel and not UIS:GetFocusedTextBox() then self:refreshModal()end;return true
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
 if mode~=nextMode then self:open(nil)elseif self.Model.Panel=="Visit" and (not prior or not self.Model.ViewedPlot or prior.Revision~=self.Model.ViewedPlot.Revision) then self:refreshModal()end;self:_render();return true
end
function C:_completeMerchantOpen()
 local id=self.PendingMerchant;local state=self.Model.Merchant
 if not id or not self.MerchantRequestedAt or self:now()-self.MerchantRequestedAt>4 or not state or state.Accepted~=true or state.ActiveMerchantId~=id or not self.Model:merchantValid(id) then return false end
 self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self.Model.SelectedFrame=self.Model.Private.ActiveFrame or self.Model.SelectedFrame;self.Model.SelectedSlot=1
 return self:open(U.MerchantPanels[id],true)
end
function C:applyMerchantState(dto)
 if not self.Model:merchantState(dto,self:now()) then return false end
 if dto.Accepted==false and self.PendingMerchant then self.PendingMerchant=nil;self.MerchantRequestedAt=nil;self:notify('Dealer unavailable',reason(dto.Reason),'info')end
 if not self:_completeMerchantOpen() then self:_render();if self.Model.Panel then self:refreshModal()end end;return true
end
function C:requestMerchant(id)
 self.Model:setMerchantClock(self:now());if type(self.Actions.openMerchant)~='function' or not self.Model:nearMerchant(id) then return false end
 if self.PendingMerchant==id and self.MerchantRequestedAt and self:now()-self.MerchantRequestedAt<2 then return false end
 self.PendingMerchant=id;self.MerchantRequestedAt=self:now();if self.Actions.openMerchant(id)==false then self.PendingMerchant=nil;self.MerchantRequestedAt=nil;return false end;self:_render();return true
end
function C:setContext(c)
 self.Model:setContext(c);self.Model:setMerchantClock(self:now());if self:_completeMerchantOpen() then return end;self:_render();if self.Model.Panel and not UIS:GetFocusedTextBox() then self:refreshModal()end
end
function C:applyOwnerReceipt(ack)
 local pending=self.Model.Pending;local before=self.Model.Private and self.Model.Private.Coins;if not self.Model:receipt(ack) then return false end;local after=self.Model.Private and self.Model.Private.Coins;if before~=after then self:_walletTransition(before,after)end
 local result=ack.Result;self.SaleConfirm=nil
 if pending and pending.Action=="UpdatePreferences" and not self.Model.Pending then self.PendingPreference=nil;self:_syncPreferences(self.Model.Private and self.Model.Private.Preferences,true)end
 if pending and pending.Action=='ResolveCrash' then
  if ack.Ok==true then self.RecoveryFailure=nil
  elseif not self.Model.Pending then
   self.RecoveryFailure=reason(ack.Reason)
   if (ack.Reason=='NoCrashRecovery' or ack.Reason=='StaleCrashRecovery' or ack.Reason=='StaleSequence' or ack.Reason=='SequenceMismatch' or ack.Reason=='InsufficientCoins') and type(self.Actions.requestPlots)=='function' then self.Actions.requestPlots()end
  end
 end
 if ack.Ok==true and pending.Action=='ResolveCrash' then
  self.CrashSeen=nil;local d=type(result)=='table' and result or {};local recovered=pending.Payload.Choice=='Recover'
  self:notify(if recovered then 'CARGO RECOVERED' else 'CARGO LEFT BEHIND',if finite(d.Count) then tostring(d.Count)..' fish '..(if recovered then 'returned to your collection' else 'lost on this expedition') else (if recovered then 'Returned to your collection' else 'Cargo lost on this expedition'),'info')
 elseif ack.Ok==true then
  local action=pending.Action;local label=({CollectIncome='TREASURY COLLECTED',BuyAccreditation='ACCREDITATION EARNED!',BuyRoom='NEW AQUARIUM WING!',Exhibit='EXHIBIT OPEN!',Sell='SPECIMEN SOLD',BuyFrame='FRAME UNLOCKED!',LevelFrame='FRAME LEVEL UP!',PromoteFrame='RANK PROMOTED!',ClaimQuest='REWARD CLAIMED!',BuyDecoration='DECORATION PLACED',Feature='FEATURED SPECIMEN UPDATED',BuyTank='NEW TANK INSTALLED',RemoveTank='TANK REMOVED',BuyModule='MODULE UPGRADED',EquipModule='MODULE INSTALLED',RemoveModule='MODULE STORED',BuyWeapon='GEAR ACQUIRED',EquipWeapon='LOADOUT UPDATED',RemoveWeapon='GEAR REMOVED',UpgradeWeapon='GEAR UPGRADED',ClaimDailyReward='DAILY REWARD COLLECTED',SkipTutorial='TUTORIAL SKIPPED',UpdatePreferences='PREFERENCE SAVED'})[action] or 'CHANGE CONFIRMED'
  local text=if type(result)=='table' and finite(result.CoinsAwarded) and result.CoinsAwarded>0 then '+'..U.coins(result.CoinsAwarded)..' Coins' elseif type(result)=='table' and finite(result.CoinsSpent) and result.CoinsSpent>0 then U.coins(result.CoinsSpent)..' Coins spent' else 'Saved to your collection'
  local awarded=type(result)=='table' and finite(result.CoinsAwarded) and result.CoinsAwarded>0;if awarded then local now=self:now();self.WalletReward={Amount=result.CoinsAwarded,At=now,Until=now+1.8};T.pop(self.WalletCoin,'receipt',T.reduced(self.Player,self.Settings))end;local major=action=='BuyAccreditation' or action=='BuyRoom' or action=='BuyFrame' or action=='PromoteFrame';self:notify(label,text,'success',{Icon=if awarded then 'Coin' else receiptIcons[action] or 'Award',Major=major})
 else self:notify(if self.Model.Pending then 'SAVING IN PROGRESS' else 'Could not complete that',reason(ack.Reason),'info')end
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
 if a.Action=='Merchant:Open' then return self:requestMerchant(a.MerchantId) elseif a.Action and a.Action:sub(1,6)=='Panel:' then local panel=a.Action:sub(7);if panel=='Expansion' then self.ExpansionRoom=a.RoomId;self.ExpansionTank=a.TankId end;if panel=='Animals' and self.Model.Context.NearTankId then local tank=self.Model.Private and self.Model.Private.Aquarium.Tanks[self.Model.Context.NearTankId];self.Model.SelectedSpecimen=tank and tank.SpecimenId;self.AnimalFilter=if self.Model.SelectedSpecimen then 'Exhibited' else 'Stored';if not self.Model.SelectedSpecimen and self.Model:tutorial() then local _,id=self.Model:firstCompatibleTank(self.Catalog);self.Model.SelectedSpecimen=id end elseif panel=='Build' then self.DecorSocket=self.Model.Context.NearSocketId end;self:open(panel,true)
 elseif a.Action and a.Action:sub(1,6)=='Guide:' then local kind=a.Action:sub(7);if type(self.Actions.guideStation)=='function' then if self.Actions.guideStation(kind,if kind=='Tank' then a.TargetId or 'TankStarterA' elseif kind=='Merchant' then a.TargetId else nil)==false then self:notify('Marker unavailable','Wait for your harbor to finish loading.','info')end end
 elseif a.Action=='VisitHome' or a.Action=='PlotHome' then local p=self.Model.Private;if p then self:visit(p.PlotId)end
 elseif a.Action and a.Action:sub(1,6)=='Owner:' then self:owner(a.Action:sub(7),{})
 elseif a.Action=='Capture:Reel' then return false -- Hold/release owns the real tether input.
 elseif a.Action=='Capture:Control' then if a.WeaponId=='ArcLance' then return false else self:_capture('Control',{TargetId=a.TargetId,Slot=a.Slot,Intent='Tap'})end
 elseif a.Action and a.Action:sub(1,8)=='Capture:' then local command=a.Action:sub(9);self:_capture(command,if command=='Enter' then {TargetId=a.TargetId} else {})
 elseif a.Action=='Weapon:Fire' and type(self.Actions.weapon)=='function' then self.Actions.weapon('Fire',{TargetId=a.TargetId})
 elseif a.Action then self:invoke(a.Action,a.Value)end
 return true
end
function C:primaryAction()return self:_primary()end
function C:contextAction()local a=self.Model:primary(self:now());local mode=self.Model:mode();local ctx=self.Model.Context;if a.Enabled and (a.Action=='Board' or a.Action=='Dock' or a.Action=='Merchant:Open' or (a.Action and a.Action:sub(1,6)=='Guide:') or a.Action=='VisitHome' or (mode=='Aquarium' and (ctx.NearRegister or ctx.NearBuild or ctx.NearTankId or ctx.NearSocketId or ctx.NearExpansionRoomId or ctx.NearExpansionTankId))) then return self:_primary()end;return false end
function C:captureToggle()local c=self.Model.Capture;if self.Model.Panel or not c then return false end;if c.Phase=='AIM' then return self:_capture('Cancel',{}) end;if c.Phase=='IDLE' and self.Model.Selection and self.Model.Selection.CanEnter then return self:_capture('Enter',{TargetId=self.Model.Selection.Target.Id})end;return false end
function C:applyResearch(snapshot)
 local old=self.Model.Research;if not self.Model:research(snapshot) then return false end
 if old then local completed={};for _,d in ipairs(old.Sites)do completed[d.Id]=d.Completed end;for _,d in ipairs(snapshot.Sites)do if d.Completed==true and completed[d.Id]==false then self:notify('SURVEY RECORDED',d.Name or pretty(d.Id),'success',{Icon='Award',Major=true})end end end
 self:_render();if self.Model.Panel=='Research' and (not old or old.Revision~=snapshot.Revision) then self:refreshModal()end;return true
end
function C:applyResearchState(snapshot)return self:applyResearch(snapshot)end
function C:applyWorldEvent(snapshot)
 local old=self.Model.WorldEvent;if not self.Model:worldEvent(snapshot) then return false end;self:_render();if self.Model.Panel=='Events' and (not old or old.Revision~=snapshot.Revision) then self:refreshModal()end;return true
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
function C:controlIntent(active,source)
 if type(source)~='string' then return false end
 if not active then local old=self.ControlHolds[source];self.ControlHolds[source]=nil;if old then self:_capture('Control',{TargetId=old.TargetId,Slot=old.Slot,Intent='Release'});return true end;return false end
 if next(self.ControlHolds) and not self.ControlHolds[source] then return false end
 local a=self.Model:primary(self:now());if a.Action~='Capture:Control' or a.WeaponId~='ArcLance' or not a.Enabled or self.Model.Panel then return false end
 self.ControlHolds[source]={TargetId=a.TargetId,Slot=a.Slot};self.LastControlAt=self:now();self:_capture('Control',{TargetId=a.TargetId,Slot=a.Slot,Intent='Hold'});return true
end
function C:_stepControl()
 local c=self.Model.Capture;if not c or (c.Phase~='IDLE' and c.Phase~='AIM') or self.Model.Panel then if next(self.ControlHolds) then self:_releaseControl()end;return end
 if self:now()-self.LastControlAt<.125 then return end;self.LastControlAt=self:now()
 local t=c.Target or (self.Model.Selection and self.Model.Selection.Target);for _,h in pairs(self.ControlHolds)do local slot=self.Model:controlSlot(h.Slot);if not t or t.Id~=h.TargetId or (slot and slot.CanUseSelected==false and slot.Phase~="Channel") then self:_releaseControl();return end;self:_capture('Control',{TargetId=h.TargetId,Slot=h.Slot,Intent='Hold'})end
end
function C:_setAxis(axis,value,source)if type(self.Actions.setHeldAxis)=='function' then self.Actions.setHeldAxis(axis,value,source)end end
function C:_releaseAll()
 if next(self.TetherHolds) then table.clear(self.TetherHolds);if self:_tetherActive() then self:_capture("Reel",{Intent="Steady"})end end
 self.TetherPointer={};self.ControlPointer={};self:_releaseControl()
 for name,j in pairs(self.Joysticks)do if j.Input then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end
 for name,h in pairs(self.Held)do if h.Input then h.Input=nil;h.AimDepth=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end
end
function C:_context()
 local mode=self.Model:mode();local ctx=if self.Model.Panel or mode=='Crash' or mode=='Recovery' then 'InteractionModal' elseif mode=='Capture' or mode=='Boss' then 'Capture' else 'Flight'
 local function activeMode(m)return m=='Flight' or m=='Combat' or m=='Capture' or m=='Boss' end
 if ctx~=self.LastContext or activeMode(mode)~=activeMode(self.LastMode) then self:_releaseAll();self.TouchSteer=false;if type(self.Actions.setContext)=='function' then self.Actions.setContext(ctx)end end;self.LastContext=ctx;self.LastMode=mode
 local enabled=self.Model.Panel==nil and mode~="Crash" and mode~="Recovery";if enabled~=self.LastInputEnabled then self.LastInputEnabled=enabled;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(enabled)end end
end
function C:_heldButton(name,axis,value)
 local b=self.Buttons[name].Object;local h:any={Axis=axis,Value=value};self.Held[name]=h
 self:_connect(b.InputBegan,function(i)if i.UserInputType~=Enum.UserInputType.Touch or self.Model.Panel or not b.Visible then return end;if h.Input then return end;h.Input=i;h.AimDepth=axis=='Heave' and self.LastContext=='Capture' and not self.TouchSteer and self.Model.Capture and self.Model.Capture.Phase=='AIM';if not h.AimDepth then self:_setAxis(axis,value,'Touch:'..name)end end)
end
function C:_joystick(name,right)
 local b=T.make('Frame',self.Root,{Name=name,Active=true,BackgroundColor3=P.Deep,BackgroundTransparency=.28,BorderSizePixel=0,ZIndex=4});T.round(b,99);T.edge(b,P.Foam,2,.16)
 local ic=T.icon(b,if right then 'Sonar' else 'Sub',P.White);ic.Position=UDim2.fromScale(.29,.29);ic.Size=UDim2.fromScale(.42,.42)
 local knob=T.make('Frame',b,{Name='Thumb',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.48,.48),BackgroundColor3=P.Foam,BackgroundTransparency=.18,BorderSizePixel=0,ZIndex=6});T.round(knob,99);T.edge(knob,P.White,1.5)
 local j:any={Object=b,Knob=knob,Right=right,Axes=if right then {'Yaw','Pitch'} else {'Strafe','Surge'},X=0,Y=0};self.Joysticks[name]=j;self.Widgets[name]=b
 local function update(i)
  local topInset=Gui:GetGuiInset();local center=b.AbsolutePosition+b.AbsoluteSize*.5;local d=(Vector2.new(i.Position.X,i.Position.Y)-topInset-center)/math.max(1,b.AbsoluteSize.X*.38);if d.Magnitude>1 then d=d.Unit end
  j.X=if math.abs(d.X)<.10 then 0 else d.X;j.Y=if math.abs(d.Y)<.10 then 0 else -d.Y;knob.Position=UDim2.fromScale(.5+d.X*.32,.5+d.Y*.32)
  local capture=j.Right and self.LastContext=='Capture' and not self.TouchSteer;if not capture then self:_setAxis(j.Axes[1],j.X,'Touch:'..name);self:_setAxis(j.Axes[2],j.Y,'Touch:'..name)end
 end
 self:_connect(b.InputBegan,function(i)if i.UserInputType==Enum.UserInputType.Touch and not j.Input and b.Visible and not self.Model.Panel then j.Input=i;update(i)end end)
 self:_connect(UIS.InputChanged,function(i)if j.Input==i then update(i)end end)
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
 self.Root=T.make('Frame',self.Screen,{Name='HUD',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),Active=false})
 local objective=self:_button('Objective','OBJECTIVES','hud','Quest',function()self:_openObjective()end);objective.Text.TextSize=12
 local w=self:_panel('Wallet','hud');self.WalletEdge=w:FindFirstChildOfClass('UIStroke');local ic=T.icon(w,'Coin',P.Gold);self.WalletCoin=ic;ic.Position=UDim2.fromOffset(6,8);ic.Size=UDim2.fromOffset(28,28);self.WalletText=T.label(w,'—',17,{Bold=true,Color=P.HudText});self.WalletText.Position=UDim2.fromOffset(36,3);self.WalletText.Size=UDim2.new(1,-40,1,-6);self.WalletRate=T.label(w,'',11,{Bold=true,Color=P.Mint});self.WalletRate.Position=UDim2.fromOffset(36,25);self.WalletRate.Size=UDim2.new(1,-40,0,15);self.WalletRate.Visible=false
 self:_button('Index','INDEX','hud','Index',function()local v=self.Model.Vehicle;self:open(if v and (v.Phase=='Flight' or v.Phase=='Capture') then 'Inventory' else 'Index',true)end);self:_button('More','','hud','More',function()self:open('More',true)end)
 local region=self:_panel('Region','dark');self.RegionText=T.label(region,'THE HARBOR',16,{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center});self.RegionText.Size=UDim2.new(1,-12,1,-4);self.RegionText.Position=UDim2.fromOffset(6,2)
 local target=self:_panel('Target','hud');self.TargetName=rectText(target,'',17,12,3,12,24,{Bold=true,Color=P.HudText});self.TargetNote=rectText(target,'',12,12,26,12,26,{Color=P.HudMuted})
 self.CaptureCountdown=T.label(target,'',19,{Bold=true,Color=P.Gold,X=Enum.TextXAlignment.Right});self.CaptureCountdown.Position=UDim2.new(1,-72,0,3);self.CaptureCountdown.Size=UDim2.fromOffset(60,27);self.CaptureCountdown.Visible=false
 self.CaptureTime=T.bar(target,'CaptureTime',P.Gold,4);self.CaptureTime.Object.Position=UDim2.new(0,12,1,-6);self.CaptureTime.Object.Size=UDim2.new(1,-24,0,4);self.CaptureTime.Object.Visible=false
 self.Guard=T.bar(target,'Guard',P.Teal,7);self.Guard.Object.Position=UDim2.new(0,12,1,-14);self.Guard.Object.Size=UDim2.new(.63,-14,0,7);self.Stagger=T.bar(target,'Stagger',P.Gold,7);self.Stagger.Object.Position=UDim2.new(.63,3,1,-14);self.Stagger.Object.Size=UDim2.new(.37,-15,0,7)
 local n=self:_panel('Notice','hud');self.NoticeTitle=rectText(n,'',16,12,5,12,22,{Bold=true,Color=P.HudText});self.NoticeBody=rectText(n,'',13,12,26,12,28,{Color=P.HudMuted,Wrap=true});self.NoticeSeal=T.receiptSeal(n,'RewardSeal');self.NoticeSeal.Object.Position=UDim2.fromOffset(8,12);self.NoticeSeal.Object.Size=UDim2.fromOffset(32,32)
 -- An original round hull instrument with numeric state and a small shield
 -- beside it. Position stays left while respecting the touch joystick lane.
 local p=T.make('Frame',self.Root,{Name='Status',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=2});self.Widgets.Status=p
 local ring=T.make('Frame',p,{Name='HullInstrument',Size=UDim2.fromOffset(62,62),BackgroundColor3=P.Deep,BackgroundTransparency=.15,BorderSizePixel=0,ZIndex=3});T.round(ring,31);self.HullRim=T.edge(ring,P.HudEdge,1.2,.20);ring:SetAttribute('HUDTransparency',.15)
 local ticks={};for i=1,24 do local a=(i-1)*math.pi*2/24-math.pi/2;local t=T.make('Frame',ring,{Name='HullTick'..i,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(math.floor(31+math.cos(a)*25+.5),math.floor(31+math.sin(a)*25+.5)),Size=UDim2.fromOffset(3,7),Rotation=math.deg(a)+90,BackgroundColor3=P.Mint,BorderSizePixel=0,ZIndex=4});T.round(t,2);ticks[i]=t end
 self.HullLabel=T.label(ring,'HULL',10,{Bold=true,Color=P.HudText,X=Enum.TextXAlignment.Center,Z=5});self.HullLabel.Position=UDim2.fromOffset(10,13);self.HullLabel.Size=UDim2.fromOffset(42,13)
 self.HullNumber=T.label(ring,'100%',17,{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center,Z=5});self.HullNumber.Position=UDim2.fromOffset(6,26);self.HullNumber.Size=UDim2.fromOffset(50,24)
 self.Hull={set=function(_,ratio,clr)for i,t in ipairs(ticks)do local fraction=ratio*24-(i-1);t.BackgroundColor3=if fraction>0 then clr else P.HudEdge;t.BackgroundTransparency=if fraction>=1 then .02 elseif fraction>0 then .40 else .72 end end}
 local shield=T.panel(p,'ShieldInstrument','hud');self.ShieldRim=shield:FindFirstChildOfClass('UIStroke');shield.Position=UDim2.fromOffset(68,13);shield.Size=UDim2.new(1,-68,0,36);self.ShieldLabel=rectText(shield,'Shield',12,6,2,6,16,{Bold=true,Color=P.White});self.Shield=T.bar(shield,'ShieldBar',P.Cyan,6);self.Shield.Object.Position=UDim2.fromOffset(6,23);self.Shield.Object.Size=UDim2.new(1,-12,0,6)
 local pod=self:_panel('Pods','hud');self.PodText=T.label(pod,'',12,{Bold=true,Color=P.HudText,X=Enum.TextXAlignment.Center});self.PodText.Position=UDim2.fromOffset(4,0);self.PodText.Size=UDim2.new(1,-8,1,0)
 self:_button('Primary','SCAN','primary',nil,function()if self:now()>(self.SuppressPrimaryUntil or -1) then self:_primary()end end);self:_button('Secondary','EXIT','hud','Close',function()if self:now()<=(self.SuppressSecondaryUntil or -1) or self:_tetherActive() then return elseif self.LastContext=='Capture' then self:_capture('Cancel',{})else self:invoke('ReLevel')end end)
 self.TetherPointer={};self.ControlPointer={}
 for _,pair in ipairs({{'Primary','Pull'},{'Secondary','Ease'}})do local button=self.Buttons[pair[1]].Object;local intent=pair[2]
  self:_connect(button.InputBegan,function(i)if i.UserInputType==Enum.UserInputType.Touch or i.UserInputType==Enum.UserInputType.MouseButton1 then if self:_tetherActive() then local source='Pointer:'..intent;self.TetherPointer[i]=source;if intent=='Pull' then self.SuppressPrimaryUntil=self:now()+.20 else self.SuppressSecondaryUntil=self:now()+.20 end;self:tetherIntent(intent,true,source)elseif intent=='Pull' and self:controlIntent(true,'Pointer:Control') then self.ControlPointer[i]='Pointer:Control';self.SuppressPrimaryUntil=self:now()+.20 end end end)
 end
 self:_button('Sonar','SCAN','hud','Sonar',function()self:_capture('Sonar',{})end);self:_button('Ability','ABILITY','hud','Ability',function()if type(self.Actions.useAbility)=='function' then self.Actions.useAbility()end end)
 for i=1,2 do self:_button('Weapon'..i,'SLOT '..i,'hud','Weapon'..i,function()self:selectControlSlot(i) end)end
 self:_button('Rise','RISE','dark','Up');self:_button('Dive','DIVE','dark','Down');self:_button('RollLeft','ROLL','dark','RollLeft');self:_button('RollRight','ROLL','dark','RollRight')
 self:_button('AimToggle','AIM','hud','Sonar',function()self:_releaseAll();self.TouchSteer=not self.TouchSteer;self:_render();self:uiCue('UI.Select')end)
 self:_heldButton('Rise','Heave',1);self:_heldButton('Dive','Heave',-1);self:_heldButton('RollLeft','Roll',-1);self:_heldButton('RollRight','Roll',1);self:_joystick('LeftStick',false);self:_joystick('RightStick',true)
 local hint=self:_panel('LeftHint','dark');self.HintText=T.label(hint,'',12,{Wrap=true,Color=P.White,X=Enum.TextXAlignment.Center});self.HintText.Size=UDim2.new(1,-14,1,-6);self.HintText.Position=UDim2.fromOffset(7,3)
 for _,pair in ipairs({{'Build','BUILDER','Build'},{'Animals','ANIMALS','Fish'},{'Supplies','SUPPLIES','Supplies'},{'Manage','MANAGE','Manage'}})do local name=pair[1];self:_button(name,pair[2],'hud',pair[3],function()if name=='Build' then if type(self.Actions.guideStation)=='function' then self.Actions.guideStation('Merchant','AquariumContractor')end else self:open(name,true)end end)end
 self:_button('PlotDirectory','HARBOR','hud','Home',function()self:open('Plots',true)end);self:_button('Quickbar','MERCHANTS','hud','Hangar',function()self:open('Merchants',true)end)
 local visitor=self:_panel('Visitor','hud');self.VisitorText=T.label(visitor,'',15,{Bold=true,Wrap=true,Color=P.HudText});self.VisitorText.Position=UDim2.fromOffset(12,4);self.VisitorText.Size=UDim2.new(1,-24,1,-8)
 self:_button('VisitBack','VIEW EXHIBITS','hud','Fish',function()self:open('Visit',true)end)
 -- A center aim mark indicates capture context only. Exact 3D aim volume
 -- and target ray are drawn by the real capture controller.
 local aim=T.make('Frame',self.Root,{Name='Reticle',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=3});self.Widgets.Reticle=aim
 for i=0,3 do local pivot=T.make('Frame',aim,{BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Rotation=i*90,ZIndex=3});local mark=T.make('Frame',pivot,{BackgroundColor3=P.White,BorderSizePixel=0,Position=UDim2.fromScale(.4,.03),Size=UDim2.fromScale(.2,.035),ZIndex=4});T.round(mark,3);T.edge(mark,P.Deep,1,.2)end
 local dot=T.make('Frame',aim,{BackgroundColor3=P.Foam,BorderSizePixel=0,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(5,5),ZIndex=4});T.round(dot,99)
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
 self.ModalLayer=T.make('Frame',self.Screen,{Name='InteractionModal',Visible=false,Active=true,BackgroundColor3=P.Shadow,BackgroundTransparency=.38,Size=UDim2.fromScale(1,1),BorderSizePixel=0,ZIndex=10});self.Modal=T.panel(self.ModalLayer,'Dialog','solid');self.Modal.ZIndex=11
 self.ModalHeader=T.panel(self.Modal,'Header','dark');self.ModalHeader.ZIndex=12;self.ModalHeader.BackgroundTransparency=0;self.ModalHeader.Size=UDim2.new(1,0,0,54);self.ModalTitle=T.label(self.Modal,'',23,{Bold=true,Z=13,Color=P.White});self.ModalFeedback=T.panel(self.Modal,'ActualReceipt');self.ModalFeedback.ZIndex=14;self.ModalFeedback.Visible=false;self.ModalFeedbackTitle=rectText(self.ModalFeedback,'',15,12,3,12,22,{Bold=true,Z=16});self.ModalFeedbackBody=rectText(self.ModalFeedback,'',12,12,24,12,24,{Color=P.Muted,Wrap=true,Z=16});self.ModalSeal=T.receiptSeal(self.ModalFeedback,'ModalRewardSeal');self.ModalSeal.Object.Position=UDim2.fromOffset(8,9);self.ModalSeal.Object.Size=UDim2.fromOffset(32,32);self.Close=T.button(self.Modal,'Back','×','hud',nil,function()self:open(nil,true)end);self.Close.Object.ZIndex=14;self.Close.Text.ZIndex=15;self.Close.Text.TextSize=28
end
function C:_layout()
 if not self.Root then return end;local camera=self.World.CurrentCamera;local size=self.Root.AbsoluteSize;local inset={}
 if size.X<=0 or size.Y<=0 then local full=camera and camera.ViewportSize or Vector2.new(1280,720);local a,b=Gui:GetGuiInset();size=full-a-b end;local mode=self.Model:mode();local m=L.layout(size.X,size.Y,inset,self.Input,mode)
 self.Layout=m;if m.Recovery then T.place(self.RecoveryPanel,m.Recovery);local h=m.Recovery.H;self.RecoverButton.Object.Position=UDim2.new(.5,-math.floor(m.Recovery.W*.45),1,-104);self.RecoverButton.Object.Size=UDim2.new(.90,0,0,46);self.LeaveButton.Object.Position=UDim2.new(.5,-math.floor(m.Recovery.W*.45),1,-52);self.LeaveButton.Object.Size=UDim2.new(.90,0,0,44);self.RecoveryRetry.Object.Position=self.LeaveButton.Object.Position;self.RecoveryRetry.Object.Size=self.LeaveButton.Object.Size;self.RecoveryText.Size=UDim2.new(1,-24,0,math.max(24,h-163))end;if m.Crash then T.place(self.CrashCaption,m.Crash);self.CrashTitle.TextSize=if m.Crash.W<340 then 21 else 26 end;local exhibitCount=0;for _ in pairs(self.Model.ViewedPlot and self.Model.ViewedPlot.Tanks or {})do exhibitCount+=1 end;local tutorial=self.Model:tutorial();local shortTutorial=self.Model.Panel=="Animals" and tutorial and (tutorial.Id=="Choose" or (tutorial.Id=="Income" and tutorial.Target=="OwnAquarium")) and self.Model.Context.NearTankId and not self.ShowFullAnimals;self.ModalLayout=L.modal(size.X,size.Y,inset,self.Model.Panel,{Exhibits=exhibitCount,CompactTutorial=shortTutorial,SelectedOwned=self.Model.Private~=nil and self.Model.Private.OwnedFrames~=nil and self.Model.Private.OwnedFrames[self.Model.SelectedFrame]~=nil});for key,w in pairs(self.Widgets)do local r=m[key] or (m.Tabs and m.Tabs[key]);if r then T.place(w,r)end end
 -- Wider buttons have horizontal pictograms and typography; compact controls
 -- retain a stacked, thumb-size icon/short-label arrangement.
 for key,b in pairs(self.Buttons)do local r=m[key] or (m.Tabs and m.Tabs[key]);if r and b.Icon then
  if key=='More' then b.Icon.Position=UDim2.new(.5,-12,.5,-12);b.Text.Visible=false
  elseif r.W>=106 and r.H<=52 then b.Icon.Position=UDim2.new(0,12,.5,-12);b.Text.Position=UDim2.fromOffset(42,2);b.Text.Size=UDim2.new(1,-48,1,-4);b.Text.TextSize=13;b.Text.TextXAlignment=Enum.TextXAlignment.Left
  else b.Icon.Position=UDim2.new(.5,-12,0,5);b.Text.Position=UDim2.new(0,4,0,24);b.Text.Size=UDim2.new(1,-8,1,-26);b.Text.TextSize=12;b.Text.TextXAlignment=Enum.TextXAlignment.Center end
 end end
 T.place(self.Modal,self.ModalLayout.Panel);T.place(self.ModalTitle,self.ModalLayout.Title);T.place(self.Close.Object,self.ModalLayout.Close)
end
function C:_openObjective()
 local tutorial=self.Model:tutorial();if tutorial then local guide=self.Model:guidance(self.Input,self:now(),self.Catalog);if guide and guide.Widget=='Objective' and guide.Text=='CLAIM REWARD' then return self:open('Quests',true)end;local id=tutorial.Id;if id=='Board' or id=='Return' or id=='Choose' or id=='Income' or id=='Upgrade' then local a=self.Model:primary(self:now());if a.Enabled and a.Action and (a.Action:sub(1,6)=='Guide:' or a.Action=='Merchant:Open' or a.Action=='VisitHome' or a.Action=='PlotHome' or a.Action:sub(1,6)=='Panel:') then return self:_primary()end end end;local obj=self:_objective();if obj=='SURVEY' then return self:open('Research',true)end;if self.Model:mode()=='Aquarium' then if obj=='DISPLAY A FISH' then return self:open('Animals',true)elseif obj=='UNLOCK REEF WING' then return self:open('Build',true)elseif obj=='COLLECT INCOME' then return self:open('Manage',true)end end;return self:open('Quests',true)
end
function C:_objective()
 local p=self.Model.Private;local v=self.Model.Vehicle;local c=self.Model.Capture;local mode=self.Model:mode()
 if not p then return 'CONNECTING' end
 local tutorial=self.Model:tutorial();if tutorial then if (tutorial.Id=='Income' or tutorial.Id=='Upgrade') and tutorial.Target=='OwnRegister' and p.Aquarium and (p.Aquarium.UnclaimedCoins or 0)<=0 then return 'WAIT FOR COINS' end;return string.upper(tutorial.Title or 'FIRST EXPEDITION')end
 if mode=='Capture' or mode=='Boss' then return 'LINE UP CAPTURE' end
 if self.Model:nearResearch() then return 'SURVEY' end
 if (p.PodCount or 0)>0 or (c and (c.PodCount or 0)>0) then return if v and v.Phase=='Docked' then 'UNLOAD PODS' else 'BRING IT HOME' end
 local specimens=U.specimens(p);for _,d in ipairs(specimens)do if d.Location=='Stored' then return 'DISPLAY A FISH'end end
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
 if self.TutorialPointer then self.TutorialPointer.Visible=false end
end
function C:_updateTutorial()
 local guide=self.Model:guidance(self.Input,self:now(),self.Catalog)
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
 local visible={};for k,widget in pairs(self.Widgets)do visible[k]=widget.Visible end
 local r=L.tutorialPointer(self.Layout,guide.Widget,visible);self.TutorialPointer.Visible=true;self.TutorialArrowText.Visible=r~=nil;self.ArrowMark.Visible=r~=nil;self.TutorialFallback.Visible=r==nil
 if r then T.place(self.TutorialPointer,r);self.TutorialArrowText.Text=guide.Text;self.ArrowMark.Rotation=({Down=0,Up=180,Left=90,Right=-90})[r.Direction] or 0
  self.ArrowMark.Position=if r.Direction=='Up' then UDim2.new(.5,-12,0,0) else UDim2.new(.5,-12,0,17);self.TutorialArrowText.Position=if r.Direction=='Up' then UDim2.fromOffset(0,17) else UDim2.fromOffset(0,0)
 else local target=self.Layout[guide.Widget] or (self.Layout.Tabs and self.Layout.Tabs[guide.Widget]);if target then T.place(self.TutorialPointer,{X=target.X,Y=target.Y-2,W=26,H=24});self.ArrowMark.Rotation=-90;self.ArrowMark.Position=UDim2.fromOffset(1,4)else self.TutorialPointer.Visible=false end end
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
 for _,d in ipairs(self.Root:GetDescendants())do if d:IsA('GuiObject') then local base=d:GetAttribute('HUDTransparency');if type(base)=='number' then d.BackgroundTransparency=base*alpha end end end
 local scale=math.clamp(self.Settings.HudScale or 1,1,1.15);for _,pair in ipairs({{self.WalletText,17},{self.RegionText,16},{self.TargetName,17},{self.TargetNote,12},{self.NoticeTitle,16},{self.NoticeBody,13},{self.HullLabel,10},{self.HullNumber,17},{self.ShieldLabel,12},{self.PodText,12}})do if pair[1] then pair[1].TextSize=math.floor(pair[2]*scale+.5)end end
end
function C:_renderCrashRecovery()
 local offer=self.Model:crashOffer();local pending=self.Model.Pending
 self.RecoverButton.Object.Visible=offer~=nil and pending==nil;self.LeaveButton.Object.Visible=offer~=nil and pending==nil
 self.RecoveryRetry.Object.Visible=pending~=nil
 if pending then
  self.RecoveryText.Text=if pending.Action=='ResolveCrash' then 'Saving your decision…' else 'Confirming previous change…';self.RecoveryRetry:set('RETRY SAME REQUEST',self:now()-(self.PendingAt or 0)>=1.5,'paper');if self.Input=='Gamepad' and self.RecoveryRetry.Enabled and Gui.SelectedObject~=self.RecoveryRetry.Object then Gui.SelectedObject=self.RecoveryRetry.Object end;return
 end
 if not offer then self.RecoveryText.Text=self.RecoveryFailure or 'Checking cargo…';return end
 self.RecoveryText.Text=tostring(offer.Count)..(if offer.Count==1 then ' fish' else ' fish')..(if finite(offer.MassKg) then ' · '..string.format('%.1f kg',offer.MassKg) else '')..(if self.RecoveryFailure then '\n'..self.RecoveryFailure elseif offer.CanAfford then ' held for recovery' else '\nNot enough Coins to recover')
 local recover={EscrowId=offer.EscrowId,Choice='Recover'}
 self.RecoverButton:set('RECOVER · '..U.exactCoins(offer.Cost)..' COINS',self.Model:canOwnerAction('ResolveCrash',recover),'gold')
 self.LeaveButton:set('LEAVE CARGO · FREE',self.Model:canOwnerAction('ResolveCrash',{EscrowId=offer.EscrowId,Choice='Leave'}),'paper')
 if self.Input=='Gamepad' and (not Gui.SelectedObject or not Gui.SelectedObject:IsDescendantOf(self.RecoveryPanel)) then Gui.SelectedObject=if self.RecoverButton.Enabled then self.RecoverButton.Object else self.LeaveButton.Object end
end
function C:resolveCrashRecovery(recover)
 local offer=self.Model:crashOffer();if not offer or self.Model:mode()~='Recovery' then return false end
 local sent=self:owner('ResolveCrash',{EscrowId=offer.EscrowId,Choice=if recover then 'Recover' else 'Leave'});if sent then self.RecoveryFailure=nil end;return sent
end
function C:_render()
 if not self.Live or not self.Root then return end
 self.Model:setMerchantClock(self:now());if self.Model.Panel and not self.Model:merchantPanelValid(self.Model.Panel) then self.Model.Panel=nil;self.Purchase=nil;self.ExpansionRoom=nil;self.ExpansionTank=nil;if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer) then Gui.SelectedObject=nil end end;if self.PendingMerchant and self.MerchantRequestedAt and self:now()-self.MerchantRequestedAt>4 then self.PendingMerchant=nil;self.MerchantRequestedAt=nil end;local mode=self.Model:mode();local was=self.LastMode;self:_context();if self.Layout==nil or was~=mode then self:_layout()end
 local m=self.Layout;local v=self.Model.Vehicle;local c=self.Model.Capture;local p=self.Model.Private;local target=U.target(c,self:now(),self.Model.Selection and self.Model.Selection.Target);local a=self.Model:primary(self:now());local flight=mode=='Flight' or mode=='Combat' or mode=='Capture' or mode=='Boss';local cap=mode=='Capture' or mode=='Boss';local modal=self.Model.Panel~=nil
 for key,w in pairs(self.Widgets)do show(w,false)end
 local recovery=mode=='Recovery';local crashing=mode=='Crash';self.CrashLayer.Visible=crashing or recovery
 self.Root.Visible=not modal and not crashing and not recovery;self.ModalLayer.Visible=modal and not crashing and not recovery
 self.CrashCaption.Visible=crashing;self.RecoveryPanel.Visible=recovery;self.CrashLayer.BackgroundTransparency=if recovery then .23 else .80
 if crashing or recovery then
  self.Model.Panel=nil;self:_clearTutorialWorld(true);self:_clearTutorialUI()
  if recovery then self:_renderCrashRecovery()end;return
 end
 for _,key in ipairs({'Objective','Wallet','Index','More','Region','Primary'})do show(self.Widgets[key],true)end
 local obj=self:_objective();local onboarding=self.Model:tutorial();if m.Compact and m.Objective.W<132 and onboarding then obj=({Board="BOARD SUB",Move="MOVE",Sonar="SCAN",Capture="CATCH FISH",Return="RETURN",Choose="EXHIBIT",Income=if onboarding.Target=="BoardingPoint" then "CATCH FISH" elseif onboarding.Target=="OwnAquarium" then "EXHIBIT" else "COLLECT",Upgrade=if onboarding.Target=="BoardingPoint" then "EARN COINS" elseif onboarding.Target=="OwnBuildTerminal" or onboarding.Target=="OwnAquariumContractor" then "BUILD" elseif onboarding.Target=="OwnRegister" then "COLLECT" else "UPGRADE"})[onboarding.Id] or obj end;if m.Compact and m.Objective.W<132 then obj=({["BRING IT HOME"]="RETURN",["DISPLAY A FISH"]="EXHIBIT",["COLLECT INCOME"]="COLLECT",["UNLOCK REEF WING"]="UPGRADE",["LINE UP CAPTURE"]="CAPTURE",["BOARD YOUR SUB"]="BOARD",["FIND A FISH"]="EXPLORE",["LEARN PILOTING"]="PILOT",["SCAN FISH"]="SCAN",["SECURE A FISH"]="CAPTURE",["RETURN HOME"]="RETURN",["EXHIBIT OR SELL"]="EXHIBIT",["FIRST UPGRADE"]="UPGRADE"})[obj] or obj end;self:_setButton('Objective',obj,p~=nil);self:_updateWalletVisual();local idx=U.indexCount(p);self:_setButton('Index',if flight then 'CARGO' elseif idx then tostring(idx)..' INDEX' else 'INDEX',p~=nil)
 self.RegionText.TextColor3=P.HudText;local regionName=v and pretty(v.RegionId) or '—';local water=v and tostring(v.WaterType or 'Unknown') or '—';if m.Region.W<310 then regionName=regionName:match('^[^ ]+') or regionName;water=({Freshwater='Fresh',Saltwater='Salt',Brackish='Brackish'})[water] or water end;self.RegionText.Text=if flight and v then (regionName..'  •  '..water..(finite(v.DepthMeters) and ('  •  '..math.floor(v.DepthMeters+.5)..'m') or '')) elseif mode=='Aquarium' then 'MY AQUARIUM' elseif mode=='Visit' then 'VISITOR MODE' else 'THE HARBOR'
 local event=self.Model.WorldEvent;local sameEvent=flight and v and event and event.RegionId==v.RegionId and (event.Phase=='Warning' or event.Phase=='Active') and self:now()<event.EndsAt
 if sameEvent then self.RegionText.Text=pretty(event.Kind)..'  ·  '..(if event.Phase=='Warning' then 'APPROACHING' else 'ACTIVE')..'  ·  '..tostring(math.ceil(math.max(0,(if event.Phase=='Warning' then event.StartsAt else event.EndsAt)-self:now())))..'s';self.RegionText.TextColor3=P.Gold end
 local canPrimary=a.Enabled and (not a.Action or a.Action:sub(1,6)~='Guide:' or type(self.Actions.guideStation)=='function') and (a.Action~='Merchant:Open' or type(self.Actions.openMerchant)=='function') and ((a.Action~='Capture:Sonar' and not (a.Action and a.Action:sub(1,8)=='Capture:')) or type(self.Actions.capture)=='function');self:_setButton('Primary',a.Label,canPrimary,if a.Action=='Owner:CollectIncome' or a.Action=='Panel:Expansion' then 'gold' else 'primary');if a.Action=='Merchant:Open' and self.PendingMerchant==a.MerchantId then self:_setButton('Primary','TALKING…',false,'primary')end
 local timer=U.captureTimer(c,self:now());local notice=if timer then nil else self.Notice and self.Notice.Until>self:now() and self.Notice or nil;local hold=c and c.Hold;local tether=self:_tetherActive() and c.Tether or nil
 if type(hold)=='table' then notice=nil;show(self.Widgets.Target,true);self.TargetName.Text='CLAMPED!';self.TargetName.TextColor3=P.Coral;local side=hold.ExpectedSide;self.TargetNote.Text=if side==-1 or side=='Left' or side=='L' then 'ROLL LEFT + THRUST' elseif side==1 or side=='Right' or side=='R' then 'ROLL RIGHT + THRUST' else 'ROLL + THRUST';show(self.Guard.Object,true);show(self.Stagger.Object,false);self.Guard:set(U.safeNumber(hold.Progress,0,0,1),P.Gold)
 elseif tether then notice=nil;show(self.Widgets.Notice,false);show(self.Widgets.Target,true);self.TargetName.Text='MIREMAW · Plate '..tostring(tether.Stage)..'/2';self.TargetName.TextColor3=P.Gold;self.TargetNote.Text=string.format('TENSION %d%% · %s · HOLD %d%%',math.floor(100*(tether.Tension or 0)),tostring(tether.State),math.floor(100*(tether.Progress or 0)));show(self.Guard.Object,true);show(self.Stagger.Object,true);self.Guard:set(tether.Tension,if tether.State=='DANGER' then P.Coral elseif tether.State=='WARNING' then P.Gold else P.Mint);self.Stagger:set(tether.Progress,P.Cyan)end
 if type(hold)=='table' or tether then -- Actual restraint/tether meters own the combat cue.
 elseif notice then self.NoticeTitle.Text=notice.Title;self.NoticeTitle.TextColor3=if notice.Icon then notice.Tone else P.HudText;self.NoticeBody.Text=notice.Body;show(self.Widgets.Notice,true)elseif target and flight then show(self.Widgets.Target,true);self.TargetName.Text=target.Name..' · '..target.Rarity;self.TargetName.TextColor3=if target.Rarity=='Rare' or target.Rarity=='Legendary' or target.Rarity=='Apex' then P.Gold else P.HudText;self.TargetNote.Text=if target.Exposed then string.format('EXPOSED  %.1fs',target.StunSeconds) elseif finite(target.CaptureCooldownUntil) and target.CaptureCooldownUntil>self:now() then 'FLED · CHOOSE ANOTHER' elseif c and c.Reason=='CargoWeightFull' then 'WEIGHT FULL · RETURN HOME' elseif target.Telegraph and (target.State=='TELL' or target.State=='ACTIVE') then 'INCOMING · MOVE CLEAR' elseif cap then (if self.Input=='Touch' then (if self.TouchSteer then 'Right stick turns vehicle' else 'Right stick aims capture') else 'Align the capture volume') elseif target.GuardMax>0 and (target.SpeciesId~='PEBBLEFIN' and target.SpeciesId~='GLOWGILL') then string.format('Guard %d · Stagger %d%%',math.floor(target.Guard),math.floor(target.StaggerRatio*100)) else 'Selected specimen';local showCombat=target.GuardMax>0 and ((target.SpeciesId~='PEBBLEFIN' and target.SpeciesId~='GLOWGILL') or target.Exposed);show(self.Guard.Object,showCombat);show(self.Stagger.Object,showCombat and target.StaggerThreshold>0);self.Guard:set(target.GuardRatio,P.Mint);self.Stagger:set(target.StaggerRatio,P.Gold)end
 if timer and not tether and type(hold)~='table' and flight then
  show(self.Widgets.Target,true);self.CaptureCountdown.Visible=true;self.CaptureTime.Object.Visible=true;self.TargetName.Size=UDim2.new(1,-88,0,24);self.CaptureCountdown.Text=timer.Label;self.CaptureCountdown.TextColor3=if timer.Remaining<2 then P.Coral else P.Gold;self.CaptureTime:set(timer.Ratio,if timer.Remaining<2 then P.Coral else P.Gold)
  if not target then self.TargetName.Text='CAPTURE';self.TargetName.TextColor3=P.HudText;self.TargetNote.Text='TIME LEFT';show(self.Guard.Object,false);show(self.Stagger.Object,false)end
 else self.CaptureCountdown.Visible=false;self.CaptureTime.Object.Visible=false;self.TargetName.Size=UDim2.new(1,-24,0,24)end
 if flight and v then
  show(self.Widgets.Status,true);show(self.Widgets.Pods,true);local hull=U.safeNumber(v.Hull,0,0,100000);local hmax=U.safeNumber(v.HullMax,0,0,100000);local shield=U.safeNumber(v.Shield,0,0,100000);local smax=U.safeNumber(v.ShieldMax,0,0,100000);local ratio=if hmax>0 then hull/hmax else 0
  self.HullLabel.Text=if ratio<.3 then 'LOW' elseif self.DamageKind=='Hull' and self.DamageUntil and self:now()<self.DamageUntil then 'HIT' else 'HULL';self.HullLabel.TextColor3=if ratio<.3 then P.Coral else P.HudText;self.HullNumber.Text=if hmax>0 then tostring(math.floor(ratio*100+.5))..'%' else '—';self.HullNumber.TextColor3=if ratio<.3 then P.Coral else P.White;self.Hull:set(ratio,if ratio<.3 then P.Coral else P.Mint);self.ShieldLabel.Text=if smax>0 then (if m.Status.W<174 then 'S '..math.floor(shield)..'/'..math.floor(smax) else 'SHIELD '..math.floor(shield)..'/'..math.floor(smax)) else 'SHIELD —';self.Shield:set(if smax>0 then shield/smax else 0,P.Cyan);self.ShieldLabel.TextColor3=if self.DamageKind=='Shield' and self.DamageUntil and self:now()<self.DamageUntil then P.Cyan else P.White
  local podCount=c and c.PodCount or p and p.PodCount;local podMax=c and c.PodCapacity or p and p.PodCapacity;local mass=c and c.PodMassKg or p and p.PodMassKg;local massCapacity=c and c.PodMassCapacityKg or p and p.PodMassCapacityKg;self.PodText.Text=if finite(podCount) and finite(podMax) then (tostring(podCount)..'/'..tostring(podMax)..' PODS') else 'PODS —';if finite(mass) and finite(massCapacity) then self.PodText.Text..=' · '..string.format('%.1f/%gkg',mass,massCapacity)end;local largeCount=c and c.LargePodCount or p and p.LargePodCount;local largeCap=c and c.LargePodCapacity or p and p.LargePodCapacity;if finite(largeCount) and finite(largeCap) and largeCap>0 and m.Pods.W>=216 and not finite(mass) then self.PodText.Text..=' · BIG '..largeCount..'/'..largeCap end;self.PodText.TextColor3=if (c and c.CargoOverLimit==true) or (p and p.CargoOverLimit==true) or (finite(mass) and finite(massCapacity) and mass>=massCapacity) or finite(podCount) and finite(podMax) and podCount>=podMax then P.Coral else P.HudText
  if cap then show(self.Widgets.Secondary,true);self:_setButton('Secondary',if tether then 'EASE' else 'EXIT',true);if m.Touch then show(self.Widgets.AimToggle,true);self:_setButton('AimToggle',if self.TouchSteer then 'STEER' else 'AIM',true,if self.TouchSteer then 'gold' else 'hud')end;if c and typeof(c.ReticleScreenPosition)=='Vector2' then show(self.Widgets.Reticle,true);local topInset=Gui:GetGuiInset();self.Widgets.Reticle.Position=UDim2.fromOffset(math.floor(c.ReticleScreenPosition.X-topInset.X-44),math.floor(c.ReticleScreenPosition.Y-topInset.Y-44))end
  else show(self.Widgets.Secondary,true);self:_setButton('Secondary','FLAT',true)end
  if type(self.Actions.capture)=='function' and not cap and a.Action~='Capture:Sonar' then show(self.Widgets.Sonar,true);self:_setButton('Sonar','SCAN',c and finite(c.SonarReadyAt) and self:now()>=c.SonarReadyAt)end
  local weapon=self.Model.Weapon;if weapon and c and (c.Phase=='IDLE' or c.Phase=='AIM') then
   for i=1,2 do local slot=self.Model:controlSlot(i);if slot then local cd=finite(slot.ReadyAt) and math.max(0,slot.ReadyAt-self:now()) or 0;local selected=self.Model.SelectedWeaponSlot==i;show(self.Widgets['Weapon'..i],true);local icon=({BubbleRepeater='BubbleRepeater',SonicDisruptor='SonicDisruptor',TetherHarpoon='TetherHarpoon',ArcLance='ArcLance'})[slot.WeaponId] or 'Weapon'..i;self.Buttons['Weapon'..i]:setIcon(icon);self:_setButton('Weapon'..i,if slot.Phase=='Overheat' then 'HOT' elseif slot.Phase=='Charge' then 'CHG' elseif slot.Phase=='Channel' then 'HOLD' elseif cd>0 then tostring(i)..' · '..math.ceil(cd)..'s' else (({BubbleRepeater='BUB',SonicDisruptor='SON',TetherHarpoon='TETH',ArcLance='ARC'})[slot.WeaponId] or 'TOOL'),true,if selected then 'primary' else 'hud')end end
  end
  if type(self.Actions.useAbility)=='function' and type(v.Ability)=='string' and (cap or v.FrameId=='KRAKEN-04') then local cd=finite(v.AbilityReadyAt) and math.max(0,v.AbilityReadyAt-self:now()) or 0;show(self.Widgets.Ability,true);self:_setButton('Ability',if v.ActiveAbility then (if finite(v.AbilityEndsAt) then 'ON '..math.ceil(math.max(0,v.AbilityEndsAt-self:now()))..'s' else 'ACTIVE') elseif cd>0 then tostring(math.ceil(cd))..'s' else 'SKILL',v.AbilityReady==true,'hud')end
  if m.Touch then for _,k in ipairs({'LeftStick','RightStick','Rise','Dive','RollLeft','RollRight'})do show(self.Widgets[k],true)end;local aimDepth=cap and c and c.Phase=='AIM' and not self.TouchSteer;self:_setButton('Rise',if aimDepth then 'FAR' else 'RISE',true);self:_setButton('Dive',if aimDepth then 'NEAR' else 'DIVE',true)
  else show(self.Widgets.LeftHint,m.LeftHint~=nil and self.Model:tutorial()==nil);self.HintText.Text=if cap then 'AIM • GRAB • CANCEL' elseif self.Input=='Gamepad' then 'Sticks move/look · triggers depth · shoulders roll' else (if p and p.ControlBindings then string.format('%s%s%s%s MOVE · %s/%s DEPTH',p.ControlBindings.Forward,p.ControlBindings.StrafeLeft,p.ControlBindings.Reverse,p.ControlBindings.StrafeRight,p.ControlBindings.Rise:gsub('LeftControl','Ctrl'):gsub('RightControl','Ctrl'),p.ControlBindings.Dive:gsub('LeftControl','Ctrl'):gsub('RightControl','Ctrl')) else 'WASD MOVE • SPACE/CTRL DEPTH')end
  local site=self.Model:nearResearch();local research=self.Model.Research
  if not cap and site and not notice and not target and research then show(self.Widgets.Notice,true);self.NoticeTitle.Text=string.upper(site.Name or pretty(site.Id));self.NoticeTitle.TextColor3=P.HudText;self.NoticeBody.Text=if research.SavePending then 'Recording your survey…' elseif research.NeedsSonar then 'Use Sonar at this research marker' else string.format('Hold position · %.1f / %.1fs',research.ProgressSeconds or 0,research.RequiredSeconds or 3)
  elseif not notice and not target and type(v.BlockReason)=='string' and v.BlockReason~='' then self.NoticeTitle.Text='NAVIGATION LIMIT';self.NoticeTitle.TextColor3=P.Gold;self.NoticeBody.Text=reason(v.BlockReason);show(self.Widgets.Notice,true)
  elseif a.Reason and not notice and not target and a.Action~='Capture:Sonar' and self.Model:tutorial()==nil then self.NoticeTitle.Text=a.Label;self.NoticeTitle.TextColor3=P.HudText;self.NoticeBody.Text=reason(a.Reason);show(self.Widgets.Notice,true)end
 else
  if mode=='Aquarium' then for _,k in ipairs({'Build','Animals','Supplies','Manage'})do show(self.Widgets[k],true)end;show(self.Widgets.Quickbar,v~=nil and v.Phase=='Docked');show(self.Widgets.PlotDirectory,not m.Compact);local aq=p and p.Aquarium;self.VisitorText.Text=aq and (tostring(aq.Name or 'My aquarium')..'\nLevel '..tostring(aq.Level or '—')..' · '..tostring(aq.VisitorsPerMin or '—')..' visitors/min') or 'MY AQUARIUM';show(self.Widgets.Visitor,not notice)
  elseif mode=='Visit' then show(self.Widgets.Quickbar,v~=nil and v.Phase=='Docked');local d=self.Model.ViewedPlot;self.VisitorText.Text=(d and d.Name or 'Aquarium')..'\nRead-only visit';show(self.Widgets.Visitor,not notice);show(self.Widgets.VisitBack,true);show(self.Widgets.PlotDirectory,not m.Compact)
  else show(self.Widgets.Quickbar,v~=nil and v.Phase=='Docked');show(self.Widgets.PlotDirectory,not m.Compact)end
 end
 local earned=notice and notice.Icon and self.Widgets.Notice.Visible;self.NoticeSeal.Object.Visible=earned~=nil and earned~=false;if earned then self.NoticeSeal:set(notice.Icon,notice.Tone);self.NoticeSeal:animate(self:now()-notice.At,T.reduced(self.Player,self.Settings),notice.Major)end;self.NoticeTitle.Position=UDim2.fromOffset(if earned then 48 else 12,5);self.NoticeTitle.Size=UDim2.new(1,if earned then -60 else -24,0,22);self.NoticeBody.Position=UDim2.fromOffset(if earned then 48 else 12,26);self.NoticeBody.Size=UDim2.new(1,if earned then -60 else -24,0,28)
 self:_updateTutorial()
 self:_applyComfort()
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
 self.Model:setMerchantClock(self:now());if kind and (self.Model:mode()=="Crash" or self.Model:mode()=="Recovery") then return false end
 local before=self.Model.Panel;if kind==nil then self.ShowFullAnimals=false;self.Purchase=nil;self.ExpansionRoom=nil;self.ExpansionTank=nil end;if kind=='More' or kind=='Visit' then self.Model.Panel=kind elseif not self.Model:open(kind) then return false end
 if kind=='Visit' and self.Model:mode()~='Visit' then self.Model.Panel=nil end
 if kind=='Plots' and type(self.Actions.requestPlots)=='function' then self.Actions.requestPlots()end
 self:_context();self:_render();self:refreshModal();if kind and kind~=before then T.pop(self.Modal,'open',T.reduced(self.Player,self.Settings))end;if userInitiated==true and before~=self.Model.Panel then self:uiCue(if self.Model.Panel then 'UI.PanelOpen' else 'UI.PanelClose')end;return true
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
 if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end
 local kind=self.Model.Panel;if not kind then self.RenderedPanelKind=nil;self.ModalLayer.Visible=false;self.ModalFeedback.Visible=false;if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(self.ModalLayer) then Gui.SelectedObject=nil end;return end
 self:_layout();self.ModalLayer.Visible=true;local garage=kind=='Hangar' or kind=='FrameEngineer' or kind=='Utility' or kind=='Gear';local modalGradient=self.Modal:FindFirstChildOfClass('UIGradient');local modalStroke=self.Modal:FindFirstChildOfClass('UIStroke');if modalGradient then modalGradient.Color=if garage then ColorSequence.new(Color3.fromRGB(18,39,53),Color3.fromRGB(6,18,28)) else ColorSequence.new(P.White,P.Paper)end;if modalStroke then modalStroke.Color=if garage then P.HudEdge else P.Edge;modalStroke.Transparency=if garage then .22 else .08 end;local title=({Research='Research sites',Events='Ocean events',DailyRewards='Daily rewards',Index='Discovery index',Quests='Expedition log',Plots='Harbor directory',Build='Build aquarium',Animals='Specimen collection',Supplies='Supplies',Manage='Aquarium management',Inventory='Expedition cargo',Hangar='Submarine dealer',FrameEngineer='Frame engineer',Utility='Module specialist',Gear='Gear specialist',Merchants='Harbor merchants',Expansion='Expand aquarium',Purchase='Confirm purchase',Status='Submarine status',Settings='Controls & comfort',Visit='Aquarium visit',More='Quick access'})[kind] or kind
 self.ModalTitle.Text=title;local same=self.RenderedPanelKind==kind;local prior=if same and self.Body then self.Body.CanvasPosition else Vector2.new();local gamepad=self.Input=='Gamepad';local oldContent=self.Wide or self.Body;local selected=Gui.SelectedObject;local selectedPath=if same then focusPath(oldContent,selected) else nil;self.RenderedPanelKind=kind
 if self.Body then self.Body:Destroy();self.Body=nil end
 if self.Wide then self.Wide:Destroy();self.Wide=nil end
 local bodyRect=self.ModalLayout.Body;local notice=self.Notice and self.Notice.Until>self:now() and self.Notice or nil
 self.ModalFeedback.Visible=notice~=nil;self.HadModalNotice=notice~=nil
 if notice then
  T.place(self.ModalFeedback,{X=bodyRect.X,Y=bodyRect.Y,W=bodyRect.W,H=50});self.ModalFeedbackTitle.Text=notice.Title;self.ModalFeedbackTitle.TextColor3=if notice.Icon=='Rare' then T.Rarity.Rare elseif notice.Major or notice.Icon=='Coin' then P.GoldDark elseif notice.Icon then P.Green else P.Ink;self.ModalFeedbackBody.Text=notice.Body;self.ModalSeal.Object.Visible=notice.Icon~=nil;if notice.Icon then self.ModalSeal:set(notice.Icon,notice.Tone);self.ModalSeal:animate(self:now()-notice.At,T.reduced(self.Player,self.Settings),notice.Major)end;self.ModalFeedbackTitle.Position=UDim2.fromOffset(if notice.Icon then 48 else 12,3);self.ModalFeedbackTitle.Size=UDim2.new(1,if notice.Icon then -60 else -24,0,22);self.ModalFeedbackBody.Position=UDim2.fromOffset(if notice.Icon then 48 else 12,24);self.ModalFeedbackBody.Size=UDim2.new(1,if notice.Icon then -60 else -24,0,24)
  bodyRect={X=bodyRect.X,Y=bodyRect.Y+56,W=bodyRect.W,H=math.max(64,bodyRect.H-56)}
 end
 if garage and self.ModalLayout.Wide then
  local layout=table.clone(self.ModalLayout)
  if notice then
   for _,key in ipairs({'Detail'})do local r=layout[key];layout[key]={X=r.X,Y=r.Y+56,W=r.W,H=r.H-56}end
   local r=layout.Preview;layout.Preview={X=r.X,Y=r.Y+56,W=r.W,H=r.H-(if layout.Equipment then 28 else 56)};r=layout.Equipment;if r then layout.Equipment={X=r.X,Y=r.Y+28,W=r.W,H=r.H-28}end
  end
  self.Wide=T.make('Frame',self.Modal,{Name='WideHangar',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),ZIndex=12})
  Views.renderHangarWide(self,self.Wide,layout,kind);Views.garageTheme(self.Wide)
  for _,d in ipairs(self.Wide:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=12 end end
  if gamepad then local nextSel=focusAt(self.Wide,selectedPath);Gui.SelectedObject=nextSel or self.Close.Object end;self:_tutorialModalFocus(self.Wide)
  return
 end
 self.Body=T.scroller(self.Modal,'Content',bodyRect);self.Body.ZIndex=12
 if self.Model.Pending then local box=T.panel(self.Body,'PendingTransaction');box.Size=UDim2.new(1,-2,0,98);box.LayoutOrder=-100;local l=T.label(box,'Waiting for confirmation',18,{Bold=true});l.Position=UDim2.fromOffset(12,4);l.Size=UDim2.new(1,-24,0,34);local b=T.button(box,'Retry','RETRY SAME REQUEST','gold',nil,function()self:retryOwner()end);b.Object.Position=UDim2.fromOffset(12,44);b.Object.Size=UDim2.new(1,-24,0,44)end
 if kind=='More' then
  local pages={'Status','Merchants','Plots','Index','Quests','Settings'};local v=self.Model.Vehicle;if v and (v.Phase=='Flight' or v.Phase=='Capture') then table.insert(pages,2,'Inventory')end;if self.Model.Private and self.Model.Private.DailyRewards then table.insert(pages,'DailyRewards')end;if self.Model.Research then table.insert(pages,4,'Research')end;if self.Model.WorldEvent and self.Model.WorldEvent.Phase~='Idle' then table.insert(pages,4,'Events')end;for _,k in ipairs(pages)do local o=T.button(self.Body,k,pretty(k),'paper',nil,function()self:open(k,true)end);o.Object.Size=UDim2.new(1,-2,0,52);o.Object.LayoutOrder=#self.Body:GetChildren()end
 else Views.render(self,self.Body,kind,self.ModalLayout)end;if garage then Views.garageTheme(self.Body)end
 -- Render native GUI descendants above the modal backplate, preserving relative layers.
 for _,d in ipairs(self.Body:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=12 end end
 self.Body.CanvasPosition=prior
 if gamepad then local nextSel=focusAt(self.Body,selectedPath);Gui.SelectedObject=nextSel or self.Close.Object end;self:_tutorialModalFocus(self.Body)
end
function C:start()
 if self.Live then return end;self.Live=true;self:_create();self.FrameChosen=false;self:_layout();self:_render()
 local function inputChanged()local n=inputMode();if n~=self.Input then self:_releaseAll();self.Input=n;self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end end;self:_connect(UIS.LastInputTypeChanged,inputChanged)
 local ok,signal=pcall(function()return UIS:GetPropertyChangedSignal('PreferredInput')end);if ok then self:_connect(signal,inputChanged)end
 for _,key in ipairs({'PreferredTransparency','PreferredTextSize','ReducedMotionEnabled'})do local yes,ev=pcall(function()return Gui:GetPropertyChangedSignal(key)end);if yes then self:_connect(ev,function()self:_applyComfort();self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end)end end
 self:_connect(UIS.InputEnded,function(i)local source=self.TetherPointer and self.TetherPointer[i];if source then self.TetherPointer[i]=nil;self.TetherHolds[source]=nil;if source=='Pointer:Pull' then self.SuppressPrimaryUntil=self:now()+.20 else self.SuppressSecondaryUntil=self:now()+.20 end;self:_reel(true)end;local control=self.ControlPointer and self.ControlPointer[i];if control then self.ControlPointer[i]=nil;self.SuppressPrimaryUntil=self:now()+.20;self:controlIntent(false,control)end;for name,j in pairs(self.Joysticks)do if j.Input==i then j.Input=nil;j.X=0;j.Y=0;j.Knob.Position=UDim2.fromScale(.5,.5);for _,axis in ipairs(j.Axes)do self:_setAxis(axis,0,'Touch:'..name)end end end;for name,h in pairs(self.Held)do if h.Input==i then h.Input=nil;h.AimDepth=nil;self:_setAxis(h.Axis,0,'Touch:'..name)end end end)
 self:_connect(UIS.WindowFocusReleased,function()self:_releaseAll()end)
 self:_connect(UIS.InputBegan,function(i,handled)if handled then return end;if self.Model.Panel and (i.KeyCode==Enum.KeyCode.Escape or i.KeyCode==Enum.KeyCode.ButtonB) then self:open(nil,true)end end)
 self:_connect(self.Root:GetPropertyChangedSignal('AbsoluteSize'),function()self:_releaseAll();self:_layout();self:_render();if self.Model.Panel then self:refreshModal()end end)
 local elapsed=0;self:_connect(Run.RenderStepped,function(dt)
  if not self.Live then return end;self:_visualStep()
  if self.LastContext=='Capture' and self.Input=='Touch' and not self.TouchSteer and not self.Model.Panel and type(self.Actions.aimDelta)=='function' and self.Model.Capture and self.Model.Capture.Phase=='AIM' then local j=self.Joysticks.RightStick;local depth=0;for _,h in pairs(self.Held)do if h.Input and h.AimDepth then depth+=h.Value end end;if (j and j.Input) or depth~=0 then local d=math.min(dt,.05)*3;self.Actions.aimDelta(if j and j.Input then j.X*d else 0,if j and j.Input then j.Y*d else 0,math.clamp(depth,-1,1)*d)end end
  if self:_tetherActive() and next(self.TetherHolds) then self:_reel(false)end;if next(self.ControlHolds) then self:_stepControl()end
  elapsed+=dt;if elapsed>=.18 then elapsed=0;self:_render();if self.Model.Panel and self.HadModalNotice and (not self.Notice or self.Notice.Until<=self:now()) then self:refreshModal()end end
 end)
end
function C:destroy()
 if not self.Live then return end;self.Live=false;if self.PreviewCleanup then self.PreviewCleanup();self.PreviewCleanup=nil end;self:_clearTutorialWorld(false);self:_clearTutorialUI();self:_releaseAll();if type(self.Actions.setContext)=='function' then self.Actions.setContext('Flight')end;if type(self.Actions.setInputEnabled)=='function' then self.Actions.setInputEnabled(true)end
 for _,c in ipairs(self.Connections)do c:Disconnect()end;table.clear(self.Connections);if self.Screen then self.Screen:Destroy();self.Screen=nil end;self:_clearDamageFeedback();if self.ImpactScreen then self.ImpactScreen:Destroy();self.ImpactScreen=nil end;self.ImpactEdges={};self.Root=nil
end
return C
