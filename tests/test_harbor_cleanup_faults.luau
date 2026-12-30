-- Genuine local source behavior; no native Studio activation or game mutation.
local M=require("../src/overhaul_world/HarborMotion")
local S=require("../src/overhaul_world/HarborScenes")
local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local count=0;local function chk(v,m)count+=1;assert(v,m)end
-- One missing/streamed presentation effect cannot starve unrelated targets.
do
 local fx=M.effects(2);local draws,restores=0,0
 local failDraw=function()error("effect target disappeared")end
 local failRestore=function()restores+=1;error("target gone during restoration")end
 local function draw()draws+=1 end
 local function restore()restores+=1 end
 chk(fx.play("bad","shop",0,failDraw,failRestore,false),"bad effect fixture starts")
 chk(fx.play("good","arrival",0,draw,restore,false),"independent effect fixture starts")
 chk(pcall(fx.tick,.1),"failed application cannot escape tick")
 chk(draws==1 and restores==1,"healthy target advanced, failed target release attempted")
 chk(fx.play("new","focus",.1,draw,restore,false),"failed lease slot available again")
 chk(pcall(fx.clear),"all live targets clean up despite a callback failure")
 chk(restores==3,"both remaining effects restored")
 chk(fx.play("bad","shop",0,draw,failRestore,false),"restore-fault effect starts")
 chk(fx.play("good","shop",0,draw,restore,false),"second cleanup target starts")
 chk(pcall(fx.clear) and restores==5,"restore failure cannot prevent independent cleanup")
 chk(fx.play("one","arrival",0,draw,restore,false)and fx.play("two","arrival",0,draw,restore,false),"all effect leases released")
 chk(not fx.play("invalid","shop",0,true,restore,false),"invalid callback refused")
 chk(not fx.play("invalid","shop",0/0,draw,restore,false),"invalid clock refused")
 fx.clear()
end
-- A partially unavailable camera subject or cleanup adapter must never trap
-- the camera in scriptable mode after dismissal/fault.
do
 local backing={CFrame=rb.CFrame.new(),CameraSubject="character",CameraType="Custom"}
 local rejectSubject=false;local rejectSwitch=false
 local camera=setmetatable({},{
  __index=backing,
  __newindex=function(_,k,v)
   if k=="CameraSubject" and rejectSubject then error("streamed subject")end
   if k=="CameraType" and v=="Scriptable" and rejectSwitch then backing[k]=v;error("partial camera write")end
   backing[k]=v
  end,
 })
 local cameraFault=false;local validFault=false;local clearFault=false;local anchorFault=false
 local toasts,clears=0,0
 local adapter={camera=function()if cameraFault then error("camera replaced")end;return camera end,scriptable="Scriptable",
  valid=function()if validFault then error("owner no longer available")end;return true end,
  resolve=function()if anchorFault then error("streamed anchors")end;return rb.CFrame.new(1,2,3),rb.CFrame.new(4,5,6)end,
  clearSight=function()return true end,caption=function()end,inline=function()end,cue=function()end,
  toast=function()toasts+=1 end,clear=function()clears+=1;if clearFault then error("UI lost")end end}
 local h=S.new(adapter);local token=h.begin("Welcome",7,"actor",0,false)
 chk(token~=nil and backing.CameraType=="Scriptable","scene begins normally")
 chk(h.tick(token,1),"actual camera progresses")
 rejectSubject=true;clearFault=true
 local ok,done=pcall(h.skip,token)
 chk(ok and done,"cleanup callback and subject failures isolated")
 chk(backing.CameraType=="Custom"and backing.CFrame==rb.CFrame.new()and clears==1,"camera mode/pose restored even when subject/clear fails")
 rejectSubject=false;clearFault=false
 rejectSwitch=true
 chk(h.begin("Exhibit",7,"actor",2,false)==nil and backing.CameraType=="Custom","partial camera switch rolled back")
 chk(toasts==1,"failed begin falls back once")
 rejectSwitch=false;cameraFault=true
 chk(h.begin("Floor",7,"actor",3,false)==nil and toasts==2,"unavailable camera falls back without throwing")
 local inline=h.begin("Research",7,"actor",4,false)
 chk(inline~=nil and backing.CameraType=="Custom","inline research does not consult unavailable camera")
 chk(h.skip(inline),"inline released")
 cameraFault=false;validFault=true
 chk(h.begin("Habitat",7,"actor",6,false)==nil and backing.CameraType=="Custom","invalid owner callback cannot trap camera")
 validFault=false;anchorFault=true
 chk(h.begin("Habitat",7,"actor",7,false)==nil and toasts==3 and backing.CameraType=="Custom","missing anchors restore mode and fallback")
 h.close()
end
-- Actual VisitorPresentation with genuine engine-shaped Lune Instances;
-- a merchant source fault must not suppress independently visible body poses.
do
 local root=rb.Instance.new("Folder");local names={};local cache={}
 for _,path in ipairs(fs.readDir("src/overhaul_world"))do if path:match("%.luau$")then local key=path:gsub("%.luau$","");names[key]=key end end
 local function load(key)
  if cache[key]then return cache[key]end
  local env={script={Parent=names},require=load,workspace=root,game={GetService=function()return root end},Instance=rb.Instance,Enum=rb.Enum,Vector3=rb.Vector3,Vector2=rb.Vector2,CFrame=rb.CFrame,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim}
  local value=luau.load(fs.readFile("src/overhaul_world/"..key..".luau"),{environment=env})();cache[key]=value;return value
 end
 local V=load("VisitorPresentation")
 local actor=rb.Instance.new("Model");actor.Name="Merchant";actor.Parent=root
 local body=rb.Instance.new("Part");body.Parent=actor
 local joints={}
 for _,name in ipairs({"Neck","Waist","RightShoulder","RightElbow"})do local j=rb.Instance.new("Motor6D");j.Name=name;j.Transform=rb.CFrame.new();j.Parent=body;joints[name]=j end
 local chat={};local fail=false;local providerReads=0;local reduced=false;local reducedReads=0
 local p=V.new({staffProvider=function()providerReads+=1;if fail then error("merchant streamed")end;return actor,chat end,
  reducedMotion=function()reducedReads+=1;return reduced end})
 chk(pcall(function()p:ApplyPoses()end) and p.staff and p.staff.clip=="listen","missing initial merchant Motion uses a valid rest pose")
 chk(reducedReads==1,"one reduced-motion read per active pose pass")
 chat.Motion="greet";p:ApplyPoses();p.elapsed=.65;p:ApplyPoses()
 chk(joints.RightShoulder.Transform~=rb.CFrame.new(),"normal greeting remains animated")
 local independent=rb.Instance.new("Motor6D");independent.Name="LeftHip";independent.Parent=body;independent.Transform=rb.CFrame.new()
 p.visibleCount=1;p.pool[1]={active=true,sample={Walking=true,Inspect=false},stateTime=.3,joints={LeftHip=independent},poseBuffer={},model=actor}
 fail=true;p:ApplyPoses()
 chk(p.staff==nil and joints.RightShoulder.Transform==rb.CFrame.new(),"provider loss restores merchant rest")
 chk(independent.Transform~=rb.CFrame.new(),"unrelated visitor continues walking through staff failure")
 fail=false;reduced=true;local before=providerReads;p:ApplyPoses()
 chk(providerReads==before,"reduced-motion pass avoids unnecessary merchant provider work")
 p.pool={};p.visibleCount=0;root:Destroy()
end
print("Harbor fault cleanup + independent visitor poses:",count,"checks")
