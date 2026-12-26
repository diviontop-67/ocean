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
local Colors={Green=rgb(96,213,143),Amber=rgb(237,178,77),Red=rgb(232,91,76),Shield=rgb(88,210,226),Rank=rgb(191,158,96)}
local Specs={
 ["GUPPY-01"]={Lamp="HullStatusLamp",Ability="SteadyGrip",Duration=3,Tools={"Claw_Palm_AquaReady"},Color={112,217,179},RX=.80,RY=.65},
 ["MANTA-02"]={Lamp="MantaStatusLamp",Ability="FlashSnap",Duration=3.5,Tools={"SnapperReady_L","SnapperReady_R"},Color={112,210,243},RX=1.20,RY=.48},
 ["TORTOISE-03"]={Lamp="TortoiseStatusLamp",Ability="WideSweep",Duration=4,Tools={"ScoopPivot_RigidArt_Aqua"},Color={215,202,116},RX=1.65,RY=.63},
 ["KRAKEN-04"]={Lamp="Kraken_StatusLamp",Ability="AnchorLock",Duration=4,Tools={"Kraken_TetherFictionalGlowPad"},Color={230,174,102},RX=1.25,RY=.90},
}
local Utilities={
 {Id="DriveFin",Color={190,157,94}},{Id="ShieldCapacitor",Color={93,173,217}},
 {Id="SonarLens",Color={95,185,174}},{Id="PodRack",Color={190,192,164}},
 {Id="PressureSeal",Color={117,147,198}},{Id="HullReinforcement",Color={204,151,97}},
}
local function fraction(x,max)
 if not finite(x)or not finite(max)or max<=0 then return nil end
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
 local active=ability==spec.Ability and finiteTime(ends)and now<ends and ends-now<=spec.Duration+.15 and (phase=="Flight"or phase=="Capture")
 local elapsed=if active then math.max(0,now-(ends-spec.Duration))else 0
 local rank=model:GetAttribute("TT_V12FrameRank");rank=if finite(rank)and rank==math.floor(rank)and rank>=1 and rank<=3 then rank else 1
 local grades={}
 for _,u in ipairs(Utilities)do
  local g=model:GetAttribute("TT_V12Utility"..u.Id)
  local specialized=u.Id=="PressureSeal"or u.Id=="HullReinforcement"
  grades[u.Id]=if finite(g)and g==math.floor(g)and g>=1 and g<=3 and (not specialized or frame=="KRAKEN-04")then g else 0
 end
 return {Frame=frame,Spec=spec,HullClass=hullClass,HullColor=Colors[hullClass],HullFraction=hull,
  ShieldFraction=shield,ShieldMax=model:GetAttribute("TT_V12ShieldMax"),Phase=phase,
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
local function savePart(p)
 return {Part=p,Color=p.Color,Material=p.Material,Transparency=p.Transparency}
end
local function restore(row)
 local p=row and row.Part
 if p and p.Parent then p.Color=row.Color;p.Material=row.Material;p.Transparency=row.Transparency end
end
function Status.new(world,reducedFn)
 return setmetatable({World=world,ReducedFn=reducedFn,Models={},Scan=0},Status)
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
  UtilityDots={},UtilityGrades={},AbilityRing=nil,RankRing=nil,ShieldRing=nil,LastShield=nil,LastShieldMax=nil,LastHullClass=nil,LastRank=nil,LastAbility=nil}
 if bind.AbilityMarker then bind.AbilityLight=light(bind.AbilityMarker,"ClientSignatureAbilityLight",4.2)end
 return bind
end
function Status:_destroy(b)
 restore(b.Lamp);for _,x in ipairs(b.Tools)do restore(x)end;for _,x in ipairs(b.RankTrim)do restore(x)end
 if b.HullLight and b.HullLight.Parent then b.HullLight:Destroy()end
 if b.AbilityLight and b.AbilityLight.Parent then b.AbilityLight:Destroy()end
 if b.ShieldLight and b.ShieldLight.Parent then b.ShieldLight:Destroy()end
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
 if state.HullColor then
  b.Lens.CFrame=hc
  if b.LastHullClass~=state.HullClass then
   b.Lens.Size=V3.new(.19,.19,.19);b.Lens.Color=state.HullColor;b.Lens.Transparency=.03
   b.HullLight.Color=state.HullColor;b.HullLight.Enabled=true;b.HullLight.Brightness=.38
   if b.Lamp and b.Lamp.Part.Parent then b.Lamp.Part.Color=state.HullColor end
  end
 elseif b.LastHullClass~=nil then
  b.Lens.Transparency=1;b.HullLight.Enabled=false;b.HullLight.Brightness=0;restore(b.Lamp)
 end
 b.LastHullClass=state.HullClass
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
  if b.AbilityLight then b.AbilityLight.Color=color;b.AbilityLight.Enabled=true;b.AbilityLight.Brightness=(if reduced then .40 else .43+.50*pulse)*tail end
  if b.LastAbility~=state.Ability then
   for _,row in ipairs(b.Tools)do if row.Part.Parent then row.Part.Color=color end end
  end
  if not reduced and intro<1 then
   if not b.AbilityRing then b.AbilityRing=ringParts(b.Folder,"SignatureActivationArc",8)end
   local plane=if state.Ability=="AnchorLock"then "horizontal"else "vertical"
   drawRing(b.AbilityRing,ac,state.Spec.RX*(.55+.45*intro),state.Spec.RY*(.55+.45*intro),plane,color,.065,.72*pulse)
  elseif b.AbilityRing then hide(b.AbilityRing)end
 else
  if b.AbilityLight then b.AbilityLight.Enabled=false;b.AbilityLight.Brightness=0 end
  if b.LastAbility then for _,row in ipairs(b.Tools)do restore(row)end end
  if b.AbilityRing then hide(b.AbilityRing)end
 end
 b.LastAbility=if ac then state.Ability else nil
 -- Short actual shield-hit cyan ripple around the hull proxy, not a
 -- guessed target/damage direction. First replication, repair, max
 -- changes, and non-active dock states never synthesize an impact.
 local currentShield=state.ShieldFraction
 if currentShield~=nil and b.LastShield~=nil and finite(state.ShieldMax)and state.ShieldMax==b.LastShieldMax and currentShield<b.LastShield-.0001 and(state.Phase=="Flight"or state.Phase=="Capture")then
  b.ShieldHitAt=now
 end
 b.LastShield=currentShield;b.LastShieldMax=state.ShieldMax
 if b.ShieldHitAt and now-b.ShieldHitAt<.43 and not reduced then
  if not b.ShieldRing then b.ShieldRing=ringParts(b.Folder,"ShieldAbsorptionRipple",10)end
  local u=math.clamp((now-b.ShieldHitAt)/.43,0,1)
  drawRing(b.ShieldRing,b.Root.CFrame,b.Root.Size.X*(.56+.12*u),b.Root.Size.Z*(.54+.13*u),"horizontal",Colors.Shield,.075,.48*(1-u))
 elseif b.ShieldRing then hide(b.ShieldRing)end
 -- Reduced-motion mode retains one small static cyan status cue rather
 -- than drawing an expanding hull ring or a screen flash.
 if reduced and b.ShieldHitAt and now-b.ShieldHitAt<.23 then
  if not b.ShieldLight then b.ShieldLight=light(b.HullMarker,"ClientReducedShieldCue",2.3)end
  b.ShieldLight.Color=Colors.Shield;b.ShieldLight.Enabled=true;b.ShieldLight.Brightness=.28
 elseif b.ShieldLight then b.ShieldLight.Enabled=false;b.ShieldLight.Brightness=0 end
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
