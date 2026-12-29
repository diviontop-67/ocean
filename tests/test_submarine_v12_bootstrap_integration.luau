-- Actual server boot Script, actual world Builder/Config, vehicle service,
-- lease/profile/economy, capture/encounter, research/events and remote routing.
-- Lune mocks network, scheduling, player avatars and spatial engine contact;
-- no Studio, live DataStore, publication or imported art claim.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local serde=require("@lune/serde")
local rb=require("@lune/roblox")
Vector3,CFrame,Instance=rb.Vector3,rb.CFrame,rb.Instance
local Config=require("../src/submarine/SubmarineConfig")
local Context=require("../src/submarine/SubmarineInteractionContext")
local Motion=require("../src/submarine/SubmarineSessionService")
local NativeAdapter=require("../src/submarine/SubmarineWorldAdapter")
local Rig=require("../src/submarine/SubmarineVisualRig")
local Cosmetic=require("../src/submarine/SubmarineCosmeticGear")
local Store=require("../src/aquarium/ProfileStore")
local Aquarium=require("../src/aquarium/AquariumService")
local MerchantCatalog=require("../src/aquarium/MerchantCatalog")
local MerchantAccess=require("../src/aquarium/MerchantAccessService")
local Monetization=require("../src/aquarium/MonetizationCatalog")
local PassEntitlement=require("../src/aquarium/PassEntitlementService")
local Migration=require("../src/aquarium/LegacyMigration")
local Research=require("../src/aquarium/ResearchProgressionService")
local Environment=require("../src/aquarium/EnvironmentalEventService")
local Metrics=require("../src/aquarium/GameplayMetrics")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local CreatureCatalog=require("../src/subcapture/CreatureCatalog")
local AqCatalog=require("../src/aquarium/AquariumCatalog")
local CaptureRules=require("../src/subcapture/CaptureRules")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local RealTerrainAdmission=require("../src/overhaul_world/TerrainAdmission")
local checks=0
local function check(v,m)checks+=1;assert(v,m or tostring(checks))end
local function signal()
 local s={Handlers={}}
 function s:Connect(f)table.insert(self.Handlers,f);return {Disconnect=function()end}end
 function s:Fire(...)for _,fn in ipairs(self.Handlers)do fn(...)end end
 return s
end
local function tree(class,name)
 local o={ClassName=class,Name=name or class,Children={},Attrs={}}
 local mt={__index=function(self,k)
  if k=="Parent"then return rawget(self,"_parent")end
  for _,n in ipairs(self.Children)do if n.Name==k then return n end end
 end,__newindex=function(self,k,v)
  if k~="Parent"then rawset(self,k,v);return end
  local old=rawget(self,"_parent");if old then local i=table.find(old.Children,self);if i then table.remove(old.Children,i)end end
  rawset(self,"_parent",v);if v then table.insert(v.Children,self)end
 end}
 setmetatable(o,mt)
 function o:FindFirstChild(n,deep)
  for _,x in ipairs(self.Children)do if x.Name==n then return x end;if deep then local d=x:FindFirstChild(n,true);if d then return d end end end
 end
 function o:WaitForChild(n)local x=self:FindFirstChild(n);assert(x,"Missing mocked deployed child "..n);return x end
 function o:IsA(n)return self.ClassName==n end
 function o:GetChildren()return table.clone(self.Children)end
 function o:GetAttribute(n)return self.Attrs[n]end
 function o:SetAttribute(n,v)self.Attrs[n]=v end
 if class=="RemoteEvent"or class=="UnreliableRemoteEvent"then
  o.OnServerEvent=signal();o.Messages={}
  function o:FireClient(player,v)local list=self.Messages[player]or{};self.Messages[player]=list;table.insert(list,v)end
 end
 return o
end
local W=luau.load(fs.readFile("src/overhaul_world/WorldConfig.luau"),{environment={Vector3=Vector3}})()
local Art=luau.load(fs.readFile("src/overhaul_world/WorldArtBounds.luau"),{environment={Vector3=Vector3}})()
local registry=rb.Instance.new("Folder")
local nativeWorldRoot=rb.Instance.new("Folder")
local actualWorld
local builder=luau.load(fs.readFile("src/overhaul_world/WorldBuilder.luau"),{environment={
 script={Parent={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds"}},
 require=function(n)return if n=="WorldConfig"then W elseif n=="WorldArtBounds"then Art else error("unexpected module")end,
 Vector3=Vector3,CFrame=CFrame,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim,Enum=rb.Enum,Instance=Instance,
 game={GetService=function()return registry end},
}})()
local spatialAdapter
local function fixture(qa,acceptedCount,withTemplates,passFixture,terrainRequested,noTerrainModule)
 local t=1700700000;local nonce=0
 local workspace=tree("Workspace");workspace:SetAttribute("TT_GameplayExperience","SubmarineV12")
 workspace:SetAttribute("TT_SubmarineQA",qa==true);workspace:SetAttribute("TT_TerrainPreflightRequested",terrainRequested==true);workspace:SetAttribute("VoyageRuntimeMode",if acceptedCount>0 then "Game"else "Menu")
 function workspace:GetServerTimeNow()return t end
 local merchantObstructed=false
 function workspace:Raycast()return if merchantObstructed then {Distance=1,Instance=actualWorld}else nil end
 function workspace:Blockcast()return nil end
 function workspace:GetPartBoundsInBox()return {}end
 local rs,sss=tree("ReplicatedStorage"),tree("ServerScriptService")
 local run={Heartbeat=signal(),IsStudio=function()return qa==true end}
 local players={Players={},PlayerRemoving=signal(),ClassName="Players"}
 function players:GetPlayers()return table.clone(self.Players)end
 for i=1,7 do
  local p=tree("Player","Player"..i);p.UserId=-i;p.Parent=nil;rawset(p,"_parent",players)
  -- Only QA accepts synthetic negative IDs; non-QA fixture uses positive.
  if not qa or passFixture then p.UserId=900+i end
  p:SetAttribute("VoyageMode",if i<=acceptedCount then "Game"else "Menu")
  p:SetAttribute("VoyageSessionId",if i<=acceptedCount then "AcceptedFixture"else nil)
  local char={}
  local hum={Health=100,SeatPart=nil}
  local root={Position=Vector3.new(0,6.5,0),IsA=function(_,n)return n=="BasePart"end,IsDescendantOf=function(_,x)return x==char end}
  root.AssemblyRootPart=root
  function char:FindFirstChildOfClass(n)return if n=="Humanoid"then hum else nil end
  function char:FindFirstChild(n)return if n=="HumanoidRootPart"then root else nil end
  p.Character=char;p.CharacterAdded=signal();p.AvatarRoot=root
  table.insert(players.Players,p)
 end
 local function folder(parent,n)local f=tree("Folder",n);f.Parent=parent;return f end
 if withTemplates then local tt=folder(rs,"TempestTide");local v12=folder(tt,"V12");folder(v12,"Templates")end
 local map={}
 local function add(parent,group,items)
  local f=folder(parent,group)
  for n,v in pairs(items)do local m=tree("ModuleScript",n);m.Parent=f;map[m]=v end
 end
 local buildCalls,dataCalls,terrainCalls=0,0,0
 local damageHook,encounterInstance,encounterOptions,motionInstance,metricsInstance,passInstance,aquariumInstance,captureInstance,researchInstance
 local privateBuilds,cosmeticRefreshes,plotUpdates=0,0,0
 local afterUnload,holdNextWrite
 local admitCount=0
 -- Explicit test-only positive account IDs and in-memory platform responses
 -- exercise private settled-status publication; the actual QA bootstrap's
 -- platform guard still prevents any real lookup or accepted native prompt.
 local purchaseMock={Proof={Owned=false,Active=false},Calls=0}
 function purchaseMock:GetPassOwnershipAsync(_,id)assert(id==123456);self.Calls+=1;if self.Fail then error("simulated unavailable platform")end;return table.clone(self.Proof)end
 function purchaseMock:GetProductInfoAsync(id,kind)assert(id==123456 and kind==rb.Enum.InfoType.GamePass);return {TargetId=id,IsForSale=true,PriceInRobux=100}end
 local PassFixture={new=function(opts)
  if passFixture then opts.MarketplaceService=purchaseMock;opts.ConfiguredIds={DoubleMoney=123456};opts.PlatformDisabled=false end
  passInstance=PassEntitlement.new(opts);return passInstance
 end}
 local backend, failAfter, outage, loseDecision = nil, {}, {}, {}
 local StoreFixture={StoreName=Store.StoreName,new=function(opts)
  backend=opts.Backend;local update=backend.UpdateAsync
  backend.UpdateAsync=function(self,key,fn)
    if holdNextWrite then holdNextWrite(key)end
   if outage[key]then error("fixture persistence temporarily unavailable")end
   local wroteCapture,wroteDecision=false,false
   local result=update(self,key,function(old)
    local next=fn(old)
    if failAfter[key]and old and next and old.Data and next.Data and next.Data.NextSpecimen>old.Data.NextSpecimen then wroteCapture=true end
    if loseDecision[key]and old and next and old.Data and next.Data and old.Data.CrashRecovery and not next.Data.CrashRecovery and next.Data.NextSequence>old.Data.NextSequence then
     if loseDecision[key]=="Before"then loseDecision[key]=nil;outage[key]=true;error("fixture decision not committed")end
     wroteDecision=true
    end
    return next
   end)
   if wroteCapture then failAfter[key]=nil;outage[key]=true;error("fixture capture committed but response lost")end
   if wroteDecision then loseDecision[key]=nil;outage[key]=true;error("fixture crash resolution committed but response lost")end
   return result
  end
  return Store.new(opts)
 end}
 local Builder={Build=function(_,opts)
  buildCalls+=1
  actualWorld=builder.Build(nativeWorldRoot,{templates=registry,allowFallback=opts.allowFallback,catalog=AqCatalog})
  check(actualWorld~=nil and #actualWorld.Plots:GetChildren()==6,"actual native six-plot world in boot")
  -- Lune Instances do not derive Position from CFrame like Studio.
  for _,node in ipairs(actualWorld:GetDescendants())do if node:IsA("BasePart")then
   local ok=pcall(function()return node.Position end);if not ok then node.Position=node.CFrame.Position end
  end end
  return actualWorld
 end,SetPlotState=function(world,dto)
  plotUpdates+=1
  local ok,why=builder.SetPlotState(world,dto)
  if not ok then print("SetPlotState failed",dto.PlotId,dto.Generation,dto.Revision,why)end
  for _,node in ipairs(world:GetDescendants())do if node:IsA("BasePart")then
   local got=pcall(function()return node.Position end);if not got then node.Position=node.CFrame.Position end
  end end
  return ok,why
 end}
 local Adapter={new=function(opts)
  local f=Instance.new("Folder");f.Name="QAActualSubRootModels";f.Parent=nativeWorldRoot
  local a=setmetatable({World=opts.World,Workspace=workspace,WorldConfig=W,Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0},Models={}},NativeAdapter)
  spatialAdapter=a
  function a:DockPose(_,plotId,frame)
   local markers=if frame.Water.Saltwater and not frame.Water.Freshwater then actualWorld.SaltLaunches else actualWorld.Launches
   return markers:FindFirstChild(plotId).CFrame
  end
  function a:CreateVehicle(uid,frame,pose,id,gen)
   local model=Instance.new("Model");model.Name=id;model.Parent=f
   local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=pose;root.Anchored=true;root.Parent=model
   model:SetAttribute("TT_V12OwnerUserId",uid);model:SetAttribute("TT_V12Generation",gen)
   local handle={Root=root,Model=model};self.Models[uid]=handle;return handle
  end
  function a:CanBoard(uid)
   local p=opts.PlayerForUid(uid);return p~=nil and (p.AvatarRoot.Position-actualWorld.BoardingPoint.Position).Magnitude<=18
  end
  function a:OnBoard(uid)local p=opts.PlayerForUid(uid);p.Boarded=true;return true end
  function a:OnExit(uid)local p=opts.PlayerForUid(uid);if p then p.Boarded=false;p.AvatarRoot.Position=actualWorld.BoardingExit.Position end;return true end
  function a:IsLiving(uid)return opts.PlayerForUid(uid)~=nil end
  function a:PlaceAvatar(uid,plotId)local p=opts.PlayerForUid(uid);if not p then return false end;p.AvatarRoot.Position=actualWorld.PlotSpawns:FindFirstChild(plotId).Position;return true end
  return a
 end}
 local AquariumFixture={SamePublicPlot=Aquarium.SamePublicPlot,new=function(opts)
  local a=Aquarium.new(opts);aquariumInstance=a
  local realAdmit=a.Admit
  function a:Admit(...)admitCount+=1;return realAdmit(self,...)end
  local read=a.GetOwnerState
  function a:GetOwnerState(uid)privateBuilds+=1;return read(self,uid)end
  local realUnload=a.Unload
  function a:Unload(...)
   local ok,result=realUnload(self,...)
   if ok and afterUnload then local hook=afterUnload;afterUnload=nil;hook(result)end
   return ok,result
  end
  return a
 end}
 local CosmeticFixture={SetPods=function(root,profile)cosmeticRefreshes+=1;return Cosmetic.SetPods(root,profile)end,SetControlVisual=Cosmetic.SetControlVisual,ValidateTemplates=Cosmetic.ValidateTemplates,new=Cosmetic.new}
 add(rs,"AquariumShared",{AquariumCatalog=AqCatalog,MerchantCatalog=MerchantCatalog,MonetizationCatalog=Monetization})
 add(rs,"SubmarineShared",{SubmarineConfig=Config,SubmarineInteractionContext=Context,SubmarineVisualRig=Rig})
 add(rs,"OverhaulWorldShared",{WorldConfig=W,WorldBuilder=Builder})
 local worldServer={VisitorAvatarFactory={Start=function()return nil end,Stop=function()end}}
 if noTerrainModule~=true then worldServer.TerrainAdmission={Preflight=function(opts)terrainCalls+=1;return RealTerrainAdmission.Preflight(opts)end}end
 add(sss,"OverhaulWorldServer",worldServer)
 add(sss,"SubmarineServer",{SubmarineSessionService={new=function(opts)motionInstance=Motion.new(opts);return motionInstance end},SubmarineWorldAdapter=Adapter,SubmarineCosmeticGear=CosmeticFixture})
 add(sss,"AquariumServer",{ProfileStore=StoreFixture,AquariumService=AquariumFixture,LegacyMigration=Migration,ResearchProgressionService={new=function(opts)researchInstance=Research.new(opts);return researchInstance end},EnvironmentalEventService=Environment,GameplayMetrics={new=function(opts)metricsInstance=Metrics.new(opts);return metricsInstance end},MerchantAccessService=MerchantAccess,PassEntitlementService=PassFixture})
 add(sss,"SubcaptureServer",{CreatureEncounterService={new=function(opts)damageHook=opts.Damage;encounterOptions=opts;encounterInstance=Encounter.new(opts);return encounterInstance end},SubCaptureService={new=function(opts)captureInstance=Capture.new(opts);return captureInstance end}})
 add(rs,"SubcaptureShared",{SubCaptureClient={ValidateTemplates=function(folder)return false,CreatureCatalog.TemplateKeys()end}})
 local services={Workspace=workspace,Players=players,ReplicatedStorage=rs,ServerScriptService=sss,RunService=run,
  HttpService={GenerateGUID=function()nonce+=1;return "boot-fixture-"..nonce end,JSONEncode=function(_,v)return serde.encode("json",v)end},
  DataStoreService={GetDataStore=function()dataCalls+=1;error("Never call live DataStore in this fixture")end},
  TextService={},}
 local g={JobId="test",GetService=function(_,n)return assert(services[n],"Unexpected "..n)end,BindToClose=function(_,fn)services.Close=fn end}
 local waiting, managed={},{}
 local function resumeThread(thread)
  local ok,delay=coroutine.resume(thread);assert(ok,tostring(delay))
  if coroutine.status(thread)~="dead"then table.insert(waiting,{Thread=thread,At=t+math.max(.01,tonumber(delay)or .01)})
  else managed[thread]=nil end
 end
 local tasks={spawn=function(fn)local thread=coroutine.create(fn);managed[thread]=true;resumeThread(thread)end,
  wait=function(delay)local thread=coroutine.running();if managed[thread]then return coroutine.yield(delay)end;error("FIXTURE_WAIT")end}
 local function step(dt)
  t+=dt;run.Heartbeat:Fire(dt)
  local pending=waiting;waiting={}
  for _,row in ipairs(pending)do if row.At<=t then resumeThread(row.Thread)else table.insert(waiting,row)end end
 end
 local chunk=luau.load(fs.readFile("src/submarine/SubmarineBootstrap.server.luau"),{environment={
  game=g,require=function(token)return assert(map[token],"Missing deployed module "..tostring(token))end,
  Instance={new=function(class)return tree(class)end},Vector3=Vector3,CFrame=CFrame,task=tasks,Enum=rb.Enum,RaycastParams={new=function()return {}end},
  os={time=function()return math.floor(t)end,clock=os.clock},warn=function()end,
 }})
 local success,err=pcall(chunk)
 return {Ok=success,Error=err,ActualWorld=actualWorld,TerrainPreflightCalls=terrainCalls,Workspace=workspace,RS=rs,Players=players,Run=run,Services=services,Builds=buildCalls,DataCalls=dataCalls,Metrics=metricsInstance,PassService=passInstance,PurchaseMock=purchaseMock,
  Step=step,Spawn=tasks.spawn,Now=function()return t end,Damage=function(...)return damageHook(...)end,Encounter=encounterInstance,EncounterOptions=encounterOptions,Motion=motionInstance,Aquarium=aquariumInstance,Capture=captureInstance,Research=researchInstance,
  Counts=function()return privateBuilds,cosmeticRefreshes,plotUpdates end,
  Admits=function()return admitCount end,
  HoldNextWrite=function(uid,seconds)holdNextWrite=function(key)
   if key=="User_"..uid then holdNextWrite=nil;tasks.wait(seconds)end
  end end,
  SetMerchantObstruction=function(blocked)merchantObstructed=blocked==true end,
  AfterNextUnload=function(fn)afterUnload=fn end,
  LoseCaptureResponse=function(uid)failAfter["User_"..uid]=true end,
  LoseCrashChoiceResponse=function(uid,mode)loseDecision["User_"..uid]=mode end,
  SetOutage=function(uid,on)outage["User_"..uid]=if on then true else nil end,
  IsOutage=function(uid)return outage["User_"..uid]==true end,
  Durable=function(uid)return backend:GetAsync("User_"..uid)end,
  AcquireReplacement=function(uid)
   local other=Store.new({StoreName=Store.StoreName,Backend=backend,Clock=function()return math.floor(t)end,
    Token=function()nonce+=1;return "audit-replacement-"..nonce end,JobId="other-fixture",
    LegacyReader=function()return true,{Version=1,Status="Complete"}end})
   local ok,data=other:Acquire(uid);return ok,data,other
  end}
end
-- Actual bootstrap must wait before building in unauthenticated menu, and
-- production missing required template artifacts must abort pre-DataStore.
local menu=fixture(false,0,false)
check(not menu.Ok and tostring(menu.Error):find("FIXTURE_WAIT")and menu.Builds==0 and menu.DataCalls==0,"menu does not construct V12 world or acquire a profile")
local missing=fixture(false,1,false)
check(missing.Ok and missing.Builds==0 and missing.DataCalls==0 and missing.Workspace:GetAttribute("TT_SubmarineRuntimeReady")~=true and type(missing.Workspace:GetAttribute("TT_SubmarineRuntimeError"))=="string","production missing art fails closed before profile acquisition")
local deniedTerrain=fixture(false,1,false,false,true)
check(deniedTerrain.Ok and deniedTerrain.Builds==0 and deniedTerrain.TerrainPreflightCalls==0,"non-QA cannot enter terrain preflight by request attribute")
local boot=fixture(true,6,false)
check(boot.Ok,tostring(boot.Error));check(boot.Builds==1 and boot.DataCalls==0 and boot.Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true,"explicit Studio-only isolated memory boot")
check(boot.TerrainPreflightCalls==0 and boot.ActualWorld:GetAttribute("TT_TerrainPreflightStatus")==nil,"default actual Bootstrap does no optional terrain work")
local R=boot.RS.TempestTide.V12.Remotes
check(R.SubInput:IsA("UnreliableRemoteEvent")and R.SubRelease:IsA("RemoteEvent"),"actual deployed separate input/release remotes")
local function player(i)return boot.Players.Players[i]end
local function latest(remote,p)
 local messages=remote.Messages[p]or{};local view=messages[#messages]
 if remote.Name=="AquariumOwnerState"then
  local result=remote.Parent:FindFirstChild("AquariumOwnerResult")
  local a=result and result.Messages[p]or{};local doc=nil;for i=#a,1,-1 do if a[i].Ok and a[i].State then doc=a[i].State;break end end
  if doc and (not view or doc.Generation>view.Generation or doc.Generation==view.Generation and doc.Revision>view.Revision)then return doc end
 end
 return view
end
for i=1,6 do
 local p=player(i);local s=latest(R.SubState,p);local profile=latest(R.AquariumOwnerState,p)
 check(s and profile and s.OwnerUserId==1000000+i and s.Phase=="Docked","actual unique owner profile/vehicle targeted")
 check(profile.PlotId==Config.PlotIds[i]and actualWorld.Plots:FindFirstChild(profile.PlotId):GetAttribute("OwnerUserId")==s.OwnerUserId,"actual durable plot DTO applied ("..profile.PlotId.."/"..tostring(actualWorld.Plots:FindFirstChild(profile.PlotId):GetAttribute("OwnerUserId")).."/"..tostring(s.OwnerUserId)..") to native authored fallback model")
 check(s.HullMax==100 and s.ShieldMax==50 and s.SonarRange==90 and s.OrdinaryCapacity==3,"owned default tuning actual vehicle")
 local fixed=profile.Gear and profile.Gear.Loadouts["GUPPY-01"]
 check(profile.Gear.FixedLoadout==true and fixed and fixed.Slot1 and fixed.Slot2 and fixed.Slot1~=fixed.Slot2,"actual persisted two fixed starter gear identities")
 check(profile.Gear.Inventory[fixed.Slot1].WeaponId=="BubbleRepeater"and profile.Gear.Inventory[fixed.Slot2].WeaponId=="BubbleRepeater"and profile.FrameRequirements["GUPPY-01"].Role=="Collector"and profile.FrameRequirements["MANTA-02"].Role=="Scout"and profile.FrameRequirements["TORTOISE-03"].Role=="Defense"and profile.FrameRequirements["KRAKEN-04"].Role=="Attack","actual canonical fixed items and all four class labels in admitted owner DTO")
 local passes=latest(R.PassState,p);check(passes and passes.OwnerUserId==s.OwnerUserId and passes.Generation==profile.Generation and passes.PlotId==profile.PlotId and passes.WorldSessionId==s.WorldSessionId,"private exact admission pass DTO")
 local offer=passes.Offers.DoubleMoney;check(offer.Status=="Disabled"and offer.PassId==nil and offer.CanPrompt==false and offer.Multiplier==1 and passes.Offers.MutationChance2x==nil,"actual shipped nil config and Studio QA cannot expose a paid offer")
 check(profile.MoneyBenefit and profile.MoneyBenefit.Status=="Disabled"and profile.MoneyBenefit.Multiplier==1,"actual disabled economy benefit remains ordinary base")
end
check(latest(R.SubState,player(7))==nil and player(7):GetAttribute("TT_SubmarinePhase")==nil,"seventh player cannot obtain vehicle or own plot")
check(latest(R.PassState,player(7))==nil,"seventh unauthenticated owner never receives pass DTO")
local readsBefore=boot.Counts()
for _=1,12 do boot.Step(.05)end
check(boot.Counts()==readsBefore,"six routine docked snapshot steps build no full private inventory DTO")
-- MarketplaceService is deliberately not present in this bootstrap fixture:
-- default nil/QA can never make a native lookup/prompt, but all actual
-- request/remotes and same-admission server checks are exercised.
local function passRequest(p,serial,extra)
 local a=latest(R.AquariumOwnerState,p);local req={Key="DoubleMoney",Generation=a.Generation,PlotId=a.PlotId,Serial=serial}
 for k,v in pairs(extra or {})do req[k]=v end
 R.PassPromptRequest.OnServerEvent:Fire(p,req)
end
local firstP=player(1);local peer=player(2);local firstProfile=latest(R.AquariumOwnerState,firstP)
local beforePass=#(R.PassPromptResult.Messages[firstP]or{})
passRequest(firstP,1,{Price=1});check(#(R.PassPromptResult.Messages[firstP]or{})==beforePass,"client may not send a price or arbitrary pass ID")
passRequest(firstP,1,{PlotId=latest(R.AquariumOwnerState,peer).PlotId});check(#(R.PassPromptResult.Messages[firstP]or{})==beforePass,"wrong plot admission rejected")
passRequest(firstP,1,{Key="MutationChance2x"});check(#(R.PassPromptResult.Messages[firstP]or{})==beforePass,"dormant paid random chance never enters prompt path")
passRequest(firstP,1);local denied=latest(R.PassPromptResult,firstP);check(denied and denied.Accepted==false and denied.PassId==nil and denied.Serial==1 and denied.WorldSessionId==latest(R.PassState,firstP).WorldSessionId,"actual exact optional pass request denied under disabled config")
local replied=#R.PassPromptResult.Messages[firstP];passRequest(firstP,1);check(#R.PassPromptResult.Messages[firstP]==replied,"same serial cannot replay prompt authorization")
R.PassPromptRequest.OnServerEvent:Fire(player(7),{Key="DoubleMoney",Generation=firstProfile.Generation,PlotId=firstProfile.PlotId,Serial=1});check(latest(R.PassPromptResult,player(7))==nil,"unauthenticated claimant never receives permit")
R.AquariumPlotsRequest.OnServerEvent:Fire(firstP);check(latest(R.PassState,firstP).Offers.DoubleMoney.Status=="Disabled","explicit existing private read resends pass state without real platform")

-- Actual Builder markers for all categories and all six owner plots. No
-- imported avatar is claimed in QA. Strict mode fails even if a stale
-- marker readiness bit is set with no actual genuine mounted NPC.
local a1=latest(R.AquariumOwnerState,player(1));local uid1=latest(R.SubState,player(1)).OwnerUserId
for _,id in ipairs(MerchantCatalog.Ids)do
 if id~="AquariumContractor"then
  local marker=Context.MerchantMarker(actualWorld,id,uid1,a1.PlotId,a1.Generation)
  check(marker~=nil and marker.Anchored and not marker.CanCollide,"actual shared vendor talk marker "..id)
  check(Context.Resolve(actualWorld,W,marker.Position,uid1,a1.PlotId,a1.Generation).NearMerchantId==id,"exact nearest vendor "..id)
  check(Context.Resolve(actualWorld,W,marker.Position+Vector3.new(12.05,0,0),uid1,a1.PlotId,a1.Generation).NearMerchantId~=id,"12-stud bound "..id)
  check(Context.Resolve(actualWorld,W,marker.Position,uid1,a1.PlotId,a1.Generation,true).NearMerchantUnavailableId==id,"strict unmounted R15 vendor unavailable "..id)
  marker:SetAttribute("MerchantVisualReady",true)
  check(Context.Resolve(actualWorld,W,marker.Position,uid1,a1.PlotId,a1.Generation,true).NearMerchantId==nil,"stale readiness bit alone cannot open no-avatar vendor "..id)
  marker:SetAttribute("MerchantVisualReady",nil)
 end
end
for i=1,6 do
 local playerI=player(i);local profile=latest(R.AquariumOwnerState,playerI);local state=latest(R.SubState,playerI)
 local m=Context.MerchantMarker(actualWorld,"AquariumContractor",state.OwnerUserId,profile.PlotId,profile.Generation)
 check(m~=nil and m.Anchored and not m.CanCollide,"actual own contractor "..profile.PlotId)
 local c=Context.Resolve(actualWorld,W,m.Position,state.OwnerUserId,profile.PlotId,profile.Generation)
 check(c.NearMerchantId=="AquariumContractor"and c.OwnPlot,"exact own plot contractor "..profile.PlotId)
 check(Context.MerchantMarker(actualWorld,"AquariumContractor",state.OwnerUserId+100,profile.PlotId,profile.Generation)==nil,"other owner cannot use contractor")
 check(Context.MerchantMarker(actualWorld,"AquariumContractor",state.OwnerUserId,profile.PlotId,profile.Generation+1)==nil,"other epoch cannot use contractor")
end

local p=player(1);local q=player(2);local s=latest(R.SubState,p)
local req=0
local function action(a,value)
 req+=1;local state=latest(R.SubState,p)
 R.SubAction.OnServerEvent:Fire(p,{Generation=state.Generation,RequestId=req,Action=a,Value=value})
 return latest(R.SubResult,p)
end
check(not action("Board").Ok,"actual server rejects boarding away from marker")
-- Simulation of the user's normal walk to actual shared boarding marker.
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position
boot.Step(.1)
check(action("Board").Ok and p.Boarded==true,"actual remote enters own authoritative vehicle only")
passRequest(p,2);local atSea=latest(R.PassPromptResult,p);check(atSea and atSea.Accepted==false and atSea.Serial==2 and atSea.Reason=="HarborRequired","actual flight cannot request native paid prompt")
s=latest(R.SubState,p)
local activeModel=spatialAdapter.Models[s.OwnerUserId].Model
check(activeModel:GetAttribute("TT_V12SearchLightBright")==true,"actual accepted default bright lamp has public cosmetic state")
check(action("SearchLight",false).Ok and activeModel:GetAttribute("TT_V12SearchLightBright")==false,"actual authorized dim mode replicates only visible boolean")
check(action("SearchLight",true).Ok and activeModel:GetAttribute("TT_V12SearchLightBright")==true,"actual bright mode restored")

local otherStart=latest(R.SubState,q).Position
R.SubInput.OnServerEvent:Fire(q,{Generation=s.Generation,InputEpoch=s.InputEpoch,Sequence=1,Surge=1,OwnerUserId=s.OwnerUserId})
R.SubAction.OnServerEvent:Fire(p,{Generation=s.Generation,RequestId=99,Action="CaptureMode",Value=true})
check(latest(R.SubState,p).Phase=="Flight","raw capture client cannot force mode")
for i=1,45 do
 s=latest(R.SubState,p)
 R.SubInput.OnServerEvent:Fire(p,{Generation=s.Generation,InputEpoch=s.InputEpoch,Sequence=i,Surge=.65})
 boot.Step(.05)
end
check((latest(R.SubState,p).Position-s.DockPosition).Magnitude>10,"actual coupled flight remote moves own root")
check((latest(R.SubState,q).Position-otherStart).Magnitude<.001,"other player's docked root unchanged")
local final=latest(R.SubState,p)
check(final.DriveActivity>.6 and final.DriveSurge>.6,"actual accepted translation lease drives visual telemetry")
R.SubRelease.OnServerEvent:Fire(p,final.Generation,final.InputEpoch)
boot.Step(.2);check(latest(R.SubState,p).DriveActivity==0,"release neutral telemetry through actual remote")
local cap=latest(R.SubCaptureState,p)
check(cap and cap.SessionId and cap.FrameId=="GUPPY-01","actual targeted creature/capture session connected")
R.SubCaptureRequest.OnServerEvent:Fire(q,{SessionId=cap.SessionId,Sequence=1,Action="Sonar"})
check(not latest(R.SubCaptureResult,q).Accepted,"other owner cannot reuse active capture session")
R.SubCaptureRequest.OnServerEvent:Fire(p,{SessionId=cap.SessionId,Sequence=1,Action="Sonar"})
check(latest(R.SubCaptureResult,p).Accepted,"accepted actual sonar request invokes trusted service")
boot.Step(.5)
check(latest(R.ResearchState,p)~=nil and latest(R.WorldEventState,q)~=nil,"canonical research/event streams from actual central tick")
local scanView=latest(R.SubCaptureState,p)
check(scanView.SonarAt and math.abs(scanView.SonarReadyAt-scanView.SonarAt-5)<1e-5 and #scanView.Sonar<=8,"actual accepted scan has five-second cooldown and bounded contacts")
for _,echo in ipairs(scanView.Sonar)do
 check(echo.ReturnAt>=scanView.SonarAt and echo.ReturnAt<=scanView.SonarAt+.95001 and math.abs(echo.ExpiresAt-scanView.SonarAt-6)<1e-5
  and echo.Position==nil and echo.TargetId==nil and echo.SpeciesId==nil,"actual coarse timed sonar DTO, no exact hidden entity position")
end
-- Repeated bounded manual-axis command packets are diagnostic input only;
-- no pose writes or seeded fish/rewards.
local testSequence,testEpoch=0,nil
local function drive(axes,dt)
 local state=latest(R.SubState,p)
 if state.InputEpoch~=testEpoch then testEpoch=state.InputEpoch;testSequence=0 end
 testSequence+=1
 local packet={Generation=state.Generation,InputEpoch=state.InputEpoch,Sequence=testSequence}
 for k,v in pairs(axes or {})do packet[k]=v end
 R.SubInput.OnServerEvent:Fire(p,packet);boot.Step(dt or .10)
end
local function toward(goal,scale)
 local state=latest(R.SubState,p);local localError=state.Pose:VectorToObjectSpace(goal-state.Position)
 local localVelocity=state.Pose:VectorToObjectSpace(state.Velocity)
 local correction=localError*.11-localVelocity*.035
 local max=scale or 1
 drive({Surge=math.clamp(-correction.Z,-max,max),Strafe=math.clamp(correction.X,-max,max),Heave=math.clamp(correction.Y,-max,max)},.10)
end
local targetId,target
local function selected()
 local view=latest(R.SubCaptureState,p)
 for _,e in ipairs(view.Creatures or {})do if e.Id==targetId then return e end end
end
local function closestFish(state)
 local view=latest(R.SubCaptureState,p);local best,bestDistance=nil,math.huge
 for _,e in ipairs(view.Creatures or {})do
  if e.SpeciesId=="PEBBLEFIN"and not e.Claimed then
   local compatible=false
   for tankId in pairs(latest(R.AquariumOwnerState,p).Aquarium.Tanks)do if AqCatalog.Compatible(e.SpeciesId,e.SizeClass,tankId)then compatible=true end end
   local distance=(e.Position-state.Position).Magnitude
   if compatible and distance<bestDistance then best,bestDistance=e,distance end
  end
 end
 return best
end
local capSeq=1
local function captureRequest(name,extra)
 local view=latest(R.SubCaptureState,p);capSeq+=1
 local q={SessionId=view.SessionId,Sequence=capSeq,Action=name}
 for k,v in pairs(extra or {})do q[k]=v end
 R.SubCaptureRequest.OnServerEvent:Fire(p,q);return latest(R.SubCaptureResult,p)
end
local verifiedSkillBoundary=false
local function finishRealChallenge()
 -- Existing precise deployment alone reserves a living specimen. Advance
 -- only normal bounded manual controls until the server starts the skill.
 for i=1,22 do
  local v=latest(R.SubCaptureState,p)
  if v.Phase=="CHALLENGE"then break end
  -- Grab ack and the 10Hz capture projection arrive on different
  -- remotes. A pre-ack AIM projection is not a failed accepted deployment.
  if v.Phase~="DEPLOY"and not (i<=2 and v.Phase=="AIM")then return false,v.Reason or v.Phase end
  drive({Brake=1},.10)
 end
 local v=latest(R.SubCaptureState,p)
 if v.Phase~="CHALLENGE"then return false,v.Reason or v.Phase end
 if not verifiedSkillBoundary then
  local prior=latest(R.AquariumOwnerState,p)
  local c=assert(v.Challenge)
  check(prior.PodCount==0 and c.Progress01<1 and not v.Saving,"actual deploy reserves only; no specimen or receipt before skill")
  check(not captureRequest("ChallengeHold",{ChallengeId=c.Id.."wrong",Held=true}).Accepted,"actual stale challenge id denied")
  check(not captureRequest("ChallengeHold",{ChallengeId=c.Id,Held=true,Progress01=1}).Accepted,"actual forged client progress denied")
  check(not captureRequest("Sonar",{}).Accepted,"actual capture phase cannot issue new sonar")
  local ability=action("UseAbility");check(ability and not ability.Ok and ability.Reason=="CaptureChallengeActive","actual separate vehicle remote cannot bypass authoritative skill")
  check(latest(R.SubState,p).ActiveAbility==nil and latest(R.SubState,p).Phase=="Capture","no ability/phase mutation on denial")
  R.SubCaptureRequest.OnServerEvent:Fire(q,{SessionId=v.SessionId,Sequence=55,Action="ChallengeHold",ChallengeId=c.Id,Held=true})
  check(not latest(R.SubCaptureResult,q).Accepted and latest(R.AquariumOwnerState,q).PodCount==0,"other admitted owner cannot drive or earn from skill")
  verifiedSkillBoundary=true
 end
 local ok,why=CompleteChallenge(function()return latest(R.SubCaptureState,p)end,function(name,extra)local ack=captureRequest(name,extra);return ack and ack.Accepted,ack and ack.Reason end,function(dt)drive({Brake=1},dt)end)
 if ok then check(latest(R.SubCaptureState,p).Phase=="RETRIEVING"and not latest(R.SubCaptureState,p).Challenge,"actual accepted skill win begins separate physical retrieval, no gauge during retrieval")end
 return ok,why
end
local readyFish=false
for i=1,450 do
 local state=latest(R.SubState,p)
 target=targetId and selected()or closestFish(state)
 if target then
  targetId=target.Id
  local localAim=state.Pose:PointToObjectSpace(target.Position)
  if CaptureRules.ValidateAim("GUPPY-01",localAim)and state.Velocity.Magnitude<3 then readyFish=true;break end
  toward(target.Position-state.Pose.LookVector*10.75+Vector3.new(0,1.25,0),.75)
 else toward(W.GetZone("SunlitShelf").Center,.75)end
end
check(readyFish and targetId~=nil,"actual registry passive fish reached with only bounded flight controls")
-- Real starter recipe at the actual submerged shelf, no client location,
-- spawn/grant/spend or peer ownership. Exact true actor position at request.
local lureOwner=latest(R.AquariumOwnerState,p)
local lureState=latest(R.SubState,p);local recipeView=latest(R.SubCaptureState,p)
check(recipeView.LureRecipes and recipeView.LureRecipes.PEBBLEFIN==true and not recipeView.LureRecipes.DARTFIN and not recipeView.LureRecipes.MIREMAW,"actual durable starter-only ordinary recipe projection")
check(not captureRequest("DeployLure",{SpeciesId="DARTFIN"}).Accepted,"actual undiscovered/banked species recipe locked")
check(not captureRequest("DeployLure",{SpeciesId="PEBBLEFIN",Position=Vector3.new(0,-1,0)}).Accepted,"actual no client lure placement")
local placement=spatialAdapter.Models[lureState.OwnerUserId].Root.CFrame.Position
check(captureRequest("DeployLure",{SpeciesId="PEBBLEFIN"}).Accepted,"actual explicit starter bait placed at genuine submerged shelf")
boot.Step(.10)
local lureView=latest(R.SubCaptureState,p);local lure=assert(lureView.Lure)
check(lure.SpeciesId=="PEBBLEFIN"and (lure.Position-placement).Magnitude<.0001 and lure.OwnerUserId==lureState.OwnerUserId and lure.VehicleId==lureState.VehicleId
 and lure.ExpeditionId==lureState.ExpeditionId and lure.Generation==lureState.Generation and math.abs(lure.EndsAt-lure.StartedAt-12)<1e-5
 and math.abs(lureView.LureReadyAt-lure.StartedAt-45)<1e-5,"actual own-lure exact fixed position, twelve-second duration and forty-five cooldown")
check(not captureRequest("DeployLure",{SpeciesId="PEBBLEFIN"}).Accepted,"actual repeated placement cooldown bound")
R.SubCaptureRequest.OnServerEvent:Fire(q,{Action="DeployLure",SessionId=lureState.ExpeditionId,Sequence=54,SpeciesId="PEBBLEFIN"})
check(not latest(R.SubCaptureResult,q).Accepted and latest(R.AquariumOwnerState,q).PodCount==0,"other owner cannot use lure session")
local lureAfter=latest(R.AquariumOwnerState,p);check(lureAfter.Coins==lureOwner.Coins and lureAfter.PodCount==lureOwner.PodCount,"actual bait placement no economy write/virtual specimen")
check(captureRequest("Enter",{TargetId=targetId}).Accepted,"actual server capture enter in range")
boot.Step(.1)
check(latest(R.SubCaptureState,p).Lure==nil,"actual capture phase removes ordinary attraction point, cooldown retained")
local secured=false
local firstUid=latest(R.SubState,p).OwnerUserId
boot.LoseCaptureResponse(firstUid)
for attempt=1,5 do
 local aimed=false
 for i=1,100 do
  local state=latest(R.SubState,p);local e=selected()
  if e then
   local localAim=state.Pose:PointToObjectSpace(e.Position)
   if CaptureRules.ValidateAim("GUPPY-01",localAim)and state.Velocity.Magnitude<3 then
    local ack=captureRequest("Aim",{Aim=localAim})
    if ack.Accepted then
     check(captureRequest("Grab",{Aim=localAim}).Accepted,"actual accepted precise capture attempt")
     aimed=true;break
    end
   end
   toward(e.Position-state.Pose.LookVector*10.75+Vector3.new(0,1.25,0),.30)
  else drive({},.10)end
 end
 check(aimed,"actual precise aim and grab request")
 local won,why=finishRealChallenge()
 if won then for _=1,24 do drive({Brake=1},.10)end else
  for _=1,20 do drive({Brake=1},.10)end
  local view=latest(R.SubCaptureState,p)
  if view.Phase=="IDLE" then
   local fish=closestFish(latest(R.SubState,p));if fish then targetId=fish.Id;captureRequest("Enter",{TargetId=targetId});boot.Step(.10)end
  end
 end
 local owner=latest(R.AquariumOwnerState,p)
 if boot.IsOutage(firstUid)then secured=true;break end
end
check(verifiedSkillBoundary and secured,"actual server skill win and separate retrieval committed but reply deliberately lost")
check(latest(R.AquariumOwnerState,p).PodCount==0,"unconfirmed local owner does not invent durable catch")
local captured=boot.Durable(firstUid).Data
local specimenId,specimen
for id,v in pairs(captured.Specimens)do if v.Location=="Pod"then specimenId=id;specimen=v;break end end
check(specimen and specimen.SpeciesId=="PEBBLEFIN","durable actual registry specimen in sealed pod")
local arrived=false
for i=1,600 do
 local state=latest(R.SubState,p)
 if state.CanDock then arrived=true;break end
 toward(state.DockPosition,.70)
end
check(arrived,"actual own berth position + slow speed attained via continuous manual axes")
check(action("Dock").Ok,"accepted real dock request")
for i=1,100 do boot.Step(.10);if latest(R.SubState,p).Phase=="Docked"then break end end
check(latest(R.SubState,p).Phase=="Docked"and latest(R.SubState,p).DockBusy,"real aligned ordinary dock awaits ambiguous retrieved receipt")
check(boot.Durable(firstUid).Data.Specimens[specimenId].Location=="Pod","normal dock cannot finalize voyage while accepted immutable capture receipt pending")
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position
check(not action("Board").Ok,"normal pending capture/dock blocks next Board")
boot.SetOutage(firstUid,false)
for i=1,100 do boot.Step(.10);if latest(R.SubState,p).Phase=="Docked"and not latest(R.SubState,p).DockBusy then break end end
check(latest(R.SubState,p).Phase=="Docked"and not latest(R.SubState,p).DockBusy and latest(R.AquariumOwnerState,p).PodCount==0,"exact receipt reconciles then one normal durable unload")
local owner=latest(R.AquariumOwnerState,p)
check(owner.Specimens[specimenId].Location=="Stored","same durable specimen ID survives return")
local delivery=latest(R.AquariumUnloadResult,p);local acceptedDock=latest(R.SubState,p)
check(delivery and delivery.WorldSessionId==acceptedDock.WorldSessionId and delivery.OwnerUserId==firstUid and delivery.VehicleId==acceptedDock.VehicleId and delivery.VehicleGeneration==acceptedDock.Generation and delivery.PlotId==owner.PlotId and delivery.PlotGeneration==owner.Generation and delivery.ExpeditionId==acceptedDock.ExpeditionId and delivery.ReturnReason=="Return","actual normal returned receipt exact owner/world/vehicle/plot/trip delivery scope")
check(delivery.Count==1 and delivery.FishCount==specimen.Count and delivery.MassKg==specimen.MassGrams/1000 and delivery.UnloadedIds[1]==specimenId and delivery.Revision<=owner.Revision and not delivery.Empty,"actual return summary uses distinct specimen count/fish count/mass with confirmed durable revision")
check(latest(R.AquariumUnloadResult,q)==nil,"no other owner receives private catch delivery")

local plot=actualWorld.Plots:FindFirstChild(owner.PlotId)
local tankId=nil;for id in pairs(owner.Aquarium.Tanks)do if AqCatalog.Compatible(specimen.SpeciesId,specimen.SizeClass,id)then tankId=id;break end end
check(tankId~=nil,"actual compatible own tank available")
local function ownerAction(name,payload)
 local prof=latest(R.AquariumOwnerState,p);local seq=prof.NextSequence
 R.AquariumAction.OnServerEvent:Fire(p,{Generation=prof.Generation,Sequence=seq,RequestId="boot-owner-"..seq,Action=name,Payload=payload or {}})
 local ack=latest(R.AquariumOwnerResult,p);boot.Step(1)
 return ack
end
check(not ownerAction("Exhibit",{SpecimenId=specimenId,TankId=tankId}).Ok,"cannot exhibit remotely from boarding point")
p.AvatarRoot.Position=plot:FindFirstChild(tankId,true).Interact.Position
local ownMessages=#R.AquariumOwnerState.Messages[p]
local ownResults=#R.AquariumOwnerResult.Messages[p]
local exhibitAck=ownerAction("Exhibit",{SpecimenId=specimenId,TankId=tankId})
check(exhibitAck.Ok and exhibitAck.State and #R.AquariumOwnerResult.Messages[p]==ownResults+1,"actual owner physical tank exhibit returns one full accepted private state")
check(#R.AquariumOwnerState.Messages[p]==ownMessages,"successful exhibit does not duplicate full owner state on second remote")
local current=latest(R.AquariumOwnerState,p)
local privateMessages=#R.AquariumOwnerState.Messages[p];local publicMessages=#R.AquariumPlotsState.Messages[q]
local builds0,cosmetics0,plots0=boot.Counts()
-- Measure the exact synchronous owner command, not unrelated periodic
-- recovery retries of the deliberately missing QA art fixtures.
local pseq=current.NextSequence
R.AquariumAction.OnServerEvent:Fire(p,{Generation=current.Generation,Sequence=pseq,RequestId="audit-private-"..pseq,Action="UpdatePreferences",Payload={Key="AutoStabilise",Value=false}})
local pref=latest(R.AquariumOwnerResult,p)
check(pref.Ok and pref.State.Preferences.AutoStabilise==false,"explicit private preference confirmed")
local builds1,cosmetics1,plots1=boot.Counts()
check(#R.AquariumOwnerState.Messages[p]==privateMessages and #R.AquariumPlotsState.Messages[q]==publicMessages and cosmetics1==cosmetics0 and plots1==plots0,"private-only change does not duplicate owner, repaint public plots or rebind unchanged cargo/modules: owner "..#R.AquariumOwnerState.Messages[p].."/"..privateMessages.." public "..#R.AquariumPlotsState.Messages[q].."/"..publicMessages.." cosmetics "..cosmetics1.."/"..cosmetics0.." plots "..plots1.."/"..plots0)
boot.Step(1)
local replayCommand={Generation=pref.Generation,Sequence=pref.Sequence,RequestId=pref.RequestId,Action="UpdatePreferences",Payload={Key="AutoStabilise",Value=false}}
R.AquariumAction.OnServerEvent:Fire(p,replayCommand)
local replay=latest(R.AquariumOwnerResult,p);check(replay.Ok and replay.Replayed and replay.Revision==pref.Revision and #R.AquariumOwnerState.Messages[p]==privateMessages,"matching replay gives only one exact accepted result state")
boot.Step(1)
check(plot:FindFirstChild(tankId,true):GetAttribute("SpecimenSpeciesId")=="PEBBLEFIN","actual durable specimen DTO updates actual tank model")
local firstLoop=boot.Metrics:Snapshot().FirstLoop.Reached
check(firstLoop[1]==6 and firstLoop[2]==1 and firstLoop[3]==1 and firstLoop[4]==1 and firstLoop[5]==1,"one genuine completed first-loop receipt chain out of six actual admitted owners, no inferred peer stages: "..table.concat(firstLoop,","))
for _=1,180 do boot.Step(1)end
p.AvatarRoot.Position=plot.Markers.Register.Position
local beforeCoins=latest(R.AquariumOwnerState,p).Coins
local collectedAck=ownerAction("CollectIncome");check(collectedAck.Ok,"actual own register collection")
check(collectedAck.Result.MoneyMultiplier==1 and collectedAck.Result.CoinsAwarded==collectedAck.Result.BaseCoinsAwarded,"actual disabled pass applies no bonus to normal register cashout")
check(latest(R.AquariumOwnerState,p).Coins>beforeCoins,"actual forecast-driven earned coins")
-- Claim only actual earned first-catch/exhibit/return achievements.
for _,quest in ipairs(latest(R.AquariumOwnerState,p).Quests.Achievements)do
	if not quest.Claimed and quest.Progress>=quest.Goal and quest.Coins>0 then
		check(ownerAction("ClaimQuest",{Kind="Achievements",QuestId=quest.Id,PeriodKey=quest.PeriodKey}).Ok,"actual earned achievement claim "..quest.Id)
	end
end
-- Exact NPC interactions and merchant category authority. This tests the
-- actual Bootstrap remote, not a local owner UI or fabricated profile flag.
local modulePayload={FrameId="GUPPY-01",ModuleId="DriveFin"}
local currentGeneration=latest(R.AquariumOwnerState,p).Generation
local utility=actualWorld.Merchants.UtilityDealer.Interact
local function openMerchant(id)
 R.MerchantOpen.OnServerEvent:Fire(p,{MerchantId=id,Generation=currentGeneration})
 local ack=latest(R.MerchantState,p);boot.Step(1);return ack
end
p.AvatarRoot.Position=plot.Markers.Entrance.Position
check(not ownerAction("BuyModule",modulePayload).Ok,"old harbor/garage shortcut cannot buy")
local deniedOpen=openMerchant("UtilityDealer")
check(deniedOpen and deniedOpen.Accepted==false,"remote merchant open fails physical proximity")
p.AvatarRoot.Position=utility.Position+Vector3.new(2,0,0)
local initialMessages=#(R.MerchantState.Messages[p]or {})
local peerMessages=#(R.MerchantState.Messages[q]or {})
R.MerchantOpen.OnServerEvent:Fire(p,{MerchantId="UtilityDealer",Generation=currentGeneration+1})
R.MerchantOpen.OnServerEvent:Fire(p,{MerchantId="FakeNPC",Generation=currentGeneration})
R.MerchantOpen.OnServerEvent:Fire(p,{MerchantId="UtilityDealer",Generation=currentGeneration,OwnerUserId=latest(R.SubState,q).OwnerUserId})
check(#(R.MerchantState.Messages[p]or {})==initialMessages,"invalid generation/id/extra identity payload cannot acquire merchant or emit fake result")
check(#(R.MerchantState.Messages[q]or {})==peerMessages,"owner request cannot send private merchant state to peer")
check(not ownerAction("BuyModule",modulePayload).Ok,"mere proximity is not explicit vendor open")
boot.SetMerchantObstruction(true)
local blockedOpen=openMerchant("UtilityDealer")
check(blockedOpen and blockedOpen.Accepted==false,"actual server world collision blocks merchant interaction")
boot.SetMerchantObstruction(false)
local wrongCategory=openMerchant("GearDealer")
check(wrongCategory and wrongCategory.Accepted==false,"near utility NPC cannot open gear merchant")
local opened=openMerchant("UtilityDealer")
check(opened and opened.Accepted==true and opened.ActiveMerchantId=="UtilityDealer"and opened.OwnerUserId==firstUid
 and opened.Generation==currentGeneration and opened.PlotId==latest(R.AquariumOwnerState,p).PlotId,
 "actual explicit UtilityDealer interaction grants exact admitted owner plot lease")
check(not ownerAction("BuyWeapon",{WeaponId="BubbleRepeater"}).Ok,"utility lease cannot purchase another category")
-- Even a real current correctly opened GearDealer cannot buy/swap/remove
-- fixed included gear. This goes through actual authenticated owner remote,
-- same profile sequence and server lease, not a local API assertion.
p.AvatarRoot.Position=actualWorld.Merchants.GearDealer.Interact.Position
local fixedOpen=openMerchant("GearDealer")
check(fixedOpen and fixedOpen.Accepted==true and fixedOpen.ActiveMerchantId=="GearDealer","actual fixed gear upgrade-only merchant lease")
local fixedBefore=latest(R.AquariumOwnerState,p);local fixedLoad=fixedBefore.Gear.Loadouts["GUPPY-01"]
for _,row in ipairs({{"BuyWeapon",{WeaponId="BubbleRepeater"}},{"EquipWeapon",{FrameId="GUPPY-01",Slot=2,ItemId=fixedLoad.Slot1}},{"RemoveWeapon",{FrameId="GUPPY-01",Slot=1}}})do
 local retired=ownerAction(row[1],row[2]);check(not retired.Ok and retired.Reason=="FixedLoadout","actual retired fixed gear remote denied:"..row[1])
end
local fixedAfter=latest(R.AquariumOwnerState,p);check(fixedAfter.Coins==fixedBefore.Coins and fixedAfter.NextSequence==fixedBefore.NextSequence and fixedAfter.Gear.Loadouts["GUPPY-01"].Slot1==fixedLoad.Slot1 and fixedAfter.Gear.Loadouts["GUPPY-01"].Slot2==fixedLoad.Slot2,"actual retired requests cannot spend, advance sequence or move fixed item IDs")
p.AvatarRoot.Position=utility.Position
local utilityAgain=openMerchant("UtilityDealer");check(utilityAgain and utilityAgain.Accepted==true,"actual utility merchant resumes independent legitimate upgrade")
local upgraded=ownerAction("BuyModule",modulePayload)
check(upgraded.Ok,"actual earned-coins utility purchase through explicit nearby NPC "..tostring(upgraded.Reason))
p.AvatarRoot.Position=plot.Markers.Entrance.Position
check(not ownerAction("RemoveModule",modulePayload).Ok,"leaving vendor revokes transaction immediately")
check(latest(R.MerchantState,p).ActiveMerchantId==nil,"actual private merchant state revokes on departure")
p.AvatarRoot.Position=utility.Position
check(not ownerAction("RemoveModule",modulePayload).Ok,"returning near vendor does not reopen interaction")
check(latest(R.AquariumOwnerState,p).OwnedFrames["GUPPY-01"].Modules.DriveFin==1,"actual persisted utility install")
check(spatialAdapter.Models[latest(R.SubState,p).OwnerUserId].Model:GetAttribute("TT_V12UtilityDriveFin")==1,"actual durable upgrade reflected in authoritative model attr")
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position
boot.Step(.10)
check(action("Board").Ok and latest(R.SubState,p).Phase=="Flight","actual upgraded player starts second launch")
local afloat=openMerchant("UtilityDealer")
check(afloat and afloat.Accepted==false and afloat.ActiveMerchantId==nil,"merchant interaction unavailable during actual flight")
check(not ownerAction("RemoveModule",modulePayload).Ok,"merchant mutation cannot bypass dock after actual launch")

print("Actual first loop: captured",specimen.SpeciesId,"-> returned/unloaded -> tank",tankId,"-> earned coins -> DriveFin -> second launch at",boot.Now())
-- New explicit user hull-death cargo escrow: acquire another genuine
-- specimen in a distinct expedition, crash through actual trusted NPC
-- damage callback (never a client test remote), wait exact safe dock,
-- reconnect with pending choice, then explicitly recover at quoted Coins.
local bankedId=specimenId
local banked=latest(R.AquariumOwnerState,p)
local oldTrip=latest(R.SubState,p).ExpeditionId
targetId=nil;capSeq=0;testEpoch=nil
local function nextRealCatch()
 targetId=nil;capSeq=0;testEpoch=nil
 local found=false
 for _=1,500 do
  local state=latest(R.SubState,p);target=targetId and selected()or closestFish(state)
  if target then
   targetId=target.Id
   local localAim=state.Pose:PointToObjectSpace(target.Position)
   if CaptureRules.ValidateAim("GUPPY-01",localAim)and state.Velocity.Magnitude<3 then found=true;break end
   toward(target.Position-state.Pose.LookVector*10.75+Vector3.new(0,1.25,0),.75)
  else toward(W.GetZone("SunlitShelf").Center,.75)end
 end
 check(found,"next real registry fish reached")
 check(captureRequest("Enter",{TargetId=targetId}).Accepted,"next exact voyage enter capture")
 boot.Step(.1)
 for _=1,100 do
  local state=latest(R.SubState,p);local e=selected()
  if e then
   local aim=state.Pose:PointToObjectSpace(e.Position)
   if CaptureRules.ValidateAim("GUPPY-01",aim)and state.Velocity.Magnitude<3 and captureRequest("Aim",{Aim=aim}).Accepted then
    check(captureRequest("Grab",{Aim=aim}).Accepted,"next exact voluntary grab")
    local won=finishRealChallenge()
    if won then for _=1,30 do drive({Brake=1},.10)end end
    if latest(R.AquariumOwnerState,p).PodCount>=1 then
     for id,v in pairs(latest(R.AquariumOwnerState,p).Specimens)do if v.Location=="Pod"then return id,v end end
    end
   end
   toward(e.Position-state.Pose.LookVector*10.75+Vector3.new(0,1.25,0),.30)
  else drive({},.10)end
 end
 error("Next actual catch did not close in bounded test")
end
local crashSpec,crashFish=nextRealCatch()
check(crashFish.ExpeditionId==oldTrip and crashSpec~=bankedId,"current voyage receipt tagged exact and prior banked independent")
local current=latest(R.SubState,p)
local coinBefore=latest(R.AquariumOwnerState,p).Coins
local function damageTarget(state)
 local choices=boot.Encounter:Search(state.OwnerUserId,state.Position,state.WaterType,200,64,false)
 for _,e in ipairs(choices)do if not CreatureCatalog.Get(e.SpeciesId).Passive and not e.PrivateOwner then return e end end
 return assert(choices[1],"actual registered same-water fixture damage source")
end
local source=damageTarget(current)
check(not boot.Damage(current.OwnerUserId,current.Generation,1,"Creature:Sweep",source.Id,"foreign-trip")and boot.Motion:GetState(current.OwnerUserId).Hull==current.Hull,"trusted damage hook rejects stale trip")
check(not boot.EncounterOptions.Hold(current.OwnerUserId,current.Generation,boot.Now()+4,"missing-target",current.ExpeditionId,"fake-hold","Clamp"),"no hold for absent private boss")
-- Fault-injection of trusted creature damage via actual admitted vehicle
-- and registry source. Full real warning/contact/hold path has separate
-- CreatureRules+Encounter+Vehicle integration fixture.
check(boot.Damage(current.OwnerUserId,current.Generation,100,"Creature:TailSweep",source.Id,current.ExpeditionId)==true,"accepted genuine damage hook leaves living vehicle eligible")
check(boot.Damage(current.OwnerUserId,current.Generation,100,"Creature:MudBurst",source.Id,current.ExpeditionId)==false,"accepted fatal damage cannot latch a crashed vehicle")
local crashing=latest(R.SubState,p)
check(crashing.Phase=="Crash"and crashing.Hull==0 and crashing.CrashEndsAt>boot.Now(),"actual accepted hull death initiates timed visibly sinking state")
R.SubInput.OnServerEvent:Fire(p,{Generation=crashing.Generation,InputEpoch=crashing.InputEpoch,Sequence=100,Surge=1})
for _=1,5 do boot.Step(.10)end
local recovery=latest(R.AquariumOwnerState,p).CrashRecovery
check(recovery and recovery.ExpeditionId==oldTrip and recovery.Count==crashFish.Count and recovery.Cost==math.max(1,math.ceil(coinBefore/10)),"same durable exact current-voyage escrow and 10% server quote")
check(latest(R.SubState,p).Phase=="Crash"and latest(R.SubState,p).DriveActivity==0,"actual controls stay disabled while sink is visible")
local beforeChoice=latest(R.AquariumOwnerState,p)
check(beforeChoice.Coins==coinBefore and beforeChoice.Specimens[bankedId].Location=="Exhibited"and beforeChoice.Specimens[crashSpec].Location=="CrashEscrow","no automatic spend or earlier banked fish loss")
-- A real owner action cannot debit/earn during the staged death or
-- resolve before actual dock; quote remains the server's confirmed price.
local daily=beforeChoice.DailyRewards
local function crashOwnerAttempt(name,payload,id)
 local prof=latest(R.AquariumOwnerState,p)
 R.AquariumAction.OnServerEvent:Fire(p,{Generation=prof.Generation,Sequence=prof.NextSequence,RequestId=id,Action=name,Payload=payload})
 return latest(R.AquariumOwnerResult,p)
end
if daily and daily.CanClaim then check(not crashOwnerAttempt("ClaimDailyReward",{DayKey=daily.DayKey,TrackIndex=daily.NextIndex},"death-daily").Ok,"postdeath daily/reward mutation cannot alter crash quote")end
check(not crashOwnerAttempt("ResolveCrash",{EscrowId=recovery.EscrowId,Choice="Recover"},"death-early-recover").Ok,"cannot buy back mid-sink; actual dock required")
check(latest(R.AquariumOwnerState,p).Coins==coinBefore,"postdeath blocked commands leave exact wallet unchanged")
-- Disconnect DURING staged actual sink, before ordinary docking can occur.
local previousP=p;local previousGen=latest(R.SubState,p).Generation
boot.Players.PlayerRemoving:Fire(p);rawset(p,"_parent",nil)
local newP=tree("Player","CrashRejoin");newP.UserId=previousP.UserId;rawset(newP,"_parent",boot.Players)
newP.Character=previousP.Character;newP.AvatarRoot=previousP.AvatarRoot;newP.CharacterAdded=signal()
boot.Players.Players[1]=newP;p=newP
boot.Step(1.2)
local restoredProfile=latest(R.AquariumOwnerState,p);local restoredState=latest(R.SubState,p)
check(restoredState.Generation~=previousGen and restoredState.DockBusy and restoredState.CrashRecoveryId==recovery.EscrowId,"rejoin reconstructs exact pending recovery gate")
check(restoredProfile.CrashRecovery.Cost==recovery.Cost and restoredProfile.Coins==coinBefore,"same persistent quote, no hidden recovery spend")
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position;boot.Step(.10)
check(not action("Board").Ok,"unresolved crash recovery actually blocks next launch")
check(ownerAction("ResolveCrash",{EscrowId=recovery.EscrowId,Choice="Recover"}).Ok,"explicit matching in-game recover decision succeeds")
local recovered=latest(R.AquariumOwnerState,p)
check(recovered.CrashRecovery==nil and recovered.Coins==coinBefore-recovery.Cost and recovered.Specimens[crashSpec].Location=="Stored"and recovered.Specimens[bankedId].Location=="Exhibited","exact purchased recovery restores cargo once, prior aquarium remains")
check(not latest(R.SubState,p).DockBusy,"confirmed choice unlocks next expedition")
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position;boot.Step(.10)
check(action("Board").Ok and latest(R.SubState,p).ExpeditionId~=oldTrip,"fresh new expedition after confirmed recovery, no stale session")
print("Actual crash loop: exact escrow",recovery.Count,"fish, quote",recovery.Cost,"Coins, reconnect pending -> explicit Recover")
-- A subsequent genuine voyage crash reaches complete timed sink/dock;
-- Choose Leave, lose only its cargo, no debit and earlier two banked fish safe.
local thirdId,thirdFish=nextRealCatch();local v=latest(R.SubState,p);local thirdTrip=v.ExpeditionId
local leaveCoins=latest(R.AquariumOwnerState,p).Coins
local crashToken=boot.Durable(v.OwnerUserId).SessionLock.Token
local crashCarrier=spatialAdapter.Models[v.OwnerUserId].Model
boot.SetOutage(v.OwnerUserId,true)
local source3=damageTarget(v)
check(boot.Damage(v.OwnerUserId,v.Generation,100,"Creature:TailSweep",source3.Id,v.ExpeditionId)==true,"actual surviving first trusted damage in next trip")
check(boot.Damage(v.OwnerUserId,v.Generation,100,"Creature:MudBurst",source3.Id,v.ExpeditionId)==false,"fatal hit accepted but nonliving result prevents hold")
for _=1,35 do boot.Step(.1)end
check(latest(R.SubState,p).Phase=="Docked"and latest(R.SubState,p).DockBusy,"actual full staged crash waits unavailable durable escrow")
check(latest(R.AquariumOwnerState,p).CrashRecovery==nil and boot.Durable(v.OwnerUserId).Data.Specimens[thirdId].Location=="Pod","no fake crash confirmation during unavailable persistence")
boot.Step(126)
check(crashCarrier.Parent==nil and boot.Durable(v.OwnerUserId).SessionLock.Token==crashToken,"expired known-death lease stops carrier but retains exact proof/token")
boot.SetOutage(v.OwnerUserId,false)
for _=1,16 do
 boot.Step(1)
 local state,doc=latest(R.SubState,p),latest(R.AquariumOwnerState,p)
 if state.Generation~=v.Generation and state.CrashRecoveryPending and doc.CrashRecovery then break end
end
local loss=latest(R.AquariumOwnerState,p).CrashRecovery;local lossState=latest(R.SubState,p)
check(loss and loss.ExpeditionId==thirdTrip and loss.Count==thirdFish.Count and lossState.Phase=="Docked"and lossState.DockBusy and lossState.Generation~=v.Generation,"same-token renewal restores actual exact death escrow before new carrier")
check(boot.Durable(v.OwnerUserId).SessionLock.Token==crashToken,"crash outage renewal never reacquires another token or treats pods as voluntary return")
check(ownerAction("ResolveCrash",{EscrowId=loss.EscrowId,Choice="Leave"}).Ok,"explicit leave decision")
local left=latest(R.AquariumOwnerState,p)
check(left.CrashRecovery==nil and left.Coins==leaveCoins and left.Specimens[thirdId]==nil and left.Specimens[bankedId].Location=="Exhibited"and left.Specimens[crashSpec].Location=="Stored","Leave removes only crashed current cargo, no debit or earlier loss")
p.AvatarRoot.Position=actualWorld.BoardingPoint.Position;boot.Step(.10)
check(action("Board").Ok,"resume next voyage after explicit Leave")
-- S1 adversarial live-carrier choice: the durable choice commits, reply
-- is lost, lease expires, old carrier disappears. Exact receipt must
-- reconcile before replacement admission; a missing offer alone cannot.
for _,scenario in ipairs({{Choice="Recover",Mode="After"},{Choice="Leave",Mode="After"},{Choice="Recover",Mode="Before"}})do
 local id,fish=nextRealCatch();local active=latest(R.SubState,p);local uid=active.OwnerUserId
 local oldLease=boot.Durable(uid).SessionLock.Token
 local target=damageTarget(active)
 check(boot.Damage(uid,active.Generation,100,"Creature:TailSweep",target.Id,active.ExpeditionId)and not boot.Damage(uid,active.Generation,100,"Creature:MudBurst",target.Id,active.ExpeditionId),"live actual accepted fatal incident for lost decision")
 for _=1,35 do boot.Step(.1)end
 local offerDoc=latest(R.AquariumOwnerState,p);local offer=assert(offerDoc.CrashRecovery);local docked=latest(R.SubState,p)
 check(docked.Phase=="Docked"and docked.CrashRecoveryId==offer.EscrowId and offer.ExpeditionId==active.ExpeditionId,"actual matching live recovery offer")
 local request={Generation=offerDoc.Generation,Sequence=offerDoc.NextSequence,RequestId="audit-choice-"..scenario.Choice.."-"..scenario.Mode.."-"..offerDoc.NextSequence,Action="ResolveCrash",Payload={EscrowId=offer.EscrowId,Choice=scenario.Choice}}
 boot.LoseCrashChoiceResponse(uid,scenario.Mode)
 R.AquariumAction.OnServerEvent:Fire(p,request)
 local failure=latest(R.AquariumOwnerResult,p);check(not failure.Ok and failure.Reason=="SavePending","actual choice reply lost")
 local durable=boot.Durable(uid).Data
 if scenario.Mode=="After"then
  check(durable.CrashRecovery==nil and durable.Coins==offerDoc.Coins-(if scenario.Choice=="Recover"then offer.Cost else 0),"actual committed choice debit/disposition despite lost reply")
 else check(durable.CrashRecovery and durable.Coins==offerDoc.Coins,"before-write failure leaves exact offer and wallet unchanged")end
 local rootModel=spatialAdapter.Models[uid].Model
 boot.Step(126);check(rootModel.Parent==nil and boot.Durable(uid).SessionLock.Token==oldLease,"stale carrier removed without claiming replacement token")
 boot.SetOutage(uid,false)
 for _=1,40 do boot.Step(1);local nextState=latest(R.SubState,p);if nextState.Generation~=docked.Generation then break end end
 local resumed=latest(R.SubState,p);local resumedDoc=latest(R.AquariumOwnerState,p)
 check(resumed.Generation~=docked.Generation and resumed.Phase=="Docked"and boot.Durable(uid).SessionLock.Token==oldLease,"same-token exact receipt recovery creates actual usable replacement carrier")
 if scenario.Mode=="After"then
  check(not resumed.DockBusy and not resumedDoc.CrashRecovery and resumedDoc.Coins==durable.Coins,"committed exact choice retired without missing-offer inference")
  R.AquariumAction.OnServerEvent:Fire(p,request)
  local replayed=latest(R.AquariumOwnerResult,p);check(replayed.Ok and replayed.Replayed and replayed.Result.EscrowId==offer.EscrowId and replayed.Result.ExpeditionId==offer.ExpeditionId and replayed.State.Coins==durable.Coins,"exact prior paid/free choice replay does not debit twice")
 else
  check(resumed.DockBusy and resumedDoc.CrashRecovery and resumedDoc.CrashRecovery.EscrowId==offer.EscrowId,"before-write ambiguity correctly preserves recovery gate")
  R.AquariumAction.OnServerEvent:Fire(p,request)
  local committed=latest(R.AquariumOwnerResult,p);check(committed.Ok and not committed.Replayed and committed.Result.CoinsSpent==offer.Cost,"same immutable before-write request commits once")
 end
 local final=boot.Durable(uid).Data
 if scenario.Choice=="Recover"then check(final.Specimens[id] and final.Specimens[id].Location=="Stored","exact paid recovery preserves caught specimen")
 else check(final.Specimens[id]==nil,"exact free Leave removes only current caught specimen")end
 check(final.Specimens[bankedId].Location=="Exhibited" and final.Specimens[crashSpec].Location=="Stored","earlier banked cargo untouched")
 p.AvatarRoot.Position=actualWorld.BoardingPoint.Position;boot.Step(.1)
 check(action("Board").Ok,"replacement carrier actually boards after durable choice")
end
-- Public rows contain only plot DTO (no coins, specimens ledger or loadout).
local rows=latest(R.AquariumPlotsState,q);check(#rows==6 and rows[1].Coins==nil and rows[1].Specimens==nil and rows[1].Gear==nil,"no private profile in public plot replication")
local gen=latest(R.AquariumOwnerState,q).Generation
R.AquariumAction.OnServerEvent:Fire(q,{Generation=gen,Sequence=1,RequestId="ownership-spoof",Action="CollectIncome",Payload={PlotId="Plot01"}})
check(latest(R.AquariumOwnerResult,q).Ok==false,"cross-plot owner action rejected")
-- Simultaneous six-owner central remote flight, distinct current leases.
for i=2,6 do
	local other=player(i);other.AvatarRoot.Position=actualWorld.BoardingPoint.Position
	boot.Step(.10)
	local v=latest(R.SubState,other)
	R.SubAction.OnServerEvent:Fire(other,{Generation=v.Generation,RequestId=1,Action="Board"})
	check(latest(R.SubResult,other).Ok,"actual concurrent admitted owner board")
end
local seqs={}
for _=1,24 do
	for i=1,6 do
		local other=player(i);local v=latest(R.SubState,other)
		local n=seqs[i]or{Epoch=v.InputEpoch,N=0};if n.Epoch~=v.InputEpoch then n={Epoch=v.InputEpoch,N=0}end
		n.N+=1;seqs[i]=n
		R.SubInput.OnServerEvent:Fire(other,{Generation=v.Generation,InputEpoch=v.InputEpoch,Sequence=n.N,Surge=.35,Roll=(i%2==0 and .4 or -.4)})
	end
	boot.Step(.10)
end
for i=1,6 do local v=latest(R.SubState,player(i));check(v.Phase=="Flight"and v.DriveActivity>.3,"six actual independent concurrent accepted flight inputs")end
-- No owner may leave a live vehicle or plot when actual departure occurs.
-- Remove waiting seventh before freeing slot, then test same account
-- returning in a fresh Player connection and old input generation.
local waiting=player(7);boot.Players.PlayerRemoving:Fire(waiting);rawset(waiting,"_parent",nil);table.remove(boot.Players.Players,7)
local priorQ=latest(R.SubState,q)
boot.Players.PlayerRemoving:Fire(q);rawset(q,"_parent",nil);table.remove(boot.Players.Players,2)
check(actualWorld.Plots.Plot02:GetAttribute("OwnerUserId")==0,"actual live native plot clears on leave")
local remaining=latest(R.AquariumPlotsState,p);check(remaining[2].Occupied==false,"actual public release snapshot")
local rejoin=tree("Player","Rejoined");rejoin.UserId=q.UserId;rawset(rejoin,"_parent",boot.Players)
rejoin.Character=q.Character;rejoin.AvatarRoot=q.AvatarRoot;rejoin.CharacterAdded=signal()
table.insert(boot.Players.Players,rejoin);boot.Step(1.2)
local returned=latest(R.SubState,rejoin);check(returned and returned.Generation~=priorQ.Generation and returned.Phase=="Docked","same account reconnect safe fresh vehicle generation")
local returnedProfile=latest(R.AquariumOwnerState,rejoin);check(returnedProfile and returnedProfile.OwnerUserId==priorQ.OwnerUserId,"actual durable profile survives depart/rejoin")
R.SubInput.OnServerEvent:Fire(rejoin,{Generation=priorQ.Generation,InputEpoch=priorQ.InputEpoch,Sequence=100,Surge=1})
boot.Step(.2);check(latest(R.SubState,rejoin).DriveActivity==0,"stale old connection generation cannot move new vehicle")
-- Real known-token lease outage: current accepted carrier must stop and
-- disappear after expiry; same stored token renewal reconstructs docked
-- carrier, preserving durable identity. No new grants or other-user writes.
local leaseUid=returned.OwnerUserId
local savedToken=boot.Durable(leaseUid).SessionLock.Token
local oldCarrier=spatialAdapter.Models[leaseUid].Model
local oldGeneration=latest(R.SubState,rejoin).Generation
boot.SetOutage(leaseUid,true)
boot.Step(126)
check(oldCarrier.Parent==nil,"expired profile outage removes stale carrier")
check(boot.Durable(leaseUid).SessionLock.Token==savedToken,"outage never claims another token")
boot.SetOutage(leaseUid,false)
for _=1,10 do boot.Step(1);if latest(R.SubState,rejoin).Generation~=oldGeneration then break end end
local renewed=latest(R.SubState,rejoin)
check(renewed.Generation~=oldGeneration and renewed.Phase=="Docked"and renewed.OwnerUserId==leaseUid,"exact same-token renewal re-admits actual safe own carrier after outage")
check(boot.Durable(leaseUid).SessionLock.Token==savedToken,"same durable lease identity renewed, not new acquisition")
boot.Services.Close()
-- A separate simulated server cannot inherit the first test server's native world instances or plot generation revisions.
for _,child in ipairs(nativeWorldRoot:GetChildren())do child:Destroy()end
do
 -- Actual central publish path with deliberately injected in-memory platform
 -- responses. No genuine native MarketplaceService is available, no actual
 -- IDs are shipped, and QA always denies an accepted prompt permit.
 local f=fixture(true,2,false,true);check(f.Ok,"actual central configured service double in QA fixture")
 local a,b=f.Players.Players[1],f.Players.Players[2];local r=f.RS.TempestTide.V12.Remotes;local a0=latest(r.AquariumOwnerState,a);local b0=#r.AquariumOwnerState.Messages[b]
 local uid=a.UserId;local gen=a0.Generation;local published=#r.AquariumOwnerState.Messages[a];local m=f.PurchaseMock;local svc=f.PassService
 check(svc:CheckOwned(uid,gen,"DoubleMoney")=="NotOwned"and #r.AquariumOwnerState.Messages[a]==published+1,"changed settled nonowner status publishes one refreshed private owner DTO")
 local view=latest(r.AquariumOwnerState,a);check(view.MoneyBenefit.Status=="NotOwned"and view.MoneyBenefit.Multiplier==1 and view.PlotId==a0.PlotId,"exact base preview for same private plot")
 published=#r.AquariumOwnerState.Messages[a];check(svc:CheckOwned(uid,gen,"DoubleMoney")=="NotOwned"and #r.AquariumOwnerState.Messages[a]==published,"same settled status and transient Checking do not republish large profile")
 m.Proof={Owned=true,Active=true};check(svc:OnPurchaseFinished(a,123456,true)and #r.AquariumOwnerState.Messages[a]==published+1,"real service rechecks purchase signal and changed settled owned advisory only")
 view=latest(r.AquariumOwnerState,a);check(view.MoneyBenefit.Status=="Owned"and view.MoneyBenefit.Multiplier==2 and view.Coins==a0.Coins,"verified status publishes preview without any permanent wallet grant")
 published=#r.AquariumOwnerState.Messages[a];m.Proof={Owned=false,Active=false};check(svc:CheckOwned(uid,gen,"DoubleMoney")=="NotOwned"and #r.AquariumOwnerState.Messages[a]==published+1,"ownership refund revokes preview exactly once")
 check(latest(r.AquariumOwnerState,a).MoneyBenefit.Multiplier==1,"refund status returns base preview")
 m.Fail=true;published=#r.AquariumOwnerState.Messages[a];check(svc:CheckOwned(uid,gen,"DoubleMoney")=="Unavailable"and #r.AquariumOwnerState.Messages[a]==published+1,"failed live check publishes one unavailable private preview")
 check(latest(r.AquariumOwnerState,a).MoneyBenefit.Multiplier==nil and #r.AquariumOwnerState.Messages[b]==b0,"unavailable/advisory updates do not leak to another owner")
 local snap=latest(r.PassState,a);check(snap.Offers.DoubleMoney.Status=="Unavailable"and snap.OwnerUserId==uid and snap.PlotId==a0.PlotId,"private settled pass state exact admission")
 m.Fail=false;r.PassPromptRequest.OnServerEvent:Fire(a,{Generation=gen,PlotId=a0.PlotId,Key="DoubleMoney",Serial=1});local denied=latest(r.PassPromptResult,a);check(denied and denied.Accepted==false and denied.PassId==nil,"actual QA bootstrap cannot authorize native prompt even with configured mock service")
 f.Services.Close()
end
-- S5/S6 actual entry-point departure barrier. Seed two immutable
-- accepted gear batches + one server research backlog, exactly the
-- audit's internal backlog reproduction; effect/contact and event
-- authority themselves have separate actual source regressions.
for _,child in ipairs(nativeWorldRoot:GetChildren())do child:Destroy()end
do
 local f=fixture(true,2,false);check(f.Ok,tostring(f.Error))
 local pp=f.Players.Players[1];local remote=f.RS.TempestTide.V12.Remotes
 local st=latest(remote.SubState,pp);local uid=st.OwnerUserId;local a=f.Aquarium:GetAdmission(uid)
 local load=f.Aquarium:GetEquippedGear(uid,a.Generation,"GUPPY-01",1);check(load and load.ItemId,"actual trusted equipped gear")
 local control=f.Capture.Control
 for i=1,6 do
  local reserved,batch=control:_reserveUse(uid,st,load);check(reserved,"actual immutable accepted progression reservation")
  check(control:_finishUse(uid,batch,{Id="audit/accepted/"..i}),"actual accepted effect record retained")
 end
 check(#control.UseBatches[uid]==2 and f.Capture:HasPendingGearUse(uid),"two actual distinct accepted-use batches")
 f.SetOutage(uid,true)
 check(f.Research:_queue(uid,"audit/event/accepted","Event","Stormfront") and f.Research:HasPending(uid),"actual retained server milestone backlog")
 local token=f.Durable(uid).SessionLock.Token
 f.Players.PlayerRemoving:Fire(pp);rawset(pp,"_parent",nil);table.remove(f.Players.Players,1)
 check(f.Aquarium:GetAdmission(uid)~=nil and f.Durable(uid).SessionLock.Token==token,"actual PlayerRemoving cannot release admission while accepted proof unresolved")
 for _=1,5 do f.Step(1)end
 f.SetOutage(uid,false)
 for _=1,35 do f.Step(1);if not f.Aquarium:GetAdmission(uid)then break end end
 local saved=f.Durable(uid)
 check(f.Aquarium:GetAdmission(uid)==nil and saved.SessionLock==nil and saved.Data.Gear.Items[load.ItemId].Proficiency==6,"two real accepted gear batches durably drain before release")
 check(saved.Data.Milestones["Event:Stormfront"]==true and saved.Data.Quests.Achievements.Counters.Events==1 and not f.Research:HasPending(uid),"actual accepted environmental milestone persisted exactly once before release")
 f.Services.Close()
end
-- Actual Bootstrap terminal loss path, unlike a service-only cancellation:
-- all six known death records become obsolete after an independently
-- acquired database lock. No stale unload/release touches replacements,
-- and six new real admitted owners can occupy the now-free native plots.
for _,child in ipairs(nativeWorldRoot:GetChildren())do child:Destroy()end
do
 local f=fixture(true,6,false);check(f.Ok,tostring(f.Error))
 local remote=f.RS.TempestTide.V12.Remotes;local oldPlayers={};local owners={}
 for i=1,6 do
  local pp=f.Players.Players[i];oldPlayers[i]=pp
  local st=latest(remote.SubState,pp);local uid=st.OwnerUserId;owners[i]=uid
  pp.AvatarRoot.Position=actualWorld.BoardingPoint.Position
  remote.SubAction.OnServerEvent:Fire(pp,{Generation=st.Generation,RequestId=1,Action="Board"})
  check(latest(remote.SubResult,pp).Ok,"actual terminal fixture admitted owner boarded")
  f.SetOutage(uid,true)
  local flying=f.Motion:GetState(uid)
  local firstHit=f.Motion:ApplyDamage(uid,flying.Generation,100,"Creature:Hold")
  local secondHit=f.Motion:ApplyDamage(uid,flying.Generation,100,"Creature:Hold")
  check(firstHit and secondHit,"actual trusted shield depletion and fatal game hit")
  check(f.Motion:GetState(uid).Phase=="Crash"and f.Aquarium.CrashIntent[uid]~=nil,"accepted actual death record retained")
 end
 for i=1,6 do local pp=oldPlayers[i];f.Players.PlayerRemoving:Fire(pp);rawset(pp,"_parent",nil)end
 table.clear(f.Players.Players)
 f.Step(126)
 local rightful={}
 for i,uid in ipairs(owners)do
  f.SetOutage(uid,false);local ok,_,store=f.AcquireReplacement(uid);check(ok,"actual independent rightful replacement lease")
  rightful[uid]={Store=store,Token=f.Durable(uid).SessionLock.Token,Revision=f.Durable(uid).Data.Revision}
 end
 for _=1,12 do f.Step(1)end
 for _,uid in ipairs(owners)do
  check(f.Aquarium:GetAdmission(uid)==nil and f.Aquarium.CrashIntent[uid]==nil,"obsolete disconnected death releases local plot and retry records")
  local row=rightful[uid];local doc=f.Durable(uid)
  check(doc.SessionLock.Token==row.Token and doc.Data.Revision==row.Revision and doc.Data.CrashRecovery==nil,"replacement data/lock never rewritten or free-unloaded by obsolete death")
 end
 check(#f.Aquarium.LostLeaseAudit==6,"actual Bootstrap retains six bounded exact terminal death audit witnesses")
 for i,prior in ipairs(oldPlayers)do
  local pp=tree("Player","NewOwner"..i);pp.UserId=-100-i;rawset(pp,"_parent",f.Players);pp.Character=prior.Character;pp.AvatarRoot=prior.AvatarRoot;pp.CharacterAdded=signal()
  table.insert(f.Players.Players,pp)
 end
 f.Step(1.2)
 for i,pp in ipairs(f.Players.Players)do
  local st=latest(remote.SubState,pp);check(st and st.OwnerUserId==1000100+i and st.Phase=="Docked","actual fresh owner occupies reusable native plot after terminal loss")
 end
 f.Services.Close()
end
-- Actual successful durable transaction, deliberately interrupted between
-- its return and delivery by removing/re-admitting the same account. No
-- fake receipt/grant or stale completion into a replacement carrier.
for _,child in ipairs(nativeWorldRoot:GetChildren())do child:Destroy()end
do
 local f=fixture(true,1,false);check(f.Ok,tostring(f.Error));local rr=f.RS.TempestTide.V12.Remotes
 local pp=f.Players.Players[1];local old=latest(rr.SubState,pp);local uid=old.OwnerUserId
 local replacement;local committed
 f.AfterNextUnload(function(raw)
  committed=raw
  f.Players.PlayerRemoving:Fire(pp);rawset(pp,"_parent",nil);table.remove(f.Players.Players,1)
  replacement=tree("Player","RejoinedBeforeDelivery");replacement.UserId=pp.UserId;rawset(replacement,"_parent",f.Players)
  replacement.Character=pp.Character;replacement.AvatarRoot=pp.AvatarRoot;replacement.CharacterAdded=signal()
  replacement:SetAttribute("VoyageMode","Game");replacement:SetAttribute("VoyageSessionId","AcceptedFixture")
  table.insert(f.Players.Players,replacement)
 end)
 check(f.Motion:RecoverDockPods(uid,old.Generation),"actual scoped empty initial recovery transaction accepted")
 check(committed and committed.Empty and committed.Count==0 and committed.ReceiptId and f.Durable(uid).Data.Receipts["server:"..committed.ReceiptId],"old recovery actually confirmed durable before replacement")
 for _=1,10 do f.Step(1)end
 local new=latest(rr.SubState,replacement)
 check(new and new.Generation~=old.Generation and new.VehicleId~=old.VehicleId and new.Phase=="Docked","same uid genuine new carrier after old completion")
 check(latest(rr.AquariumUnloadResult,pp)==nil and latest(rr.AquariumUnloadResult,replacement)==nil,"old receipt never delivered to disconnected or replacement owner")
 check(f.Motion:RecoverDockPods(uid,new.Generation),"actual fresh recovery transaction")
 local fresh=latest(rr.AquariumUnloadResult,replacement);local prof=latest(rr.AquariumOwnerState,replacement)
 check(fresh and fresh.Empty and fresh.VehicleGeneration==new.Generation and fresh.VehicleId==new.VehicleId and fresh.PlotGeneration==prof.Generation and fresh.ReturnReason=="RecoveredPods"and fresh.ExpeditionId==nil,"new same-account empty recovery exact own scope only")
 local oldReceipt;local seenBefore=#(rr.AquariumUnloadResult.Messages[replacement]or{})
 f.AfterNextUnload(function(raw)
  oldReceipt=raw.ReceiptId
  -- Genuine exact alternate completion followed by another trusted recovery
  -- starts a new dock serial while the earlier result is still in flight.
  check(f.Motion:CompleteDockTransaction(uid,new.Generation,oldReceipt,true),"alternate actual matching transaction completion")
  check(f.Motion:RecoverDockPods(uid,new.Generation),"actual newer receipt same vehicle/trip")
 end)
 check(f.Motion:RecoverDockPods(uid,new.Generation),"old same-identity receipt task accepted")
 local latestDelivery=latest(rr.AquariumUnloadResult,replacement)
 check(latestDelivery and latestDelivery.ReceiptId~=oldReceipt and #rr.AquariumUnloadResult.Messages[replacement]==seenBefore+1,"stale exact dock serial blocked after real CompleteDockTransaction returns false, only new receipt sent")

 f.Services.Close()
end
-- The shared native-shaped world fixture is reused across boots, so run
-- explicit staged status after the original default/no-runtime checks.
local privateTerrain=fixture(true,1,false,false,true)
check(privateTerrain.Ok and privateTerrain.TerrainPreflightCalls==1 and privateTerrain.ActualWorld:GetAttribute("TT_TerrainPreflightStatus")=="MissingTerrainRegistry","explicit private actual Bootstrap terrain request safely reports missing real registry")
check(privateTerrain.ActualWorld:GetAttribute("TT_TerrainAdmissionActive")==false and privateTerrain.ActualWorld:GetAttribute("RadialBedSource")=="CodeNativeCanonical" and privateTerrain.ActualWorld:GetAttribute("RadialGeometryReady")==true,"actual old world and physics remain unchanged on missing terrain")
check(privateTerrain.RS:FindFirstChild("OverhaulWorldShared"):FindFirstChild("TerrainAdmission")==nil,"terrain source never located in replicated client shared modules")
privateTerrain.Services.Close()
-- Reproduce a previous positive diagnostic on the fixture's reused native
-- world, then simulate an incomplete private server sync: no stale proof.
privateTerrain.ActualWorld:SetAttribute("TT_TerrainCandidateDigest","OldCandidate")
privateTerrain.ActualWorld:SetAttribute("TT_TerrainPreflightVisualNodes",1119)
privateTerrain.ActualWorld:SetAttribute("TT_TerrainPreflightProxyNodes",1850)
privateTerrain.ActualWorld:SetAttribute("TT_TerrainPreflightSourcePassed",true)
local partialTerrain=fixture(true,1,false,false,true,true)
check(partialTerrain.Ok and partialTerrain.TerrainPreflightCalls==0 and partialTerrain.ActualWorld:GetAttribute("TT_TerrainPreflightStatus")=="MissingTerrainPreflightModule","partial private Studio sync does not wait or activate")
check(partialTerrain.ActualWorld:GetAttribute("TT_TerrainAdmissionActive")==false and partialTerrain.ActualWorld:GetAttribute("RadialGeometryReady")==true and partialTerrain.Workspace:GetAttribute("TT_SubmarineRuntimeReady")==true,"partial optional preflight preserves normal old world bootstrap")
check(partialTerrain.ActualWorld:GetAttribute("TT_TerrainCandidateDigest")==nil and partialTerrain.ActualWorld:GetAttribute("TT_TerrainPreflightVisualNodes")==0 and partialTerrain.ActualWorld:GetAttribute("TT_TerrainPreflightProxyNodes")==0 and partialTerrain.ActualWorld:GetAttribute("TT_TerrainPreflightSourcePassed")==false,"failed current preflight clears stale diagnostic proof")
partialTerrain.Services.Close()
-- PlayerRemoving must not abandon a real profile because an outage
-- outlived eight retries. No same-server rejoin is needed for release.
for _,child in ipairs(nativeWorldRoot:GetChildren())do child:Destroy()end
do
 local f=fixture(true,6,false);check(f.Ok,tostring(f.Error))
 local leaving,other=f.Players.Players[1],f.Players.Players[2]
 local uid,otherUid=leaving:GetAttribute("TT_V12OwnerKey"),other:GetAttribute("TT_V12OwnerKey")
 local generation=f.Aquarium:GetAdmission(uid).Generation
 local otherToken=f.Durable(otherUid).SessionLock.Token
 f.SetOutage(uid,true)
 f.Players.PlayerRemoving:Fire(leaving);rawset(leaving,"_parent",nil);table.remove(f.Players.Players,1)
 for _=1,24 do f.Step(1)end
 check(f.Aquarium:GetAdmission(uid)==nil and f.Aquarium.Leaving[uid]==generation,"plot released while profile awaits its own backend")
 f.SetOutage(uid,false)
 for _=1,65 do f.Step(1);if f.Aquarium.Leaving[uid]==nil then break end end
 check(f.Aquarium.Leaving[uid]==nil and f.Aquarium.Store.Entries[uid]==nil and f.Durable(uid).SessionLock==nil,"recovered disconnected profile retires without same-server rejoin")
 check(f.Durable(otherUid).SessionLock.Token==otherToken and f.Motion:GetState(otherUid)~=nil,"unaffected active owner retains lease and carrier")
 -- Hold a real server shutdown open with an outstanding ordinary release.
 local stillPresent=f.Players.Players[1];local heldUid=stillPresent:GetAttribute("TT_V12OwnerKey")
 f.SetOutage(heldUid,true)
 f.HoldNextWrite(heldUid,4)
 local admits=f.Admits()
 local closeDone=false
 f.Spawn(function()f.Services.Close();closeDone=true end)
 f.Step(2)
 check(not closeDone and f.Aquarium.Leaving[heldUid]~=nil,"shutdown waits for its pending release")
 check(f.Admits()==admits,"no new admission attempts during yielding final store write")
 for _,p in ipairs(f.Players.Players)do
  local key=p:GetAttribute("TT_V12OwnerKey");if key then check(f.Aquarium:GetAdmission(key)==nil,"heartbeat cannot re-admit a present owner during shutdown")end
 end
 f.SetOutage(heldUid,false)
 for _=1,40 do f.Step(1);if closeDone then break end end
 check(closeDone and f.Aquarium.Leaving[heldUid]==nil and f.Durable(heldUid).SessionLock==nil,"bounded shutdown drain releases exact recovered token")
end
print(string.format("V1.2 ACTUAL BOOTSTRAP: %d checks; exact guards, QA native world, genuine first loop, crash/escrow/rejoin/Recover, six concurrent owners + stale rejection",checks))
