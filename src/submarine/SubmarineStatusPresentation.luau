--!nonstrict
-- Documented v1.2 cosmetic vehicle status, ability, shield cue, rank
-- trim and installed utility indicators. Only trusted replicated model
-- state and exact authored visual markers; no hits, physics or grants.
-- Local small pool, no audio, overlapping thrusters/searchlights or camera.
local RB=if script then nil else require("@lune/roblox")
local C3=if script then Color3 else RB.Color3
local CF=if script then CFrame else RB.CFrame
local V3=if script then Vector3 else RB.Vector3
local I=if script then Instance else RB.Instance
local E=if script then Enum else RB.Enum
local Status={};Status.__index=Status
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<1e8 end
-- Server-clock timestamps are Unix epoch seconds, not bounded hull stats.
local function finiteTime(x)return type(x)=="number"and x==x and x>=0 and x<=1e12 end
local function rgb(r,g,b)return C3.fromRGB(r,g,b)end
local Colors={Green=rgb(96,213,143),Amber=rgb(237,178,77),Red=rgb(232,91,76),Shield=rgb(88,210,226),Rank=rgb(191,158,96),Damage=rgb(245,167,87),DamageHot=rgb(255,214,143)}
local Specs={
 ["GUPPY-01"]={Lamp="HullStatusLamp",Ability="SteadyGrip",Duration=3,CaptureOnly=true,Tools={"Claw_Palm_AquaReady"},Color={112,217,179},RX=.80,RY=.65},
 ["MANTA-02"]={Lamp="MantaStatusLamp",Ability="FlashSnap",Duration=3.5,CaptureOnly=true,Tools={"SnapperReady_L","SnapperReady_R"},Color={112,210,243},RX=1.20,RY=.48},
 ["TORTOISE-03"]={Lamp="TortoiseStatusLamp",Ability="WideSweep",Duration=4,CaptureOnly=true,Tools={"ScoopPivot_RigidArt_Aqua"},Color={215,202,116},RX=1.65,RY=.63},
 ["KRAKEN-04"]={Lamp="Kraken_StatusLamp",Ability="AnchorLock",Duration=4,Tools={"Kraken_TetherFictionalGlowPad"},Color={230,174,102},RX=1.25,RY=.90},
}
local Utilities={
 {Id="DriveFin",Color={190,157,94}},{Id="ShieldCapacitor",Color={93,173,217}},
 {Id="SonarLens",Color={95,185,174}},{Id="PodRack",Color={190,192,164}},
 {Id="PressureSeal",Color={117,147,198}},{Id="HullReinforcement",Color={204,151,97}},
}
local function fraction(x,max)
 if not finite(x)or not finite(max)or max<=0 or x<0 or x>max+.0001 then return nil end
 return math.clamp(x/max,0,1)
end
function Status.Sample(model,now)
 local frame=model:GetAttribute("TT_V12FrameId");local spec=Specs[frame]
 if not spec or not finiteTime(now)then return nil end
 local hull=fraction(model:GetAttribute("TT_V12Hull"),model:GetAttribute("TT_V12HullMax"))
 local shield=fraction(model:GetAttribute("TT_V12Shield"),model:GetAttribute("TT_V12ShieldMax"))
 local hullClass=if hull==nil then nil elseif hull>.60 then "Green"elseif hull>.30 then "Amber"else "Red"
 local phase=model:GetAttribute("TT_V12Phase")
 local ability=model:GetAttribute("TT_V12ActiveAbility");local ends=model:GetAttribute("TT_V12AbilityEndsAt")
 local active=ability==spec.Ability and hull~=nil and hull>0 and finiteTime(ends)and now<ends and ends-now<=spec.Duration+.15 and (phase=="Capture"or phase=="Flight"and not spec.CaptureOnly)
 local elapsed=if active then math.max(0,now-(ends-spec.Duration))else 0
 local rank=model:GetAttribute("TT_V12FrameRank");rank=if finite(rank)and rank==math.floor(rank)and rank>=1 and rank<=3 then rank else 1
 local grades={}
 for _,u in ipairs(Utilities)do
  local g=model:GetAttribute("TT_V12Utility"..u.Id)
  local specialized=u.Id=="PressureSeal"or u.Id=="HullReinforcement"
  grades[u.Id]=if finite(g)and g==math.floor(g)and g>=1 and g<=3 and (not specialized or frame=="KRAKEN-04")then g else 0
 end
 local vid=model:GetAttribute("TT_V12VehicleId");local gen=model:GetAttribute("TT_V12Generation")
 local identity=if type(vid)=="string" and #vid>0 and #vid<=128 and finite(gen) and gen>=1 and gen==math.floor(gen) then vid..":"..tostring(gen) else nil
 return {Frame=frame,Spec=spec,HullClass=hullClass,HullColor=Colors[hullClass],HullFraction=hull,HullMax=model:GetAttribute("TT_V12HullMax"),
  ShieldFraction=shield,ShieldMax=model:GetAttribute("TT_V12ShieldMax"),Phase=phase,Identity=identity,
  Ability=if active then ability else nil,AbilityElapsed=elapsed,AbilityEndsAt=if active then ends else nil,
  Rank=rank,Utilities=grades}
end
local function marker(root,name)
 local a=root:FindFirstChild(name)
 return if a and a:IsA("Attachment")then a else nil
end
local function markerCF(root,a)
 return if a and a.Parent==root then root.CFrame*a.CFrame else nil
end
local function makePart(folder,name,shape)
 local p=I.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
 p.Material=E.Material.Neon;p.Transparency=1;p.Size=V3.new(.05,.05,.05)
 if shape then p.Shape=shape end;p.Parent=folder;return p
end
local function light(a,name,range)
 local l=I.new("PointLight");l.Name=name;l.Range=range;l.Brightness=0;l.Shadows=false;l.Enabled=false;l.Parent=a;return l
end
local function hide(parts)for _,p in ipairs(parts)do p.Transparency=1 end end
local function ringParts(folder,name,n)
 local r={};for i=1,n do r[i]=makePart(folder,name..i)end;return r
end
local function drawRing(parts,cf,rx,ry,plane,color,width,opacity)
 local n=#parts
 if not cf or opacity<=.02 then hide(parts);return end
 for i,p in ipairs(parts)do
  local a=(i-1)*2*math.pi/n;local b=i*2*math.pi/n
  local p0=if plane=="horizontal"then V3.new(math.cos(a)*rx,.02,math.sin(a)*ry)else V3.new(math.cos(a)*rx,math.sin(a)*ry,-.04)
  local p1=if plane=="horizontal"then V3.new(math.cos(b)*rx,.02,math.sin(b)*ry)else V3.new(math.cos(b)*rx,math.sin(b)*ry,-.04)
  local x,y=cf:PointToWorldSpace(p0),cf:PointToWorldSpace(p1);local len=(y-x).Magnitude
  p.CFrame=CF.lookAt((x+y)*.5,y);p.Size=V3.new(width,width,math.max(.01,len));p.Color=color;p.Transparency=1-math.clamp(opacity,0,1)
 end
end
-- Short segmented contours instead of a single identical full neon ring.
-- Local-only; exact capture/hull marker frame, not a target or damage volume.
local function drawRoleArc(parts,cf,spec,intro,color,opacity)
 local n=#parts
 if not cf or opacity<=.02 then hide(parts);return end
 local role=spec.Ability;local spread=spec.RX*(.62+.38*intro);local height=spec.RY*(.62+.38*intro)
 for i,p in ipairs(parts)do
  local k=i-1;local a,b
  if role=="SteadyGrip" then -- two opposed clamping brackets
   local half=math.floor(n/2);local side=math.floor(k/half);a=side*math.pi-.84+(k%half)*1.68/half;b=a+1.68/half*.82
  elseif role=="FlashSnap" then -- paired swept crescent arcs
   local half=math.floor(n/2);local side=math.floor(k/half);a=side*math.pi+.22+(k%half)*1.94/half;b=a+1.94/half*.76
  elseif role=="WideSweep" then -- open scoop fan, not a hitbox
   a=-1.18+k*2.36/n;b=a+2.36/n*.88
  else -- locked paired warm rings, actual tether marker
   a=k*2*math.pi/n+.18;b=a+2*math.pi/n*.66
  end
  local horizontal=role=="AnchorLock"or role=="WideSweep"
  local q0=if horizontal then V3.new(math.cos(a)*spread,.03,math.sin(a)*height)else V3.new(math.cos(a)*spread,math.sin(a)*height,-.04)
  local q1=if horizontal then V3.new(math.cos(b)*spread,.03,math.sin(b)*height)else V3.new(math.cos(b)*spread,math.sin(b)*height,-.04)
  local x,y=cf:PointToWorldSpace(q0),cf:PointToWorldSpace(q1);local width=.045+.028*math.sin((k+.5)*math.pi/n)
  p.CFrame=CF.lookAt((x+y)*.5,y);p.Size=V3.new(width,width,math.max(.01,(y-x).Magnitude));p.Color=color;p.Transparency=1-math.clamp(opacity,0,1)
 end
end
local function drawHullStress(parts,root,u,opacity)
 if not root or opacity<=.02 then hide(parts);return end
 local cf=root.CFrame;local size=root.Size;local n=#parts
 for i,p in ipairs(parts)do
  local a=(i-1)*math.pi*2/n+.24
  -- Evenly distributed stress cues: no invented hit direction. Keep radius
  -- adjacent to the conservative actual hull proxy and end quickly.
  local radiusX=size.X*(.54+.055*u);local radiusZ=size.Z*(.53+.07*u)
  local q0=V3.new(math.cos(a)*radiusX,.16+size.Y*.10*math.sin(a*2),math.sin(a)*radiusZ)
  local q1=q0+V3.new(math.cos(a)*(.36+.70*u),.10+.28*u,math.sin(a)*(.36+.70*u))
  local x,y=cf:PointToWorldSpace(q0),cf:PointToWorldSpace(q1)
  local width=.045+.035*(1-u)
  p.CFrame=CF.lookAt((x+y)*.5,y);p.Size=V3.new(width,width,math.max(.01,(y-x).Magnitude))
  p.Color=Colors.DamageHot:Lerp(Colors.Damage,u);p.Transparency=1-math.clamp(opacity,0,1)
 end
end
local function savePart(p)
 return {Part=p,Color=p.Color,Material=p.Material,Transparency=p.Transparency}
end
local function restore(row)
 local p=row and row.Part
 if p and p.Parent then p.Color=row.Color;p.Material=row.Material;p.Transparency=row.Transparency end
end
function Status.new(world,reducedFn,opts)
 opts=opts or {};local mobile=opts.mobile
 if mobile==nil and script then local ok,v=pcall(function()local u=game:GetService("UserInputService");return u.TouchEnabled and not u.KeyboardEnabled end);mobile=ok and v==true end
 return setmetatable({World=world,ReducedFn=reducedFn,Models={},Scan=0,Mobile=mobile==true,
  CameraPosition=opts.cameraPosition or function()local c=world.CurrentCamera;return c and c.CFrame.Position end},Status)
end
function Status:_near(root)
 local ok,cp=pcall(self.CameraPosition)
 if not ok or typeof(cp)~="Vector3"or not(finite(cp.X)and finite(cp.Y)and finite(cp.Z))then return false end
 return (cp-root.CFrame.Position).Magnitude<=(if self.Mobile then 68 else 112)
end
function Status:_reduced()
 if type(self.ReducedFn)~="function"then return false end
 local ok,v=pcall(self.ReducedFn);return ok and v==true
end
function Status:_bind(model)
 local root=model:FindFirstChild("SubRoot");local spec=Specs[model:GetAttribute("TT_V12FrameId")]
 if not root or not root:IsA("BasePart")or not spec or model:GetAttribute("TT_V12RigReady")~=true then return nil end
 local h=marker(root,"HullStatus");if not h then return nil end
 local folder=I.new("Folder");folder.Name="TT_V12LocalStatusPresentation";folder.Parent=model
 local lm=model:FindFirstChild(spec.Lamp,true);local lamp=if lm and lm:IsA("BasePart")then savePart(lm)else nil
 local tools={}
 for _,name in ipairs(spec.Tools)do local p=model:FindFirstChild(name,true);if p and p:IsA("BasePart")then tools[#tools+1]=savePart(p)end end
 local rankTrim={}
 local art=model:FindFirstChild("AuthoredVisual")
 if art then for _,p in ipairs(art:GetDescendants())do
  if p:IsA("BasePart")and(p.Name:match("^RankIIITrim")or p:GetAttribute("TT_RankIIITrim")==true)then rankTrim[#rankTrim+1]=savePart(p)end
 end end
 local bind={Model=model,Root=root,HullMarker=h,Folder=folder,Lamp=lamp,Tools=tools,RankTrim=rankTrim,
  Lens=makePart(folder,"HullStatusLens",E.PartType.Ball),HullLight=light(h,"ClientHullStatusLight",2.6),
  AbilityMarker=marker(root,if spec.Ability=="AnchorLock"then "TetherVisualAnchor"else "CaptureMount"),
  UtilityDots={},UtilityGrades={},AbilityRing=nil,RankRing=nil,ShieldRing=nil,HullStreaks=nil,LastShield=nil,LastShieldMax=nil,LastHull=nil,LastHullMax=nil,LastIdentity=nil,LastPhase=nil,LastHullClass=nil,LastRank=nil,LastAbility=nil}
 if bind.AbilityMarker then bind.AbilityLight=light(bind.AbilityMarker,"ClientSignatureAbilityLight",4.2)end
 return bind
end
function Status:_destroy(b)
 restore(b.Lamp);for _,x in ipairs(b.Tools)do restore(x)end;for _,x in ipairs(b.RankTrim)do restore(x)end
 if b.HullLight and b.HullLight.Parent then b.HullLight:Destroy()end
 if b.AbilityLight and b.AbilityLight.Parent then b.AbilityLight:Destroy()end
 if b.ShieldLight and b.ShieldLight.Parent then b.ShieldLight:Destroy()end
 if b.HullDamageLight and b.HullDamageLight.Parent then b.HullDamageLight:Destroy()end
 if b.Folder and b.Folder.Parent then b.Folder:Destroy()end
end
function Status:_utilities(b,state,hullCF)
 for i,u in ipairs(Utilities)do
  local grade=state.Utilities[u.Id];local p=b.UtilityDots[u.Id]
  if grade>0 then
   if not p then p=makePart(b.Folder,"UtilityStatus_"..u.Id,E.PartType.Ball);b.UtilityDots[u.Id]=p end
   local m=marker(b.Root,"UtilitySocket_"..u.Id)
   -- Approved future art can supply its distinct actual utility bay
   -- marker. For provisional art use a tiny row around the already
   -- authored status console, not a fictional larger module or hitbox.
   local goal=markerCF(b.Root,m)
   if not goal then
    local angle=(i-1)*math.pi/3;goal=hullCF*CF.new(.24*math.cos(angle),.025,.24*math.sin(angle))
   end
   p.CFrame=goal
   if b.UtilityGrades[u.Id]~=grade then
    p.Color=rgb(table.unpack(u.Color));p.Size=V3.new(1,1,1)*(.085+.025*grade);p.Transparency=.12
   end
  elseif p and b.UtilityGrades[u.Id]~=0 then p.Transparency=1 end
  b.UtilityGrades[u.Id]=grade
 end
end
function Status:_update(b,now,reduced)
 local state=Status.Sample(b.Model,now);local hc=markerCF(b.Root,b.HullMarker)
 if not state or not hc then return end
 local near=self:_near(b.Root)
 if state.HullColor then
  b.Lens.CFrame=hc
  if b.LastHullClass~=state.HullClass then
   b.Lens.Size=V3.new(.19,.19,.19);b.Lens.Color=state.HullColor;b.Lens.Transparency=.03
   b.HullLight.Color=state.HullColor
   if b.Lamp and b.Lamp.Part.Parent then b.Lamp.Part.Color=state.HullColor end
  end
 elseif b.LastHullClass~=nil then
  b.Lens.Transparency=1;b.HullLight.Enabled=false;b.HullLight.Brightness=0;restore(b.Lamp)
 end
 b.LastHullClass=state.HullClass
 b.HullLight.Enabled=state.HullColor~=nil and near;b.HullLight.Brightness=if b.HullLight.Enabled then .38 else 0
 -- Rank III actual authored trim is preferred. Provisional art uses a
 -- tiny muted-metal cosmetic collar around the real status lamp. It is
 -- not another hardpoint, physical upgrade model or progression grant.
 if #b.RankTrim>0 then
  if b.LastRank~=state.Rank then
   for _,row in ipairs(b.RankTrim)do if row.Part.Parent then row.Part.Transparency=if state.Rank==3 then math.min(row.Transparency,.10)else 1 end end
  end
 else
  if state.Rank==3 then
   if not b.RankRing then b.RankRing=ringParts(b.Folder,"RankIIIStatusTrim",8)end
   drawRing(b.RankRing,hc,.17,.17,"horizontal",Colors.Rank,.035,.86)
  elseif b.RankRing then hide(b.RankRing)end
 end
 b.LastRank=state.Rank
 self:_utilities(b,state,hc)
 local ac=markerCF(b.Root,b.AbilityMarker);local pulse=0
 if state.Ability and ac then
  local color=rgb(table.unpack(state.Spec.Color))
  local intro=math.clamp(state.AbilityElapsed/.60,0,1)
  local tail=math.clamp((state.AbilityEndsAt-now)/.25,0,1)
  pulse=(1-intro)*tail
  if b.AbilityLight then b.AbilityLight.Color=color;b.AbilityLight.Enabled=near;b.AbilityLight.Brightness=if near then (if reduced then .40 else .43+.50*pulse)*tail else 0 end
  if b.LastAbility~=state.Ability then
   for _,row in ipairs(b.Tools)do if row.Part.Parent then row.Part.Color=color end end
  end
  if near and not reduced and intro<1 then
   if not b.AbilityRing then b.AbilityRing=ringParts(b.Folder,"SignatureActivationArc",8)end
   drawRoleArc(b.AbilityRing,ac,state.Spec,intro,color,.72*pulse)
  elseif b.AbilityRing then hide(b.AbilityRing)end
 else
  if b.AbilityLight then b.AbilityLight.Enabled=false;b.AbilityLight.Brightness=0 end
  if b.LastAbility then for _,row in ipairs(b.Tools)do restore(row)end end
  if b.AbilityRing then hide(b.AbilityRing)end
 end
 b.LastAbility=if ac then state.Ability else nil
 -- Trusted true decreases on the SAME carrier and same maximum while
 -- actively at sea. A first/late replication, dock/repair, upgrade,
 -- replacement or phase-transition crash never invents an impact direction.
 local active=state.Phase=="Flight"or state.Phase=="Capture"
 local previouslyActive=b.LastPhase=="Flight"or b.LastPhase=="Capture"
 local same=state.Identity~=nil and state.Identity==b.LastIdentity
 if not same or not active then b.ShieldHitAt=nil;b.HullHitAt=nil end
 local currentShield=state.ShieldFraction;local currentHull=state.HullFraction
 if same and active and previouslyActive then
  if currentShield~=nil and b.LastShield~=nil and finite(state.ShieldMax)and state.ShieldMax==b.LastShieldMax and currentShield<b.LastShield-.0001 then b.ShieldHitAt=now end
  if currentHull~=nil and currentHull>0 and b.LastHull~=nil and finite(state.HullMax)and state.HullMax==b.LastHullMax and currentHull<b.LastHull-.0001 then
   b.HullHitAt=now;b.HullHitStrength=math.clamp((b.LastHull-currentHull)*3.8,.28,.85)
  end
 end
 b.LastShield=currentShield;b.LastShieldMax=state.ShieldMax;b.LastHull=currentHull;b.LastHullMax=state.HullMax;b.LastIdentity=state.Identity;b.LastPhase=state.Phase
 if near and b.ShieldHitAt and now-b.ShieldHitAt<.43 and not reduced then
  if not b.ShieldRing then b.ShieldRing=ringParts(b.Folder,"ShieldAbsorptionRipple",10)end
  local u=math.clamp((now-b.ShieldHitAt)/.43,0,1)
  drawRing(b.ShieldRing,b.Root.CFrame,b.Root.Size.X*(.56+.12*u),b.Root.Size.Z*(.54+.13*u),"horizontal",Colors.Shield,.075,.48*(1-u))
 elseif b.ShieldRing then hide(b.ShieldRing)end
 if near and not reduced and b.HullHitAt and now-b.HullHitAt<.48 then
  if not b.HullStreaks then b.HullStreaks=ringParts(b.Folder,"HullStressStreak",if self.Mobile then 4 else 6)end
  local u=math.clamp((now-b.HullHitAt)/.48,0,1)
  drawHullStress(b.HullStreaks,b.Root,u,(b.HullHitStrength or .35)*(1-u)^1.4)
 elseif b.HullStreaks then hide(b.HullStreaks)end
 -- Reduced motion retains a small static cyan/amber lamp cue, rather than
 -- an expanding bright ripple. No screen flash, no camera/physics write.
 if near and reduced and b.ShieldHitAt and now-b.ShieldHitAt<.23 then
  if not b.ShieldLight then b.ShieldLight=light(b.HullMarker,"ClientReducedShieldCue",2.3)end
  b.ShieldLight.Color=Colors.Shield;b.ShieldLight.Enabled=true;b.ShieldLight.Brightness=.28
 elseif b.ShieldLight then b.ShieldLight.Enabled=false;b.ShieldLight.Brightness=0 end
 if near and b.HullHitAt and now-b.HullHitAt<.26 then
  if not b.HullDamageLight then b.HullDamageLight=light(b.HullMarker,"ClientHullStressCue",2.6)end
  b.HullDamageLight.Color=Colors.Damage;b.HullDamageLight.Enabled=true;b.HullDamageLight.Brightness=(if reduced then .22 else .25)*math.clamp(b.HullHitStrength or .35,.35,.85)
 elseif b.HullDamageLight then b.HullDamageLight.Enabled=false;b.HullDamageLight.Brightness=0 end
end
function Status:Update(now,dt)
 if not finiteTime(now)then return end
 self.Scan+=if finite(dt)then math.clamp(dt,0,.5)else 0
 if self.Scan>=.20 or not self.Started then
  self.Started=true;self.Scan=0
  local folder=self.World:FindFirstChild("V12Submarines")
  for model,b in pairs(self.Models)do
   if model.Parent~=folder or b.Root.Parent~=model or b.HullMarker.Parent~=b.Root then self:_destroy(b);self.Models[model]=nil end
  end
  if folder then
   local count=0;for _ in pairs(self.Models)do count+=1 end
   for _,model in ipairs(folder:GetChildren())do
    if count>=6 then break end
    if model:IsA("Model")and not self.Models[model]then
     local b=self:_bind(model);if b then self.Models[model]=b;count+=1 end
    end
   end
  end
 end
 local reduced=self:_reduced()
 for _,b in pairs(self.Models)do if b.Root.Parent==b.Model and b.HullMarker.Parent==b.Root then self:_update(b,now,reduced)end end
end
function Status:Destroy()
 for _,b in pairs(self.Models)do self:_destroy(b)end;table.clear(self.Models);self.Started=false
end
return Status
