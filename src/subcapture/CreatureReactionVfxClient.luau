--!nonstrict
-- Pooled native cosmetic encounter tells/reactions. No weapons, hit decision,
-- damage, capture authority, local remote or guessed position. Geometry
-- uses exact accepted state and bounded, non-strobing effect curves.
local RS=game:GetService("ReplicatedStorage")
local Rules=require(RS:WaitForChild("SubcaptureShared"):WaitForChild("CreatureReactionVfxRules"))
local FX={};FX.__index=FX
local C={Amber=Color3.fromRGB(241,153,71),Hot=Color3.fromRGB(255,229,177),Dark=Color3.fromRGB(119,73,50),Cyan=Color3.fromRGB(83,224,215),Mint=Color3.fromRGB(165,248,218),Deep=Color3.fromRGB(31,129,141),Violet=Color3.fromRGB(163,166,239),Silt=Color3.fromRGB(145,122,79),SiltDark=Color3.fromRGB(96,82,58),Gold=Color3.fromRGB(242,196,100)}
local function part(folder)
 local p=Instance.new("Part");p.Name="CreatureCue";p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false;p.Material=Enum.Material.Neon;p.Size=Vector3.one*.03;p.Transparency=1;p.Parent=folder;return p
end
local function create(folder)local s={Parts={},Sprites={},Used=0,LastUsed=0};for i=1,Rules.Budget.PartsPerSet do s.Parts[i]=part(folder)end;return s end
local function disableSprite(s,p)local sprite=s.Sprites[p];if sprite then sprite.Gui.Enabled=false end end
local function hidePart(s,p)p.Transparency=1;disableSprite(s,p)end
local function nextPart(s)s.Used+=1;local p=s.Parts[s.Used];if p then disableSprite(s,p)end;return p end
local function finish(s)
 for i=s.Used+1,s.LastUsed do hidePart(s,s.Parts[i])end;s.LastUsed=math.min(s.Used,#s.Parts)
end
local function hide(s)for i=1,s.LastUsed do hidePart(s,s.Parts[i])end;s.Used=0;s.LastUsed=0 end
local function line(s,a,b,w,color,opacity)
 if not Rules.Vector(a)or not Rules.Vector(b)then return end;local d=b-a
 if d.Magnitude<.015 or opacity<=.016 then return end
 local p=nextPart(s);if not p then return end
 local up=math.abs(d.Unit:Dot(Vector3.yAxis))>.94 and Vector3.xAxis or Vector3.yAxis
 p.Shape=Enum.PartType.Block;p.Material=Enum.Material.Neon;p.Size=Vector3.new(w,w,d.Magnitude);p.CFrame=CFrame.lookAt((a+b)*.5,b,up);p.Color=color;p.Transparency=1-math.clamp(opacity,0,.92)
end
local function sphere(s,p0,size,color,opacity,neon)
 if not Rules.Vector(p0)or not Rules.Vector(size)or math.min(size.X,size.Y,size.Z)<.025 or opacity<=.016 then return end
 local p=nextPart(s);if not p then return end;p.Shape=Enum.PartType.Ball;p.Material=if neon==false then Enum.Material.SmoothPlastic else Enum.Material.Neon;p.Size=size;p.CFrame=CFrame.new(p0);p.Color=color;p.Transparency=1-math.clamp(opacity,0,.87);return p
end
local atlasNames={Ripple="FX_CreatureWarningRipple",Silt="FX_CreatureSiltWake",Receipt="FX_CaptureSecuredGlint"}
local function verified(reg,name)
 local x=reg and reg:FindFirstChild(name)
 if not x or x:GetAttribute("TT_VerifiedVFX")~=true or not(x:IsA("Texture")or x:IsA("Decal")or x:IsA("ParticleEmitter"))then return nil end
 local id=x.Texture;return if type(id)=="string"and id:match("^rbxassetid://%d+$")then id else nil
end
local function chooseTexture(s,key)
 local t=s.Textures and s.Textures[key];if not t then return nil,nil end
 if s.StaticTexture then if t.Static then return t.Static,false elseif t.Atlas then return t.Atlas,true end end
 if t.Atlas then return t.Atlas,true end;if t.Static then return t.Static,false end
 return nil,nil
end
local function sprite(s,p,key,progress,size,color,opacity)
 if not p then return false end;local id,atlas=chooseTexture(s,key);if not id then return false end
 local state=s.Sprites[p]
 if not state then
  local gui=Instance.new("BillboardGui");gui.Name="VerifiedCreatureSprite";gui.Adornee=p;gui.AlwaysOnTop=false;gui.LightInfluence=0;gui.MaxDistance=s.Giant and 115 or 75;gui.Parent=p
  local img=Instance.new("ImageLabel");img.Name="Frame";img.BackgroundTransparency=1;img.Size=UDim2.fromScale(1,1);img.Parent=gui
  state={Gui=gui,Image=img};s.Sprites[p]=state
 end
 local gui,img=state.Gui,state.Image;gui.Size=UDim2.fromScale(size,size);gui.Enabled=true;gui.MaxDistance=s.Giant and 115 or 75
 img.Image=id;img.ImageColor3=color;img.ImageTransparency=1-math.clamp(opacity,0,.82)
 if atlas then
  local i=if s.StaticTexture then(key=="Receipt"and 6 or 7)else math.clamp(math.floor(progress*16),0,15)
  img.ImageRectSize=Vector2.new(128,128);img.ImageRectOffset=Vector2.new((i%4)*128,math.floor(i/4)*128)
 else img.ImageRectSize=Vector2.zero;img.ImageRectOffset=Vector2.zero end
 p.Transparency=1;return true
end
local function arc(s,center,a,b,r,minAngle,maxAngle,n,w,color,op,accent,dashed)
 if r<.03 then return end;local step=(maxAngle-minAngle)/n
 for i=1,n do
  local trim=dashed and step*.12 or 0
  local p1=Rules.PointOnArc(center,a,b,r,minAngle+(i-1)*step+trim);local p2=Rules.PointOnArc(center,a,b,r,minAngle+i*step-trim)
  line(s,p1,p2,w,accent and i%4==0 and accent or color,op)
 end
end
local function chevron(s,p,dir,side,size,w,opacity)
 local tip=p+dir*size*.4;line(s,p-dir*size*.38+side*size*.42,tip,w,C.Amber,opacity);line(s,p-dir*size*.38-side*size*.42,tip,w,C.Hot,opacity*.87)
end
local function wake(s,r,progress,reduced,mobile,palette)
 local vel=r.Velocity;local speed=vel.Magnitude;if speed<.3 then return end
 local forward,side,up=Rules.Basis(vel);local len=math.clamp(r.Length*.46+speed*.055,1.25,r.Giant and 9 or 4.8)
 local back=r.Position-forward*math.min(r.Length*.40,r.Giant and 11 or 2.1)
 local count=(mobile or reduced)and 2 or 4;local alpha=.54*(1-.54*progress)
 for i=1,count do
  local k=(i-(count+1)/2)*math.min(.26,r.Length*.067);local ori=back+side*k+up*.15*math.sin(i*1.9)
  line(s,ori,ori-forward*len*(.76+.17*(i%3)),i%2==0 and .065 or .105,palette,alpha*(i%2==0 and .70 or 1))
 end
 if not reduced then sphere(s,back-forward*len*.35,Vector3.one*math.clamp(r.Length*.085,.13,.46),C.Mint,.29*alpha)end
end
local function radial(s,r,mobile,reduced)
 local g=r.Progress;local active=r.Mode=="ACTIVE"
 local radius=r.Radius;local w=math.clamp(.10+radius*.021,.14,.41)
 if active and r.Kind=="MudBurst"and r.FrontRadius~=nil then
  -- Actual accepted expanding front and prior sample only. Never use
  -- local elapsed fraction to depict a damage wave beyond server geometry.
  arc(s,r.Origin,Vector3.xAxis,Vector3.zAxis,radius,-math.pi,math.pi,8,w*.52,C.Amber,.30,C.Hot,true)
  local front=r.FrontRadius;local prior=r.PriorRadius
  if front>.05 then
   arc(s,r.Origin,Vector3.xAxis,Vector3.zAxis,front,-math.pi,math.pi,8,w,C.Gold,.82,C.Hot,false)
   arc(s,r.Origin,Vector3.xAxis,Vector3.yAxis,front,-math.pi,math.pi,4,w*.66,C.Silt,.50,nil,true)
  end
  -- The prior-to-current slab is deliberately not an opaque volume. No
  -- cloud beyond the true accepted front or full-screen murk.
  if not reduced and prior and front>.35 and front-prior>.04 and s.Used<Rules.Budget.PartsPerSet then
   local rr=(front+prior)*.5;local scale=math.min(.65,math.max(.10,radius*.04),front*.12)
   for _,sign in ipairs({-1,1})do
    local p0=r.Origin+Vector3.new(rr*.94*sign,math.min(.18,front*.10),rr*.10)
    local p=sphere(s,p0,Vector3.one*scale,C.Silt,.32,false)
    sprite(s,p,"Silt",g,scale*1.55,C.Silt,.48)
   end
  end
 elseif active then
  -- Outer fixed warning boundary remains legible, and the travelling water
  -- ring expands INSIDE it. Separate moving wave instead of an opaque ball.
  arc(s,r.Origin,Vector3.xAxis,Vector3.zAxis,radius,-math.pi,math.pi,mobile and 8 or 10,w*.67,C.Amber,.61*(1-.35*g),C.Hot,true)
  if not reduced then
   local inner=math.max(.06,radius*math.sqrt(math.clamp(g,.02,1)))
   arc(s,r.Origin,Vector3.xAxis,Vector3.zAxis,inner,-math.pi,math.pi,mobile and 8 or 10,w*1.08,r.Kind=="MudBurst"and C.Gold or C.Hot,.86*(1-.68*g),C.Hot,false)
   -- Two localized puffs/glints; no giant obscuring solid and no per-frame
   -- emitter creation. Puffs occupy only the actual accepted effect volume.
   for i=1,2 do
    local a=i*2.7;local p0=r.Origin+Vector3.new(math.cos(a),.30+.18*i,math.sin(a)).Unit*radius*.84*g
    local scale=math.clamp(radius*.15,0.27,1.6)*(1+.30*g)
    local p=sphere(s,p0,Vector3.one*scale,r.Kind=="MudBurst"and C.Silt or C.Hot,.40*(1-g),r.Kind~="MudBurst")
    if r.Kind=="MudBurst"then sprite(s,p,"Silt",g,scale*1.6,C.Silt,.76*(1-g))end
   end
  else
   arc(s,r.Origin,Vector3.xAxis,Vector3.yAxis,radius,-math.pi,math.pi,6,w*.62,C.Amber,.42,nil,true)
  end
 else
  local h=(mobile or reduced)and 10 or 12;local v=(mobile or reduced)and 6 or 8
  local opacity=.70+.16*Rules.Smooth(g)
  -- Two orthogonal actual great-circle arcs communicate spherical not flat
  -- danger range, exact server radius, no fill obscuring fish silhouettes.
  arc(s,r.Origin,Vector3.xAxis,Vector3.zAxis,radius,-math.pi,math.pi,h,w,C.Amber,opacity,C.Hot,true)
  arc(s,r.Origin,Vector3.xAxis,Vector3.yAxis,radius,-math.pi,math.pi,v,w*.67,C.Amber,opacity*.70,C.Hot,true)
  if not reduced then
   -- Optional verified soft ripple remains well INSIDE exact native solid
   -- boundary; when unavailable, two small native anticipatory nodes.
   if chooseTexture(s,"Ripple")then
    local p=sphere(s,r.Origin,Vector3.one*.04,C.Hot,.08);sprite(s,p,"Ripple",g,radius*.88,C.Hot,.48)
   else
    for i=1,2 do local a=math.pi*(i-1)+math.pi*g;local p0=Rules.PointOnArc(r.Origin,Vector3.xAxis,Vector3.zAxis,radius,a);sphere(s,p0,Vector3.one*w*1.7,C.Hot,.57)end
   end
  end
 end
end
local function sweep(s,r,mobile,reduced)
 local f,side,up=Rules.Basis(r.Direction);local g=r.Progress;local active=r.Mode=="ACTIVE"
 local n=(mobile or reduced)and 10 or 14;local w=math.clamp(r.Radius*.025,.13,.43)
 if r.VerticalHalf then
  -- Exact horizontal frontal half-disc extruded across its server slab;
  -- no spherical visual pretending to be a vertical sweep. The two thin
  -- contour arcs, diameters and uprights communicate the actual extent.
  f=Vector3.new(f.X,0,f.Z).Unit;side=f:Cross(Vector3.yAxis).Unit
  local y=Vector3.yAxis*r.VerticalHalf;local upper=r.Origin+y;local lower=r.Origin-y
  local segments=(mobile or reduced)and 6 or 8;local op=active and .78*(1-.28*g)or .79
  for _,center in ipairs({upper,lower})do
   arc(s,center,f,side,r.Radius,-math.pi*.5,math.pi*.5,segments,w,C.Amber,op,C.Hot,not active)
   line(s,center-side*r.Radius,center+side*r.Radius,w*.56,C.Amber,op*.60)
  end
  for _,dir in ipairs({side,-side,f})do line(s,lower+dir*r.Radius,upper+dir*r.Radius,w*.63,C.Hot,op*.68)end
  return
 end
 -- Legacy spherical field requires the old actual spherical geometry.
 arc(s,r.Origin,f,side,r.Radius,-math.pi*.5,math.pi*.5,n,w,C.Amber,active and .76*(1-.39*g)or .82,C.Hot,not active)
 arc(s,r.Origin,f,up,r.Radius,-math.pi*.5,math.pi*.5,mobile and 4 or 6,w*.67,C.Amber,active and .55*(1-.5*g)or .59,nil,true)
 if not reduced and active then
  local rr=r.Radius*(.80+.20*Rules.Smooth(g));local a=-math.pi*.5+math.pi*g
  arc(s,r.Origin,f,side,rr,math.max(-math.pi*.5,a-.34),math.min(math.pi*.5,a+.34),2,w*1.30,C.Hot,.91*(1-.44*g),nil,false)
 end
end
local function warnPath(s,r,mobile,reduced)
 local delta=r.Target-r.Origin;local length=delta.Magnitude;if length<.05 then return end
 local dir,side=Rules.Basis(delta);local g=r.Progress;local n=mobile and 2 or 3;local w=.083+(r.Giant and .16 or 0)
 local size=math.clamp(length*(r.Giant and .19 or .12),.48,r.Giant and 2.5 or 1.25)
 for i=1,n do
  local at=i/(n+1);chevron(s,r.Origin:Lerp(r.Target,at),dir,side,size,w,.60+.18*Rules.Smooth(g))
 end
 -- Short broken centre guides, not a solid beam covering a fish.
 for i=1,3 do local a=(i-1)/3+.025;line(s,r.Origin:Lerp(r.Target,a),r.Origin:Lerp(r.Target,a+.13),w*.58,C.Dark,.44)end
 if not reduced and r.Kind=="Ranged"then
  sphere(s,r.Origin+dir*.2,Vector3.one*.28,C.Violet,.40+.12*g)
 end
end
local function ranged(s,r,mobile,reduced)
 local delta=r.Target-r.Origin;if delta.Magnitude<.05 then return end
 local dir=delta.Unit;local pos=r.Origin:Lerp(r.Target,r.Progress)
 local length=math.min(delta.Magnitude*r.Progress,mobile and 2.2 or 3.7)
 -- A small luminescent fish flick at actual accepted interpolated position.
 line(s,pos-dir*length,pos,.09,C.Violet,.65*(1-.15*r.Progress));line(s,pos-dir*math.min(.85,length),pos,.045,C.Mint,.84)
 sphere(s,pos,Vector3.one*.40,C.Violet,.34);sphere(s,pos,Vector3.one*.18,C.Hot,.87)
 if not reduced then sphere(s,pos-dir*math.min(length,.55),Vector3.one*.12,C.Mint,.40)end
end
local function held(s,r,now,reduced)
 if not Rules.Vector(r.Latch) then return end
 local a=r.Origin or r.Position;local b=r.Latch;local d=b-a;if d.Magnitude<.08 then return end
 -- Confirmed hold only. Endpoint is exact currently present carrier
 -- collision surface, not a predicted successful latch or hull-centre line.
 local w=r.Giant and .21 or .13;line(s,a,b,w,C.Dark,.68);line(s,a,b,w*.48,C.Gold,.83)
 if not reduced then
  for i=1,2 do
   local q=(now*.90+i*.49)%1;local p=a:Lerp(b,q);local half=math.min(.30,d.Magnitude*.05)
   line(s,p-d.Unit*half,p+d.Unit*half,w*.80,C.Hot,.60)
  end
 end
 if r.Giant and r.Beat then
  -- Native model lacks a certified moving mouth joint. Mark the actual
  -- accepted hold contact, not a guessed bite point or fictional hull roll.
  local beat=r.Beat;local rr=.44+.18*beat.Progress
  local tint=if beat.Kind=="Clamp"then C.Gold elseif beat.Kind=="Roll"then C.Amber elseif beat.Kind=="Dive"then C.Cyan else C.Hot
  local f,side,up=Rules.Basis(d)
  arc(s,b,side,up,rr,-math.pi,math.pi,6,w*.36,tint,.58,nil,true)
 end
end
local function bossBeat(s,r,mobile,reduced)
 local beat=r.Beat;if not beat then return end
 -- The actor's real accepted body movement is the only movement source.
 -- A release, orbit or dive may trail water, but no mouth/breach animation
 -- without the final verified creature/world rig and server geometry.
 if beat.Kind=="Release"or beat.Kind=="Dive"or beat.Kind=="AmbushOrbit" then
  wake(s,r,beat.Progress,reduced,mobile,beat.Kind=="Release"and C.Mint or C.Cyan)
 elseif beat.Kind=="Clamp"or beat.Kind=="Lift"or beat.Kind=="Roll"then
  wake(s,r,beat.Progress,reduced,mobile,C.Gold)
 end
end
local function lure(s,r,mobile,reduced)
 -- Small local plume at the actual deployed bait point. Never a fish
 -- silhouette, target arrow, success signal, or radius of attraction.
 local age=r.Elapsed;local fade=math.min(1,age*3+.20)*math.clamp((1-r.Progress)*6,0,1)
 local count=mobile and 5 or 8
 for i=1,count do
  local angle=i*2.39996323;local q=if reduced then i/(count+1)else (age*.47+i*.191)%1
  local offset=Vector3.new(math.cos(angle)*(.22+.73*q),.10+q*1.7,math.sin(angle)*(.22+.73*q))
  local size=.16+.12*(i%3)/2
  local color=if i%3==0 then C.Gold else C.Mint
  local opacity=fade*(.34-.20*q)
  sphere(s,r.Position+offset,Vector3.one*size,color,opacity,false)
 end
 sphere(s,r.Position+Vector3.new(0,.05,0),Vector3.one*.32,C.Gold,.36*fade,false)
end
local function escape(s,r,mobile,reduced)
 local op=.55*(1-.64*r.Progress);local f,side,up=Rules.Basis(r.Velocity.Magnitude>.2 and r.Velocity or r.Heading)
 local size=math.clamp(r.Length*.16,.22,.73)
 if r.Mode=="TELL"then
  arc(s,r.Position,side,up,size*1.9,-math.pi,math.pi,mobile and 6 or 8,.055,C.Mint,.40+.13*r.Progress,nil,true)
  return
 end
 wake(s,r,r.Progress,reduced,mobile,C.Mint)
 if not reduced and r.SpeciesId=="GLOWGILL"then
  -- Two translucent luminous echoes, no model clones or full-screen flash.
  for i=1,2 do local p=r.Position-f*size*(2.0+i*2.2);sphere(s,p,Vector3.new(size*(1.2-i*.15),size*.53,size*.53),C.Mint,op*(.46-.12*i))end
 end
end
local function receipt(s,r,mobile,reduced)
 local g=Rules.Smooth(r.Progress);local base=r.Giant and 1.4 or .57;local rr=base*(.70+.7*g)
 local c=r.Perfect and C.Gold or C.Cyan
 arc(s,r.Position,r.Pose.RightVector,r.Pose.UpVector,rr,-math.pi,math.pi,mobile and 6 or 10,.06,c,.68*(1-g),C.Hot,false)
 if not reduced then
  arc(s,r.Position,r.Pose.RightVector,r.Pose.UpVector,base*(.46+.60*g),-math.pi,math.pi,mobile and 4 or 7,.04,C.Mint,.41*(1-g),nil,true)
  for i=1,(mobile and 2 or 4)do local a=i*math.pi*.62;local p0=r.Position+rr*(r.Pose.RightVector*math.cos(a)+r.Pose.UpVector*math.sin(a));sphere(s,p0,Vector3.one*.10,c,.5*(1-g))end
 end
 if chooseTexture(s,"Receipt")then local p=sphere(s,r.Position,Vector3.one*.04,c,.08);sprite(s,p,"Receipt",r.Progress,r.Giant and 2.2 or 1.10,c,.72*(1-g))end
end
function FX.new(parent,opts)
 local folder=Instance.new("Folder");folder.Name="TT_V12_CreatureReactionVFX";folder.Parent=parent
 opts=opts or {};return setmetatable({Folder=folder,Mobile=opts.Mobile==true,Pool={},Active={},Allocated=0,Options=opts,Textures={},LastTextureCheck=-math.huge},FX)
end
function FX:Clear()
 for id,s in pairs(self.Active)do hide(s);table.insert(self.Pool,s);self.Active[id]=nil end
end
function FX:_refreshTextures(now)
 if now-self.LastTextureCheck<1 then return end;self.LastTextureCheck=now
 local reg=nil
 if self.Options.TextureRegistry then reg=self.Options.TextureRegistry()else
  local ok,v=pcall(function()local tt=RS:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local t=v12 and v12:FindFirstChild("Templates");return t and t:FindFirstChild("VFX")end);if ok then reg=v end
 end
 local result={};for k,name in pairs(atlasNames)do result[k]={Atlas=verified(reg,name.."_4x4"),Static=verified(reg,name.."_Static")}end;self.Textures=result
end
function FX:Update(rows,now,reduced)
 self:_refreshTextures(now)
 local wanted=Rules.Select(rows,self.Mobile);local keep={};for _,r in ipairs(wanted)do keep[r.Id]=true end
 -- Retire FIRST, so replacement never exceeds a single fixed mobile/PC pool.
 for id,s in pairs(self.Active)do if not keep[id]then hide(s);self.Active[id]=nil;table.insert(self.Pool,s)end end
 for _,r in ipairs(wanted)do
  local s=self.Active[r.Id]
  if not s then s=table.remove(self.Pool);if not s then s=create(self.Folder);self.Allocated+=1 end;self.Active[r.Id]=s end
  s.Used=0;s.Textures=self.Textures;s.StaticTexture=self.Mobile or reduced;s.Giant=r.Giant==true
  if r.Kind=="Receipt"then receipt(s,r,self.Mobile,reduced)
  elseif r.Kind=="Lure"then lure(s,r,self.Mobile,reduced)
  elseif r.Kind=="BossBeat"then bossBeat(s,r,self.Mobile,reduced)
  elseif r.Kind=="Sweep"then sweep(s,r,self.Mobile,reduced)
  elseif r.Kind=="Burst"or r.Kind=="MudBurst"then radial(s,r,self.Mobile,reduced)
  elseif r.Kind=="Escape"then escape(s,r,self.Mobile,reduced)
  elseif r.Mode=="HOLDING"then held(s,r,now,reduced)
  elseif r.Mode=="TELL"then warnPath(s,r,self.Mobile,reduced)
  elseif r.Kind=="Ranged"then ranged(s,r,self.Mobile,reduced)
  else wake(s,r,r.Progress,reduced,self.Mobile,C.Cyan)end
  finish(s)
 end
end
function FX:Destroy()
 self:Clear();self.Folder:Destroy();table.clear(self.Pool)
end
return FX
