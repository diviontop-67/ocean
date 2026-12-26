--!nonstrict
-- Pure presentation policy. Server DTOs are immutable source snapshots;
-- clients never award specimens, currency, gear, claims or plot ownership.
local U={};U.__index=U
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e12 end
local function number(v,d,l,h)return if finite(v) then math.clamp(v,l,h) else d end
local function count(t)local n=0;if type(t)=="table" then for _ in pairs(t)do n+=1 end end;return n end
local function nonempty(v)return type(v)=="string" and v~="" and #v<=128 end
local function safeString(v,d,max)return if type(v)=="string" and v~="" then string.sub(v,1,max or 96) else d end
local plots=6
U.MaxPlots=plots
U.FrameOrder={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
U.FrameNames={ ["GUPPY-01"]="Freshwater scout",["MANTA-02"]="Saltwater interceptor",["TORTOISE-03"]="School collector",["KRAKEN-04"]="Deep hunter" }
U.WeaponOrder={"BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance"}
local terminal={Docked=true,Docking=true,Recall=true}
local activeCapture={AIM=true,DEPLOY=true,RETRIEVING=true,TETHER=true}
function U.new(userId)
 return setmetatable({UserId=userId,SessionId=nil,Vehicle=nil,Capture=nil,Private=nil,PublicPlots=nil,ViewedPlot=nil,Weapon=nil,Panel=nil,Pending=nil,LastReceipt=nil,SelectedFrame="GUPPY-01",SelectedSlot=1,SelectedSpecimen=nil,Selection=nil,Context={}},U)
end
function U:setSession(sid)
 if not nonempty(sid) then sid=nil end;if sid==self.SessionId then return false end
 self.SessionId=sid;self.Vehicle=nil;self.Capture=nil;self.Private=nil;self.PublicPlots=nil;self.ViewedPlot=nil;self.Weapon=nil;self.Pending=nil;self.LastReceipt=nil;self.Panel=nil
 self.SelectedFrame="GUPPY-01";self.SelectedSlot=1;self.SelectedSpecimen=nil;self.Selection=nil;self.Context={};return true
end
function U:vehicle(s)
 if type(s)~="table" or s.OwnerUserId~=self.UserId or s.WorldSessionId~=self.SessionId or not nonempty(self.SessionId) or not finite(s.Generation) or not finite(s.Revision) then return false end
 local old=self.Vehicle
 if old and (s.Generation<old.Generation or (s.Generation==old.Generation and s.Revision<old.Revision)) then return false end
 if old and s.Generation~=old.Generation then self.Capture=nil;self.Weapon=nil;self.Selection=nil end
 self.Vehicle=s
 if terminal[s.Phase] then self.Capture=nil;self.Selection=nil;self.Weapon=nil end
 return true
end
function U:capture(s)
 local v=self.Vehicle
 if type(s)~="table" or not nonempty(self.SessionId) or not v or terminal[v.Phase] or s.SessionId~=tostring(v.WorldSessionId)..":"..tostring(v.Generation)..":"..tostring(v.VehicleId) or not finite(s.ServerTime) or type(s.Phase)~="string" then return false end
 if self.Capture and s.ServerTime<self.Capture.ServerTime then return false end
 self.Capture=s;self.Selection=nil
 if type(s.SelectedTarget)=="table" and type(s.Creatures)=="table" then
  for _,t in ipairs(s.Creatures)do if t.Id==s.SelectedTarget.Id then self.Selection={Target=t,CanEnter=s.CanEnter==true};break end end
 end
 return true
end
function U:profile(s)
 if type(s)~="table" or s.OwnerUserId~=self.UserId or not nonempty(self.SessionId) or not finite(s.Generation) or not finite(s.Revision) then return false end
 if s.SessionId~=nil and s.SessionId~=self.SessionId then return false end
 local old=self.Private
 if old and (s.Generation<old.Generation or (s.Generation==old.Generation and s.Revision<old.Revision)) then return false end
 if old and s.Generation~=old.Generation then self.Pending=nil;self.LastReceipt=nil;self.ViewedPlot=nil end
 self.Private=s;return true
end
-- Public DTOs are copied/allowlisted; never retain private economy/storage on a visit.
function U.publicPlot(s)
 if type(s)~="table" or not (type(s.PlotId)=="string" or finite(s.PlotId)) then return nil end
 local row={PlotId=s.PlotId,OwnerUserId=if finite(s.OwnerUserId) then s.OwnerUserId else nil,Generation=if finite(s.Generation) then s.Generation else nil,Revision=if finite(s.Revision) then s.Revision else nil,Prestige=if finite(s.Prestige) then s.Prestige else nil,VisibleVisitorTarget=if finite(s.VisibleVisitorTarget) then s.VisibleVisitorTarget else nil,Occupied=s.Occupied==true,Loading=s.Loading==true,VisitorsPerMin=if finite(s.VisitorsPerMin) then s.VisitorsPerMin else nil,Name=safeString(s.Name or s.AquariumName,"Available plot",48),OwnerName=safeString(s.OwnerName or s.DisplayName,"Collector",32),Level=if finite(s.Level) then s.Level else nil,Position=s.Position}
 if type(s.Rooms)=="table" then row.Rooms={};for id,yes in pairs(s.Rooms)do if nonempty(id) and yes==true then row.Rooms[id]=true end end end
 if type(s.Tanks)=="table" then row.Tanks={};for id,v in pairs(s.Tanks)do if nonempty(id) and type(v)=="table" then row.Tanks[id]={RoomId=v.RoomId,WaterType=v.WaterType,SizeClass=v.SizeClass,Specimen=if type(v.Specimen)=="table" then {SpeciesId=v.Specimen.SpeciesId,SizeClass=v.Specimen.SizeClass,Count=v.Specimen.Count,Quality=v.Specimen.Quality,Featured=v.Specimen.Featured==true} else nil} end end end
 if type(s.Featured)=="table" then row.Featured={SpeciesId=s.Featured.SpeciesId,SizeClass=s.Featured.SizeClass,Rarity=s.Featured.Rarity,Name=s.Featured.Name} end
 return row
end
function U:plotList(list)
 if type(list)~="table" then return false end
 local rows,seen={},{}
 for _,entry in ipairs(list)do local row=U.publicPlot(entry);if row and not seen[row.PlotId] and #rows<plots then seen[row.PlotId]=true;table.insert(rows,row)end end
 self.PublicPlots=rows;return true
end
function U:viewPlot(dto)
 if dto==nil then self.ViewedPlot=nil;return true end
 local row=U.publicPlot(dto);if row==nil then return false end;self.ViewedPlot=row;return true
end
function U:receipt(ack)
 if type(ack)~="table" or not self.Pending or ack.RequestId~=self.Pending.RequestId or ack.Sequence~=self.Pending.Sequence then return false end
 if ack.Generation~=nil and ack.Generation~=self.Pending.Generation then return false end
 if type(ack.State)=="table" then self:profile(ack.State) end
 self.LastReceipt={Ok=ack.Ok==true,Reason=safeString(ack.Reason,if ack.Ok then "Confirmed" else "Unavailable",100),Result=ack.Result,Revision=ack.Revision,RequestId=ack.RequestId}
 if ack.Reason~="SavePending" and ack.Reason~="ProfileBusy" then self.Pending=nil end;return true
end
function U:beginOwner(action,payload,requestId)
 local p=self.Private
 if not p or not nonempty(action) or not nonempty(requestId) or self.Pending or not finite(p.NextSequence) or not self:canOwnerAction(action,payload) then return nil end
 local cmd={Generation=p.Generation,Sequence=p.NextSequence,RequestId=requestId,Action=action,Payload=if type(payload)=="table" then payload else {}}
 self.Pending=cmd;return cmd
end
function U:retryOwner()return self.Pending end
function U:mode()
 local v=self.Vehicle;local c=self.Capture
 if v and not terminal[v.Phase] then
  if (v.Phase=="Capture") or (c and activeCapture[c.Phase]) then return if c and c.Target and c.Target.SpeciesId=="MIREMAW" then "Boss" else "Capture" end
  local t=c and c.Target or (self.Selection and self.Selection.Target)
  if t and (t.State=="TELL" or t.State=="ACTIVE" or t.State=="RECOVERY" or t.Telegraph~=nil or (finite(t.Guard) and finite(t.GuardMax) and t.Guard<t.GuardMax)) then return "Combat" end
  return "Flight"
 end
 if self.ViewedPlot then return if self.Private and self.ViewedPlot.PlotId==self.Private.PlotId and self.ViewedPlot.OwnerUserId==self.UserId and self.ViewedPlot.Generation==self.Private.Generation then "Aquarium" else "Visit" end
 return "Dock"
end
local aquariumActions={Exhibit=true,Store=true,Sell=true,CollectIncome=true,BuyRoom=true,BuyDecoration=true,RotateDecoration=true,RemoveDecoration=true,Feature=true,BuyTreat=true,UseTreat=true,RenameAquarium=true,FavouriteSpecimen=true}
local dockActions={BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true}
function U:canOwnerAction(action,payload)
 if self.Private==nil or self.Private.OwnerUserId~=self.UserId or self.SessionId==nil then return false end
 local mode=self:mode()
 if aquariumActions[action] then
  if mode~="Aquarium" then return false end
  if action=="CollectIncome" then return self.Context.NearRegister==true end
  if action=="BuyRoom" then return self.Context.NearBuild==true end
  if action=="BuyDecoration" or action=="RotateDecoration" or action=="RemoveDecoration" then return self.Context.NearBuild==true or (type(payload)=="table" and self.Context.NearSocketId~=nil and payload.SocketId==self.Context.NearSocketId) end
  return true
 end
 if dockActions[action] then return (mode=="Dock" or mode=="Aquarium") and self.Vehicle~=nil and self.Vehicle.Phase=="Docked" and (self.Context.NearForge==true or self.Context.NearDock==true or self.Vehicle.CanBoard==true) end
 if action=="ClaimQuest" then return mode~="Visit" end
 return false
end
function U:open(panel)
 if panel==nil then self.Panel=nil;return true end
 local modes=self:mode();local allow={Index=true,Quests=true,Events=true,Rewards=true,Settings=true,Plots=true,Status=true,Shop=true,Hangar=true,Build=true,Animals=true,Supplies=true,Manage=true}
 if not allow[panel] then return false end
 if panel=="Hangar" and (modes=="Flight" or modes=="Combat" or modes=="Capture" or modes=="Boss") then panel="Status" end
 if (panel=="Build" or panel=="Animals" or panel=="Supplies" or panel=="Manage") and modes~="Aquarium" then return false end
 self.Panel=panel;return true
end
function U:primary(now)
 local mode=self:mode();local v=self.Vehicle;local c=self.Capture;local p=self.Private
 if self.Panel then return {Label="",Enabled=false} end
 if mode=="Visit" then return {Label="MY AQUARIUM",Action="VisitHome",Enabled=p~=nil} end
 if mode=="Aquarium" then
  local aquarium=p and p.Aquarium or nil;local coins=aquarium and aquarium.UnclaimedCoins
  if self.Context.NearRegister==true then return {Label=if finite(coins) and coins>0 then "COLLECT "..U.coins(coins) else "NO INCOME YET",Action="Owner:CollectIncome",Enabled=finite(coins) and coins>0 and self.Pending==nil,Sub="At your collection register"} end
  if self.Context.NearBuild==true or self.Context.NearSocketId~=nil then return {Label="BUILD & EXPAND",Action="Panel:Build",Enabled=p~=nil} end
  if self.Context.NearTankId~=nil then return {Label="MANAGE TANK",Action="Panel:Animals",Enabled=p~=nil}end
  return {Label="MY AQUARIUM",Action="Panel:Manage",Enabled=p~=nil}

 end
 if mode=="Dock" then return {Label="BOARD "..(v and tostring(v.FrameId):gsub("%-%d+$","") or "SUBMARINE"),Action="Board",Enabled=v~=nil and (v.CanBoard==true or self.Context.CanBoard==true) and v.Phase=="Docked",Sub=if v then "Launch from the dock" else "Connecting to your submarine…"} end
 if not v then return {Label="CONNECTING…",Enabled=false} end
 if c and (c.Phase=="DEPLOY" or c.Phase=="RETRIEVING") then return {Label=if c.Phase=="DEPLOY" then "DEPLOYING…" else "SECURING…",Enabled=false} end
 if c and c.Saving then return {Label="SECURING POD…",Enabled=false} end
 if c and c.Phase=="AIM" then return {Label=if v.FrameId=="KRAKEN-04" then "FIRE TETHER" elseif v.FrameId=="TORTOISE-03" then "DEPLOY NET" else "GRAB",Action="Capture:Grab",Enabled=c.CaptureEnabled==true,Reason=c.Reason,TargetId=c.Target and c.Target.Id} end
 local pods=if c and finite(c.PodCount) then c.PodCount elseif p and finite(p.PodCount) then p.PodCount else nil
 local capacity=if c and finite(c.PodCapacity) then c.PodCapacity elseif p and finite(p.PodCapacity) then p.PodCapacity else nil
 if pods and capacity and capacity>0 and pods>=capacity then return {Label=if v.CanDock==true then "DOCK" else "RETURN HOME",Action=if v.CanDock==true then "Dock" else "PlotHome",Enabled=true,Reason="Specimen pods full · Return to dock"} end
 if v.CanDock==true or self.Context.CanDock==true then return {Label="DOCK",Action="Dock",Enabled=true} end
 local selected=self.Selection
 local t=c and c.Target or (selected and selected.Target)
 local exposed=t and finite(t.StunnedUntil) and finite(now) and t.StunnedUntil>now
 if t and selected and selected.CanEnter then return {Label="DEPLOY ARM",Action="Capture:Enter",Enabled=true,TargetId=t.Id,Reason=if exposed then "Exposed · Capture now" else c.Reason} end
 if mode=="Combat" and t and self.Weapon and self.Weapon.SelectedReady==true then return {Label="FIRE",Action="Weapon:Fire",Enabled=true,TargetId=t.Id} end
 return {Label="SCAN",Action="Capture:Sonar",Enabled=c~=nil and finite(c.SonarReadyAt) and finite(now) and now>=c.SonarReadyAt,Reason=if t then "Select a compatible target in view" else "Reveal nearby creatures"}
end
function U.energy(capacity,slots,selectedSlot,proposedCost)
 if not finite(capacity) or capacity<0 or type(slots)~="table" or (proposedCost~=nil and (not finite(proposedCost) or proposedCost<0 or proposedCost>100 or (selectedSlot~=1 and selectedSlot~=2))) then return {Ready=false,Label="Energy unavailable",Enabled=false} end
 local sum=0;local current=0
 for i=1,2 do local s=slots[i];local cost=if type(s)=="table" then s.EnergyCost else 0;if not finite(cost) or cost<0 then return {Ready=false,Label="Energy unavailable",Enabled=false} end
  current+=cost;sum+=if i==selectedSlot and proposedCost~=nil then number(proposedCost,0,0,100) else cost
 end
 local valid=sum<=capacity
 return {Ready=true,Used=sum,Current=current,Capacity=capacity,Valid=valid,Enabled=valid,Ratio=if capacity>0 then math.clamp(sum/capacity,0,1) else 0,Label=string.format("%s%d / %d",if valid then "ENERGY " else "OVER CAPACITY: ",sum,capacity)}
end
function U.coins(v)
 if not finite(v) then return "—" end;v=math.max(0,math.floor(v+.5))
 if v>=1e9 then return string.format("%.1fB",v/1e9) elseif v>=1e6 then return string.format("%.1fM",v/1e6) elseif v>=10000 then return string.format("%.1fK",v/1000) end
 return tostring(v)
end
function U.target(s,now,selected)
 local t=if type(s)=="table" then s.Target or selected else nil;if type(t)~="table" or not nonempty(t.Id) then return nil end
 local max=number(t.GuardMax,0,0,1e6);local guard=number(t.Guard,0,0,max);local threshold=number(t.StaggerThreshold,0,0,1e6);local stagger=number(t.Stagger,0,0,threshold)
 local stun=if finite(t.StunnedUntil) and finite(now) then math.max(0,t.StunnedUntil-now) else 0
 return {Id=t.Id,Name=safeString(t.Name or t.SpeciesId,"Creature",48),Rarity=safeString(t.Rarity,"Undiscovered",20),Guard=guard,GuardMax=max,GuardRatio=if max>0 then guard/max else 0,StaggerRatio=if threshold>0 then stagger/threshold else 0,Exposed=stun>0,StunSeconds=stun,State=safeString(t.State,"In view",24),Telegraph=t.Telegraph,Reason=s.Reason}
end
function U.specimens(profile)
 local out={};if type(profile)~="table" or type(profile.Specimens)~="table" then return out end
 for id,e in pairs(profile.Specimens)do if nonempty(id) and type(e)=="table" then table.insert(out,{Id=id,Name=safeString(e.DisplayName or e.SpeciesId,"Specimen",40),SpeciesId=e.SpeciesId,SizeClass=safeString(e.SizeClass,"Unknown",18),Rarity=safeString(e.Rarity,"Unknown",18),WaterType=safeString(e.WaterType,"Unknown",20),Location=e.Location,TankId=e.TankId,SaleCoins=e.SaleCoins,Count=e.Count or 1,Favourite=e.Favourite==true,AttractionPoints=e.AttractionPoints}) end end
 table.sort(out,function(a,b)if a.Location~=b.Location then return tostring(a.Location)<tostring(b.Location) end;if a.Name~=b.Name then return a.Name<b.Name end;return a.Id<b.Id end);return out
end
function U.indexCount(profile)return if profile and type(profile.FishIndex)=="table" then count(profile.FishIndex) else nil end
function U:setContext(context)self.Context=if type(context)=="table" then context else {};return true end
function U.safeNumber(v,def,lo,hi)return number(v,def,lo,hi) end
return U
