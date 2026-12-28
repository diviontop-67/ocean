-- Actual production source, native-shaped offline fixtures; no Studio claim.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau")
Vector3,CFrame,Enum=rb.Vector3,rb.CFrame,rb.Enum
local C=require("../src/submarine/SubmarineConfig")
local Service=require("../src/submarine/SubmarineSessionService")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local Layout=require("../src/overhaul_ui/OverhaulUILayout")
local U=require("../src/overhaul_ui/OverhaulUIModel")
local n=0;local function check(v,msg)n+=1;assert(v,msg or tostring(n))end
-- P4: all audited portrait sizes with and without safe-area insets.
for _,size in ipairs({{768,1024},{430,932},{600,800},{390,844},{844,390},{720,320},{640,360}})do
 for _,inset in ipairs({{}, {Left=4,Right=4,Top=36,Bottom=12}})do
  for _,mode in ipairs({"Flight","Capture","Combat","Boss"})do
   for _,challenge in ipairs({false,true})do
    local d=Layout.layout(size[1],size[2],inset,"Touch",mode,{Challenge=challenge})
    for _,control in ipairs({"Primary","Secondary","LeftStick","RightStick","Rise","Dive","RollLeft","RollRight"})do
     local r=d[control];check(r and Layout.inside(r,d.Safe)and r.W>=44 and r.H>=44,"safe real tap "..control)
     for _,panel in ipairs({"Status","Pods"})do check(not Layout.overlap(r,d[panel]),string.format("%s / %s %sx%s challenge=%s",control,panel,size[1],size[2],tostring(challenge)))end
    end
   end
  end
 end
end
-- Native-shaped avatar/model gate: both readiness checks use same shared
-- exact model handle. No avatar mutation on failed equipped visual readiness.
local function sig()
 local s={Fns={}};function s:Connect(fn)table.insert(self.Fns,fn);return {Disconnect=function()for i,v in ipairs(s.Fns)do if v==fn then table.remove(s.Fns,i);break end end end}end
 function s:Fire(...)for _,fn in ipairs(table.clone(self.Fns))do fn(...)end end;return s
end
local char={Parent=true,DescendantAdded=sig()}
local root={Position=Vector3.new(133,6.5,0),Anchored=false,Transparency=0,CanCollide=true,CanTouch=true,CanQuery=true,Parent=char,IsA=function(_,k)return k=="BasePart"end,IsDescendantOf=function(_,c)return c==char end}
root.AssemblyRootPart=root
local hum={Health=100,SeatPart=nil,Sit=false,WalkSpeed=16,JumpPower=50,JumpHeight=7,AutoRotate=true,Parent=char}
function char:FindFirstChild(key)return key=="HumanoidRootPart"and root or nil end
function char:FindFirstChildOfClass(key)return key=="Humanoid"and hum or nil end
function char:GetDescendants()return {root}end
local player={Character=char};local ready=false
local model={GetAttribute=function(_,key)check(key=="TT_V12EquippedVisualReady");return ready end}
local handle={Model=model,Root={Parent=model}}
local point={Position=root.Position,IsA=function(_,k)return k=="BasePart"end}
local a=setmetatable({World={FindFirstChild=function(_,k)return k=="BoardingPoint"and point or nil end},PlayerForUid=function()return player end,Avatars={},AllowFallback=false},Adapter)
local can,why=a:CanBoard(7,handle);check(not can and why=="EquippedVisualUnavailable","strict flag blocks displayed Board")
local ok,err=a:OnBoard(7,handle);check(not ok and err==why and not root.Anchored and hum.WalkSpeed==16,"same reason and no side effect actual Board")
root.Position=root.Position+Vector3.new(30,0,0);check(not a:CanBoard(7,handle),"missing gear remains unavailable while walking")
ready=true;ok,err=a:CanBoard(7,handle);check(not ok and err=="OwnDockBoardingRequired","ready, but actual physical board point required")
root.Position=point.Position;check(a:CanBoard(7,handle)and a:OnBoard(7,handle),"actual recovery when flag ready")
check(root.Anchored and hum.WalkSpeed==0 and a.Avatars[7]~=nil,"actual avatar hide and freeze")
a:OnExit(7,handle,nil,"Return");check(not root.Anchored and hum.WalkSpeed==16 and a.Avatars[7]==nil,"actual restore")
ready=false;a.AllowFallback=true;check(a:CanBoard(7,handle),"explicit isolated QA fallback only");a.AllowFallback=false
-- Actual adapter lifecycle; native API behavior is emulated only in this
-- fixture. Nothing changes Workspace streaming settings from production.
do
 local workspace={StreamingEnabled=true};a.Workspace=workspace;a.Folder={};ready=true
 local initial={IsDescendantOf=function(_,where)return where==workspace end}
 player.ReplicationFocus=initial
 check(a:OnBoard(7,handle)and player.ReplicationFocus==handle.Root,"exact carrier acquires actual owner focus")
 a:OnExit(7,handle,nil,"Return");check(player.ReplicationFocus==initial and not root.Anchored,"current installed focus restores the exact valid prior focus")
 check(a:OnBoard(7,handle),"second actual board")
 local newerFocus={};player.ReplicationFocus=newerFocus;a:OnExit(7,handle,nil,"Return")
 check(player.ReplicationFocus==newerFocus and not root.Anchored,"unrelated new focus is not overwritten")
 player.ReplicationFocus={IsDescendantOf=function()return false end};check(a:OnBoard(7,handle),"third actual board")
 a:OnExit(7,handle,nil,"Return");check(player.ReplicationFocus==nil,"removed old focus clears to default only while installed focus still owned")
 local failing=setmetatable({Character=char},{__newindex=function(_,k)if k=="ReplicationFocus"then error("simulated native focus write refusal")end end})
 a.PlayerForUid=function()return failing end
 local accepted,reason=a:OnBoard(7,handle)
 check(not accepted and reason=="SubmarineUnavailable" and not root.Anchored and hum.WalkSpeed==16 and a.Avatars[7]==nil,"stream focus failure never hides/freezes avatar")
 a.PlayerForUid=function()return player end
 local function mockCarrier(fail)
  local m={Adds={},Removes={},Destroy=function(self)self.Dead=true end}
  function m:AddPersistentPlayer(who)if fail then error("simulated persistent refusal")end;table.insert(self.Adds,who)end
  function m:RemovePersistentPlayer(who)table.insert(self.Removes,who)end
  return m
 end
 local bound=mockCarrier(false);local owner=a:_publishCarrier(bound,7)
 check(bound.Parent==a.Folder and bound.ModelStreamingMode==Enum.ModelStreamingMode.PersistentPerPlayer and owner==player and #bound.Adds==1 and bound.Adds[1]==player,"exact owner alone added to small atomic-for-others carrier")
 local h={Model=bound,StreamingOwner=owner};a:DestroyVehicle(h)
 check(bound.Dead and #bound.Removes==1 and bound.Removes[1]==player and h.StreamingOwner==nil,"carrier destruction removes exact association")
 local unbound=mockCarrier(true);check(a:_publishCarrier(unbound,7)==nil and unbound.ModelStreamingMode==Enum.ModelStreamingMode.Atomic and #unbound.Adds==0,"failed owner retention falls back to individual atomic model")
 workspace.StreamingEnabled=false;local legacy=mockCarrier(false)
 check(a:_publishCarrier(legacy,7)==nil and legacy.Parent==a.Folder and legacy.ModelStreamingMode==nil and #legacy.Adds==0,"non-streaming place behavior unchanged")
end

-- Actual session lifecycle and persisted launch defaults, both values,
-- two trips and actual frame change; board failures never read preferences.
local now=100;local preferred=true;local reads=0;local calls=0;local boardReady=false
local service=Service.new({Now=function()return now end,WorldSessionId="audit",
 DockPose=function()return CFrame.new(185,-10,-48)end,RegionAt=function()return {Id="Fresh",WaterType="Freshwater"}end,
 FilterMotion=function(_,_,_,q)return q end,CreateVehicle=function()return {Root={},Model={}}end,MoveVehicle=function()return true end,DestroyVehicle=function()end,CurrentAdmission=function()return true end,OwnsFrame=function()return true end,
 CanBoard=function(uid,pid,pose,id,h)check(uid==7 and pid=="Plot01" and h and h.Root~=nil,"actual handle supplied");return boardReady,if boardReady then nil else "EquippedVisualUnavailable"end,
 OnBoard=function()calls+=1;return true end,OnExit=function()end,AutoStabilisePreference=function(uid,g)check(uid==7 and g==1,"exact preference owner generation");reads+=1;return preferred end})
check(service:Admit(7,{PlotId="Plot01",Generation=1},"GUPPY-01"))
local function action(id,kind,value)
 now+=1;return service:HandleAction(7,{Generation=service:GetState(7).Generation,RequestId=id,Action=kind,Value=value})
end
local blocked=service:GetState(7);check(not blocked.CanBoard and blocked.BoardReason=="EquippedVisualUnavailable","accepted snapshot advertises exact reason")
local r0=reads;local result,reason=action(1,"Board");check(not result and reason=="EquippedVisualUnavailable"and calls==0 and reads==r0,"real denial no board/default read")
local ui=U.new(7);ui:setSession("audit");check(ui:vehicle(blocked));ui:setContext({CanBoard=true});local p=ui:primary(now)
check(p.Action~="Board" and p.Enabled==false and p.Label=="EQUIPMENT LOADING","client local context cannot override real denial; no dead-end gear swap guidance")
boardReady=true;check(service:GetState(7).CanBoard and action(2,"Board") and service:GetState(7).AutoStabilise==true,"first actual board true default")
check(action(3,"AutoStabilise",false)and not service:GetState(7).AutoStabilise)
local function dock(id)
 check(action(id,"Dock"));for _=1,45 do now+=1/30;service:Step(1/30)end
 check(service:GetState(7).Phase=="Docked","actual dock")
end
dock(4);check(action(5,"Board")and service:GetState(7).AutoStabilise==true,"next actual board resets true default")
check(action(6,"AutoStabilise",true));preferred=false;dock(7)
check(action(8,"Board")and service:GetState(7).AutoStabilise==false,"next launch honors changed false default")
check(action(9,"AutoStabilise",true));dock(10)
check(service:SetFrame(7,service:GetState(7).Generation,"TORTOISE-03"))
check(action(1,"Board")and not service:GetState(7).AutoStabilise,"frame change does not inherit old flight override")
service:Destroy()
-- P6 and L5/L9: compile only exact production menu functions, substituting
-- native constructors/remote effects; no duplicated business rules.
local source=fs.readFile("src/menu/MenuUI.luau");check(type(luau.load(source))=="function","entire actual menu parses")
check(not source:find('makeCycleRow(self, settingsScroll, "Graphics"',1,true)and not source:find('makeSliderRow(self, settingsScroll, "CameraSensitivity"',1,true),"unsupported visible title controls removed")
local controller={}
local sent,overlays,starts,cancels=0,0,0,0
local env={Controller=controller,clamp=math.clamp,rosterCapacity=function()return 6 end,Vector2=rb.Vector2,UDim2=rb.UDim2,UDim=rb.UDim,Enum=rb.Enum,GuiService={},
 create=function(class,props,parent)local o=table.clone(props);o.ClassName=class;o.Parent=parent;function o:Destroy()local p=self.Parent;if p and p[self.Name or class]==self then p[self.Name or class]=nil end;self.Parent=nil end;if parent then parent[o.Name or class]=o end;return o end,
 buildPageButton=function(self,parent,spec)local b={Name=spec.name,Visible=true,Parent=parent,Activate=spec.onActivate};function b:Destroy()local p=self.Parent;if p and p[self.Name]==self then p[self.Name]=nil end;self.Parent=nil end;parent[spec.name]=b;local api={button=b};table.insert(self._voyageElements.dynamicButtons,api);return api end}
local function loadMethod(name,nextName)
 local a=assert(source:find("function Controller:"..name.."(",1,true));local b=assert(source:find("function Controller:"..nextName.."(",a+1,true))
 luau.load(source:sub(a,b-1),{environment=env})()
end
loadMethod("_joinLobby","_leaveLobby");loadMethod("_openInvitePanel","_closeInvitePanel");loadMethod("_invitePlayer","_kickPlayer");loadMethod("_renderLobbyList","_renderLobbyState");loadMethod("_renderLobbyState","_handleLobbyState");loadMethod("_startCountdownRequest","_cancelCountdownRequest");loadMethod("_cancelCountdownRequest","_openInvitePanel")
local me=setmetatable({_voyagePage="lobbies",_voyageIsHost=true,_voyageLobbyState={CanInvite=false},_voyageElements={lobbiesScroll={},lobbiesEmpty={},lobbyRows={},dynamicButtons={}},Theme={Palette={DarkWood=1,MutedInk=2},applyFont=function()end}}, {__index=controller})
function me:_ensureVoyageRemotes()return {JoinLobby={FireServer=function()sent+=1 end},RequestInviteList={FireServer=function()sent+=1 end},StartCountdown={FireServer=function()starts+=1 end},CancelCountdown={FireServer=function()cancels+=1 end}}end
function me:_setVoyageBusy(x)self._voyageBusy=x end;function me:_showTeleportOverlay()overlays+=1 end;function me:_applyControlLock()end
me:_openInvitePanel();me:_invitePlayer(8,"Guest");check(sent==0 and not me._invitePanelOpen,"actual public/closed host cannot request or send invite")
local list={{LobbyId="full",MemberCount=1,ReservedCount=1,OccupiedCount=2,Capacity=2,Joinable=false,JoinReason="Full"},{LobbyId="countdown",MemberCount=1,Capacity=2,Joinable=false,JoinReason="Countdown"},{LobbyId="open",MemberCount=1,Capacity=2,Joinable=true}}
me._voyageLobbies=list;me:_renderLobbyList(list)
local rows=me._voyageElements.lobbyRows
check(not rows[1].JoinButton and rows[1].JoinUnavailable.Text=="FULL"and rows[1].Info.Text:find("2/2",1,true)and rows[1].Info.Text:find("1 held",1,true),"held seat displayed, full not actionable")
check(not rows[2].JoinButton and rows[2].JoinUnavailable.Text=="STARTING","countdown has actual nonbutton label")
me:_joinLobby("full");me:_joinLobby("countdown");check(sent==0 and overlays==0,"stale/direct closed action never starts travel")
rows[3].JoinButton.Activate();check(sent==1 and overlays==1,"real open listing sends one actual request")
-- Exact frozen-launch capability (L6) and host transfer (L5) are
-- rendered by the real crew state function, not locally inferred.
me._voyagePage="crew";me._voyageBusy=nil;me.player={UserId=7};me._voyagePreparing=false
local e=me._voyageElements;e.crewCaptain={};e.crewSize={};e.crewSlots={};e.inviteRow={};e.inviteButton={};e.leaveCrew={};e.setSail={button={}};e.cancelCountdown={};e.waitingLabel={};e.crewMessage={}
function me:_refreshVoyageVisibility()end
local crew={State="Open",HostUserId=7,Capacity=2,Members={},CanInvite=true}
me._voyageLobbyState=crew;me:_renderLobbyState(crew);check(e.inviteRow.Visible and e.setSail.shown,"actual local invite-only host capability")
crew.CanInvite=false;me._invitePanelOpen=true;me:_renderLobbyState(crew);check(not e.inviteRow.Visible and not me._invitePanelOpen,"capability revocation closes invite")
crew.State="Launching";crew.LaunchFailed=true;crew.CanRetryLaunch=true;me:_renderLobbyState(crew);check(e.setSail.shown and e.setSail.button.Text=="RETRY VOYAGE"and not e.cancelCountdown.shown and e.leaveCrew.shown,"only server-authorized original launch retry shown")
me:_cancelCountdownRequest();check(cancels==0,"no frozen countdown cancellation")
me:_startCountdownRequest();check(starts==1 and overlays==2,"real retry uses existing StartCountdown once");me:_startCountdownRequest();check(starts==1,"busy prevents duplicate retry")
me._voyageBusy=nil;crew.CanRetryLaunch=false;me:_renderLobbyState(crew);check(not e.setSail.shown,"terminal frozen session no new launch");me:_startCountdownRequest();check(starts==1,"terminal session cannot fake new launch")
crew.LaunchFailed=false;me:_renderLobbyState(crew);check(not e.leaveCrew.shown and not e.setSail.shown,"actual in-flight frozen attempt no Leave or Retry");
crew.State="Open";crew.CanInvite=true;crew.HostUserId=8;me:_renderLobbyState(crew);check(not e.inviteRow.Visible and not e.setSail.shown,"guest after transfer has no host affordance")
-- Actual return overlay: no fake menu attribute, independent of title/game.
local props={};local attrSig={};local pgui={};local function mockInstance(class)
 local o={ClassName=class,Activated=sig()};function o:Destroy()self.Destroyed=true end;return o
end
local fakePlayer={GetAttribute=function(_,k)return props[k]end,GetAttributeChangedSignal=function(_,k)attrSig[k]=attrSig[k]or sig();return attrSig[k]end,WaitForChild=function()return pgui end}
local requested=0;local remote={IsA=function(_,k)return k=="RemoteEvent"end,FireServer=function(_,...)check(select("#",...)==0,"RetryReturn has no client payload");requested+=1 end}
local storage={FindFirstChild=function(_,name)return name=="VoyageRemotes"and {FindFirstChild=function(_,key)return key=="RetryReturn"and remote end}end}
local focus:{SelectedObject:any}={SelectedObject=nil};local timers={};local RO=luau.load(fs.readFile("src/menu/MenuReturnOverlay.luau"),{environment={Instance={new=mockInstance},Vector2=rb.Vector2,UDim2=rb.UDim2,UDim=rb.UDim,Color3=rb.Color3,Enum=rb.Enum}})()
local handleR=RO.Start({Player=fakePlayer,ReplicatedStorage=storage,GuiService=focus,Input={GamepadEnabled=true,GetLastInputType=function()return rb.Enum.UserInputType.Gamepad1 end},Delay=function(_,fn)table.insert(timers,fn)end})
check(handleR:GetGui()==nil,"ordinary admitted player has no overlay")
local function attr(k,val)props[k]=val;if attrSig[k]then attrSig[k]:Fire()end end
attr("VoyageReturnReason","rejected");attr("VoyageReturnAttempt",1);attr("VoyageReturnMessage","Returning safely");attr("VoyageReturnStatus","Returning");check(handleR:GetGui()~=nil and requested==0,"rejected Game independently shows actual return state")
attr("VoyageReturnStatus","Retry");check(focus.SelectedObject and focus.SelectedObject.Name=="RetryReturn"and focus.SelectedObject.Size.Y.Offset>=44 and focus.SelectedObject.Selectable,"retry actual gamepad/touch target")
local button=focus.SelectedObject;button.Activated:Fire();button.Activated:Fire();check(requested==1 and not button.Active,"one explicit retry, no duplicate")
attr("VoyageReturnAttempt",2);attr("VoyageReturnStatus","Returning");check(not button.Visible and requested==1,"server accepted returning disables retry")
attr("VoyageReturnStatus","Restored");check(handleR:GetGui()==nil and not props.VoyageMode,"restored tears down without faking menu mode")
handleR:Destroy()
print("V12 audited board/portrait/default/title/lobby/return UI:",n,"checks")
