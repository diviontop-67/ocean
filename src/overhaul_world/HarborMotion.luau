--!nonstrict
-- Original R15 local-space pose studies. Method credit: fwjelaa, FWJ STUDIOS.
-- Reuse a caller-owned pose buffer. Angles in radians, no root translation.
local Motion={Clips={}}
local function register(key,frames,loop,layer,beat,marker)
 Motion.Clips[key]={Key=key,FPS=30,First=0,Last=frames,Duration=frames/30,Loop=loop,
  Rig=if layer=="Effect" then "Presentation" else "R15",Layer=layer,
  Priority=if layer=="Body" then 1 else 2,BlendIn=.12,BlendOut=.16,
  Events={{0,"start"},{beat,marker},{frames,"end"}},Reduced=if layer=="Effect" then "static" else "rest",
  Source="Original HarborMotion",Native="Unverified"}
end
register("idle",96,true,"Body",46,"inhale")
register("walk",24,true,"Body",12,"right plant")
register("brisk",18,true,"Body",9,"right plant")
register("start",12,false,"Body",4,"transfer")
register("stop",15,false,"Body",8,"settle")
register("look",75,false,"Upper",42,"turn right")
register("wave",51,false,"Upper",20,"wave")
register("point",48,false,"Upper",18,"indicate")
-- Individual timing and pose targets. Positive shoulder pitch raises the arm.
-- frames, emphasis, chest pitch, gaze yaw, shoulder, elbow, outward roll
local acting={
 reception={54,19,-.04,.12,1.78,-.84,.45},
 beckon={45,24,.055,-.06,.92,-.52,.31},
 listen={87,49,-.015,.09,.05,-.14,.04},
 study={78,38,-.05,-.3,.68,-1.25,.22},
 lean={72,32,-.16,.21,.14,-.32,.12},
 delight={42,15,.12,.13,1.05,-1.05,.31},
 showFish={63,26,-.06,-.44,1.48,-.19,.22},
 inspect={81,37,-.08,.08,.75,-1.05,.17},
 acknowledge={39,16,-.035,.07,1.02,-.31,.09},
 celebrate={57,22,.09,.14,2.33,-.41,.49},
}
for key,data in pairs(acting) do
 register(key,data[1],key=="listen","Upper",data[2],"accent")
 Motion.Clips[key].Batch="B"
end
register("tankLight",30,false,"Effect",21,"warm")
register("unlock",18,false,"Effect",12,"visible")
register("arrival",15,false,"Effect",10,"settle")
register("coins",16,false,"Effect",6,"count")
register("discovery",14,false,"Effect",5,"accent")
register("lift",21,false,"Effect",9,"chime")
register("focus",4,false,"Effect",2,"outline")
register("shop",6,false,"Effect",4,"ready")
local function ease(t)
 t=math.clamp(t,0,1)
 return t*t*(3-2*t)
end
local function arc(t,inEnd,outStart)
 return ease(t/inEnd)*ease((1-t)/(1-outStart))
end
function Motion.sample(key,time,out,reduced)
 local clip=Motion.Clips[key]
 table.clear(out)
 if not clip or type(time)~="number" or time~=time or math.abs(time)>1e8 then return false end
 local u=if clip.Loop then time/clip.Duration%1 else math.clamp(time/clip.Duration,0,1)
 local a=u*math.pi*2
 local weight=arc(u,.32,.66)
 if reduced then return true end
 if clip.Layer=="Effect" then
  local v=ease(u)
  out.Alpha=1;out.Scale=1;out.Offset=0
  if key=="tankLight" then out.Intensity=.25+.75*v;out.Alpha=out.Intensity
  elseif key=="unlock" then out.Alpha=v;out.Scale=.96+.04*v
  elseif key=="arrival" then out.Alpha=.35+.65*v;out.Offset=14*(1-v)
  elseif key=="coins" then out.Count=1-(1-u)^3;out.Scale=1+.07*arc(u,.36,.4);out.Sparkle=weight
  elseif key=="discovery" then out.Scale=1+.055*arc(u,.34,.38)
  elseif key=="lift" then out.Intensity=arc(u,.42,.55);out.Alpha=.6+.4*out.Intensity
  elseif key=="focus" then out.Scale=1+.025*v;out.Outline=v
  elseif key=="shop" then out.Offset=18*(1-v);out.Alpha=.74+.26*v end
 elseif key=="idle" then
  out.WaistX=.022*math.sin(a);out.WaistZ=.025*math.sin(a-.6)
  out.NeckX=-.015*math.sin(a-.25);out.RightElbow=-.07-.03*math.cos(a)
 elseif key=="walk" or key=="brisk" or key=="start" or key=="stop" then
  local fast=key=="brisk"
  local w=if key=="start" then ease(u) elseif key=="stop" then 1-ease(u) else 1
  if key=="start" then a=math.pi*(u-1) elseif key=="stop" then a=math.pi*u end
  local swing=math.cos(a)*w
  local stride=if fast then .64 else .44
  out.LeftHip=stride*swing;out.RightHip=-out.LeftHip
  out.LeftKnee=math.max(0,-math.sin(a))^2*w*(if fast then .96 else .57)
  out.RightKnee=math.max(0,math.sin(a))^2*w*(if fast then .96 else .57)
  out.LeftAnkle=-.18*swing-.34*out.LeftKnee;out.RightAnkle=.18*swing-.34*out.RightKnee
  out.RightShoulder=.78*stride*math.cos(a-.12)*w;out.LeftShoulder=-out.RightShoulder
  out.LeftElbow=-(if fast then .88 else .18)*w-.06*swing
  out.RightElbow=out.LeftElbow+.12*swing
  out.WaistY=.085*swing;out.WaistZ=.035*math.sin(a)*w
  out.WaistX=-(if fast then .14 else .035)*w-.05*weight*(if key=="start" or key=="stop" then 1 else 0)
 elseif acting[key] then
  local d=acting[key]
  local peak=d[2]/d[1]
  local reach=arc(u,peak,.74)
  local lead=arc(u,peak*.72,.8)
  local settle=arc(u,peak+.1,.78)
  out.WaistX=d[3]*reach+.035*arc(u,.09,.12)*(1-ease(u/.3))
  out.NeckY=d[4]*lead;out.NeckX=-.06*lead
  out.RightShoulder=d[5]*reach;out.RightElbow=d[6]*settle;out.RightRoll=d[7]*lead
  if key=="reception" then out.RightRoll+=.23*math.sin(a*3)*reach
  elseif key=="beckon" then out.RightElbow-=.61*reach*math.sin(a*2)^2
  elseif key=="listen" or key=="acknowledge" then out.NeckX-=.19*arc(u,peak,peak+.04)*ease((1-u)/.35)
  elseif key=="study" then out.NeckX-=.21*settle
  elseif key=="lean" then out.NeckX+=.09*reach
  elseif key=="showFish" then out.NeckY+=.86*ease((u-.5)/.18)*lead
  elseif key=="celebrate" or key=="inspect" or key=="delight" then
   out.LeftShoulder=d[5]*.94*settle;out.LeftElbow=d[6]*lead;out.LeftRoll=-d[7]*reach
   out.NeckX+=(if key=="inspect" then -.29 else .18)*lead
  end
 elseif key=="look" then
  out.NeckY=(.53-1.04*ease((u-.4)/.22))*arc(u,.2,.77)
  out.WaistY=.23*out.NeckY
 elseif key=="wave" then
  out.RightShoulder=1.95*weight;out.RightRoll=(.62+.26*math.sin(3*a))*arc(u,.37,.68)
  out.RightElbow=-.84*arc(u,.28,.74);out.WaistZ=-.09*weight
 elseif key=="point" then
  out.RightShoulder=1.47*weight;out.RightRoll=.19*weight
  out.RightElbow=-.56*arc(u,.21,.38)*(1-.85*ease((u-.24)/.18))
  out.NeckY=-.33*arc(u,.21,.72);out.WaistY=-.13*weight
 end
 return true
end
-- Bind only after the caller has confirmed a visible local target.
-- One channel per target. Finish and cancellation restore through the same adapter.
function Motion.effects(limit)
 local active,count={},0
 local capacity=if type(limit)=="number" and limit==limit and limit>=0 and limit<math.huge then math.floor(limit) else 0
 local function cancel(target)
  local slot=active[target]
  if not slot then return false end
  -- Remove the lease before invoking a local adapter. A failed restoration
  -- must not prevent other targets from ticking or releasing.
  active[target]=nil;count-=1
  local ok=pcall(slot.Restore,target);return ok
 end
 local function play(target,key,now,apply,restore,reduced,reverse)
  local c=Motion.Clips[key]
  if not target or not c or c.Layer~="Effect" or type(now)~="number" or now~=now or math.abs(now)==math.huge or type(apply)~="function" or type(restore)~="function" then return false end
  if reduced or (not active[target] and count>=capacity)then return false end
  cancel(target)
  if count>=capacity or active[target]then return false end
  active[target]={Key=key,At=now,Apply=apply,Restore=restore,Reverse=reverse,Pose={}}
  count+=1
  return true
 end
 local function tick(now)
  if type(now)~="number" or now~=now or math.abs(now)==math.huge then return end
  for target,slot in pairs(active) do
   local duration=Motion.Clips[slot.Key].Duration
   local t=math.clamp(now-slot.At,0,duration)
   Motion.sample(slot.Key,if slot.Reverse then duration-t else t,slot.Pose,false)
   local ok,playing=pcall(slot.Apply,target,slot.Pose)
   -- A callback may cancel/replace its own lease; never release the new one.
   if active[target]==slot and (not ok or playing==false or t>=duration) then cancel(target) end
  end
 end
 return {play=play,tick=tick,cancel=cancel,clear=function()for target in pairs(active)do cancel(target)end end}
end
function Motion.new(rig)
 if rig~="R15" then return nil end
 return {Base="idle",Started=0,Pose={},Overlay={}}
end
function Motion.play(s,key,now)
 local clip=Motion.Clips[key]
 if not clip or clip.Rig~="R15" or s.Closed then return false end
 if clip.Layer=="Upper" then
  if s.Action~=key then s.Action=key;s.At=now end
 elseif s.Base~=key then s.Base=key;s.Started=now end
 return true
end
function Motion.step(s,now,reduced)
 if s.Closed then return nil end
 if s.Base=="start" or s.Base=="stop" then
  local finish=s.Started+Motion.Clips[s.Base].Duration
  if now>=finish then Motion.play(s,if s.Base=="start" then "walk" else "idle",finish) end
 end
 Motion.sample(s.Base,now-s.Started,s.Pose,reduced)
 if s.Action then
  local time=now-s.At
  if time>=Motion.Clips[s.Action].Duration then s.Action=nil
  else
   Motion.sample(s.Action,time,s.Overlay,reduced)
   local blend=arc(time/Motion.Clips[s.Action].Duration,.15,.8)
   for k,v in pairs(s.Overlay) do s.Pose[k]=(s.Pose[k] or 0)*(1-blend)+v*blend end
  end
 end
 return s.Pose
end
function Motion.close(s)
 s.Closed=true;s.Action=nil;table.clear(s.Pose);table.clear(s.Overlay)
end
return Motion
