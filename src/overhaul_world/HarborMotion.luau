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
local function ease(t)
 t=math.clamp(t,0,1)
 return t*t*(3-2*t)
end
local function arc(t,inEnd,outStart)
 return ease(t/inEnd)*ease((1-t)/(1-outStart))
end
function Motion.sample(key,time,out,reduced)
 local clip=Motion.Clips[key]
 if not clip or type(time)~="number" or time~=time or math.abs(time)>1e8 then return false end
 table.clear(out)
 local u=if clip.Loop then time/clip.Duration%1 else math.clamp(time/clip.Duration,0,1)
 local a=u*math.pi*2
 local weight=arc(u,.32,.66)
 if reduced then return true end
 if key=="idle" then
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
