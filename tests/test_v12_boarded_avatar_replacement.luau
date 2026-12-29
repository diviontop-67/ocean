-- Actual boarding, owned pilot record, fixed-step recall and focus restoration.
-- Engine signals/instances are represented by six isolated players; no Studio claim.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local C=require("../src/submarine/SubmarineConfig")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local Service=require("../src/submarine/SubmarineSessionService")
local t=100
local players={}
local function newAvatar()
 local char={Parent=true}
 local root={Parent=char,Position=Vector3.zero,Anchored=false,Transparency=0,CanCollide=true,CanTouch=true,CanQuery=true}
 root.AssemblyRootPart=root
 function root:IsA(class)return class=="BasePart"end
 function root:IsDescendantOf(parent)return parent==char end
 local hum={Parent=char,Health=100,WalkSpeed=16,JumpPower=50,JumpHeight=7,AutoRotate=true}
 function char:FindFirstChild(key)return if key=="HumanoidRootPart"then root else nil end
 function char:FindFirstChildOfClass(key)return if key=="Humanoid"then hum else nil end
 function char:GetDescendants()return {root} end
 char.DescendantAdded={Connect=function()return {Disconnect=function()end}end}
 return char,root,hum
end
local point={Position=Vector3.zero,IsA=function(_,what)return what=="BasePart"end}
local world={FindFirstChild=function(_,name)return if name=="BoardingPoint"then point else nil end}
local a=setmetatable({World=world,Workspace={StreamingEnabled=true},Avatars={},AllowFallback=true,PlayerForUid=function(uid)return players[uid]end},Adapter)
local oldFocus={IsDescendantOf=function(_,parent)return parent==a.Workspace end}
local svc=Service.new({Now=function()return t end,WorldSessionId="pilot-life",
 DockPose=function()return CFrame.new(185,-10,-48)end,RegionAt=function()return {Id="Fresh",WaterType="Freshwater"}end,
 CreateVehicle=function()local model={};return {Root={Parent=model},Model=model}end,MoveVehicle=function()return true end,DestroyVehicle=function()end,
 CurrentAdmission=function(uid)return players[uid]~=nil end,OwnsFrame=function()return true end,FilterMotion=function(_,_,_,s)return s end,
 CanBoard=function(uid,_,_,_,handle)return a:CanBoard(uid,handle)end,OnBoard=function(uid,handle)return a:OnBoard(uid,handle)end,
 OnExit=function(uid,handle,state,reason)a:OnExit(uid,handle,state,reason)end,IsLiving=function(uid)return a:IsLiving(uid)end})
for uid=1,6 do
 local char=newAvatar();players[uid]={Character=char,ReplicationFocus=oldFocus}
 assert(svc:Admit(uid,{Generation=1,PlotId=C.PlotIds[uid]},"GUPPY-01"))
 assert(svc:HandleAction(uid,{Generation=svc:GetState(uid).Generation,RequestId=1,Action="Board"}))
 assert(svc:GetState(uid).Phase=="Flight"and a:IsLiving(uid))
end
-- Two healthy characters can swap without a fixed-step sample of a dead one.
local replacement,newRoot,newHum=newAvatar();players[2].Character=replacement
t+=C.FixedStep;svc:Step(C.FixedStep)
assert(svc:GetState(2).Phase=="Docked"and a.Avatars[2]==nil,"new healthy avatar is not the boarded pilot")
assert(players[2].ReplicationFocus==oldFocus and not newRoot.Anchored and newRoot.Transparency==0 and newHum.WalkSpeed==16,"old focus restored without changing replacement avatar")
for uid=1,6 do if uid~=2 then
 assert(svc:GetState(uid).Phase=="Flight"and a.Avatars[uid] and players[uid].ReplicationFocus~=oldFocus,"remaining five pilots unaffected")
end end
print("PASS: six owners; a living replacement avatar recalls only its own carrier")
