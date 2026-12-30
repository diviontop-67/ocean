--!nonstrict
-- Shots use vetted, owner-scoped CFrames supplied by the world adapter.
-- No teleport, remote, actor movement, input capture or global GUI changes.
local S={Shots={
 Welcome={Duration=8,From="IslandWide",To="BoardingView",Actor="Guide",Gesture="wave",At=2.2,Until=5.8,Text="Welcome! Your sub is ready.",Sound="Greeting"},
 Exhibit={Duration=3,From="FishClose",To="TankWide",Actor="VisibleFish",At=.35,Until=2.6,Text="Your first fish is home!",Sound="Exhibit"},
 Floor={Duration=4,From="LiftEntry",To="NewSign",At=.6,Until=3.5,Text="A new floor is open!",Sound="Lift"},
 Habitat={Duration=6,From="TunnelEntry",To="OverheadGlass",At=1,Until=5,Text="Look up at the fish!",Sound="Water"},
 Research={Duration=2.5,From="Journal",To="Specimen",At=.15,Until=2.3,Text="Discovery recorded!",Sound="Discovery",Inline=true},
}}
local function smooth(t)
 t=math.clamp(t,0,1)
 return t*t*(3-2*t)
end
function S.sample(key,t)
 local shot=S.Shots[key]
 local u=t/shot.Duration
 return smooth((u-.06)/.71),smooth((u-.8)/.2),if t>=shot.At and t<shot.Until then shot.Text else nil
end
function S.new(adapter)
 local current,seen=nil,{}
 local function stop(token)
  if not current or token and current~=token then return false end
  local old=current;current=nil
  if old.Camera then
   old.Camera.CFrame=old.Start
   old.Camera.CameraSubject=old.Subject
   old.Camera.CameraType=old.Mode
  end
  adapter.clear(old.Key)
  return true
 end
 local function update(token,now)
  if not current or token~=current then return false end
  local s=current;local def=S.Shots[s.Key]
  local elapsed=now-s.At
  if elapsed<0 or elapsed>=def.Duration or not adapter.valid(s.Owner,s.Character)
   or s.Camera and adapter.camera()~=s.Camera then stop(s);return false end
  local a,b=adapter.resolve(def,s.Owner)
  if not a or not b then stop(s);return false end
  local travel,back,text=S.sample(s.Key,elapsed)
  if s.Camera then
   local pose=a:Lerp(b,travel):Lerp(s.Start,back)
   if not adapter.clearSight(pose,def) then stop(s);return false end
   s.Camera.CFrame=pose
  else adapter.inline(travel,back) end
  if s.Caption~=text then s.Caption=text;adapter.caption(text) end
  if not s.Cued and elapsed>=def.At and elapsed<def.Until then
   s.Cued=true;adapter.cue(def.Sound,def.Actor,def.Gesture)
  end
  return true
 end
 local function tick(token,now)
  local ok,playing=pcall(update,token,now)
  if not ok then stop(token);return false end
  return playing
 end
 local function begin(key,owner,character,now,reduced)
  local d=S.Shots[key]
  if not d or seen[key] or not adapter.valid(owner,character) then return nil end
  stop()
  seen[key]=true
  local token={Key=key,Owner=owner,Character=character,At=now}
  local cam=adapter.camera()
  if reduced or not cam and not d.Inline then adapter.toast(d.Text);return nil end
  if not d.Inline then
   token.Camera=cam;token.Mode=cam.CameraType;token.Subject=cam.CameraSubject;token.Start=cam.CFrame
   cam.CameraType=adapter.scriptable
  end
  current=token
  if not tick(token,now) then adapter.toast(d.Text);return nil end
  return token
 end
 return {begin=begin,tick=tick,skip=stop,close=function()stop();table.clear(seen)end}
end
return S
