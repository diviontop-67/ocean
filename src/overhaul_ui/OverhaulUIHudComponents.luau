--!nonstrict
-- Flight-only HUD components. Existing Garage, title, collection and approved
-- illustrated icon trees are untouched. Values and button actions are supplied
-- by the actual accepted client presentation; this module owns no authority.
local H={}
local HudArt=require(script.Parent.OverhaulUIHudIconArt)
local OriginalArt=require(script.Parent.OverhaulUIIconArt)
local C=Color3.fromRGB
local textEdge=C(5,25,58)
local textEdgeTransparency=.24
-- Exact source-selected original sprite key for the optional HD artwork.
-- The native fallback remains present and usable by default. Only an
-- explicitly installed private Studio QA provider may add ImageLabel art.
local rasters=setmetatable({},{__mode="k"})
local function providerFor(parent)
 if not next(rasters)then return nil end
 local node=parent
 while node do local provider=rasters[node];if provider then return provider end;node=node.Parent end
 return nil
end
-- One chart/flight UI screen owns its provider. Never change another
-- controller's art, or enable native APIs here.
function H.BindPrivateRasterProvider(root,provider)
 if not root or type(provider)~="table"or provider.Enabled~=true then return false end
 rasters[root]=provider;return true
end
function H.UnbindPrivateRasterProvider(root)if root then rasters[root]=nil end end
local function sprite(parent,key,enabled)
 if not parent then return end
 if parent:GetAttribute("TT_StyleBSprite")~=key then parent:SetAttribute("TT_StyleBSprite",key)end
 local disabled=enabled==false
 if parent:GetAttribute("TT_StyleBSpriteDisabled")~=disabled then parent:SetAttribute("TT_StyleBSpriteDisabled",disabled)end
 local raster=providerFor(parent)
 if raster and type(raster.Draw)=="function"then pcall(raster.Draw,raster,parent,key,not disabled)end
end
H.MarkSprite=sprite
function H.ClearSprite(parent)
 if not parent then return end
 local raster=providerFor(parent);if raster and type(raster.Release)=="function"then pcall(raster.Release,raster,parent)end
 parent:SetAttribute("TT_StyleBSprite",nil);parent:SetAttribute("TT_StyleBSpriteDisabled",nil)
end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local function changed(o,k,v)if o[k]~=v then o[k]=v end end
local function fraction(a,b)
 if not finite(a)or not finite(b)or b<=0 then return nil end
 return math.clamp(a/b,0,1)
end
local function fmt(n)
 if not finite(n)then return "—"end
 return tostring(math.max(0,math.floor(n+.5)))
end
local function passive(T,parent,name,z)
 return T.make("Frame",parent,{Name=name,BackgroundTransparency=1,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=z or 3})
end
local function text(T,parent,name,label,size,right)
 local p=T.Colors
 local t=T.label(parent,label,size,{Name=name,Bold=true,Color=p.White,Z=8,X=if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left})
 t.Font=Enum.Font.GothamBlack;t.TextStrokeColor3=textEdge;t.TextStrokeTransparency=textEdgeTransparency
 t.TextTruncate=Enum.TextTruncate.AtEnd;t.TextWrapped=false
 return t
end
local function meter(T,parent,name,iconKey,tone,label)
 local p=T.Colors
 local row=passive(T,parent,name,3)
 local icon=T.icon(row,iconKey,p.White)
 HudArt.SoftenOriginal(icon,iconKey);OriginalArt.SetEnabled(icon,true);sprite(icon,iconKey,true)
 local title=text(T,row,name.."Label",label,14,false)
 local number=text(T,row,name.."Number","—",14,true)
 local track=T.make("Frame",row,{Name="Track",BackgroundColor3=C(8,25,57),BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=4})
 T.round(track,99);local rim=T.edge(track,C(5,16,41),2,.02)
 local fill=T.make("Frame",track,{Name="ActualFill",Size=UDim2.fromScale(0,1),BackgroundColor3=p.White,BorderSizePixel=0,ClipsDescendants=true,Active=false,Selectable=false,Interactable=false,ZIndex=5})
 T.round(fill,99)
 local gradient=T.gradient(fill,tone:Lerp(p.White,.40),tone)
 -- A single soft highlight on the real fill, not a faceted/shiny panel.
 local gleam=T.make("Frame",fill,{Name="FillHighlight",Position=UDim2.new(.06,0,0,1),Size=UDim2.new(.88,0,0,1),BackgroundColor3=p.White,BackgroundTransparency=.57,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=6})
 T.round(gleam,99)
 local r={Row=row,Object=track,Fill=fill,Icon=icon,Rim=rim,Gradient=gradient,Label=title,Number=number,Ratio=0,Tone=tone,BaseTone=tone}
 function r:set(value,clr)
  value=if finite(value)then math.clamp(value,0,1)else 0
  clr=clr or self.BaseTone
  if self.Ratio~=value then self.Ratio=value;self.Fill.Size=UDim2.fromScale(value,1)end
  if self.Tone~=clr then self.Tone=clr;self.Gradient.Color=ColorSequence.new(clr:Lerp(p.White,.22),clr)end
 end
 return r
end
-- Measure only a changed value/layout, never every HUD render. Real
-- TextService honors the actual Gotham face; headless/unavailable uses a
-- conservative width estimate for our bounded digits/unit labels.
local textFits=setmetatable({}, {__mode="k"})
local function fit(label,base,minimum)
 local width=label.Size.X.Offset;local content=label.Text
 if not finite(width)or width<=0 or not finite(base)then return end
 base=math.max(1,math.floor(base));minimum=math.min(base,minimum or 10)
 local key=tostring(width).."|"..tostring(base).."|"..content
 local cached=textFits[label]
 if cached and cached.Key==key then changed(label,"TextSize",cached.Size);return end
 local estimate=0
 for _,cp in utf8.codes(content)do
  if cp>=48 and cp<=57 then estimate+=.67
  elseif cp==32 or cp==183 or cp==46 or cp==47 then estimate+=.42
  elseif cp==37 then estimate+=.88
  elseif cp>=65 and cp<=90 then estimate+=.72
  else estimate+=.67 end
 end
 local size=base
 local ok,service=pcall(function()return game:GetService("TextService")end)
 while size>minimum do
  local measured
  if ok and service then
   local success,bounds=pcall(function()return service:GetTextSize(content,size,label.Font,Vector2.new(4096,4096))end)
   if success and typeof(bounds)=="Vector2"then measured=bounds.X end
  end
  if (measured or estimate*size)<=width-2 then break end
  size-=1
 end
 textFits[label]={Key=key,Size=size};changed(label,"TextSize",size)
end
local function fitMeter(r)
 fit(r.Label,r.LabelBase or r.Label.TextSize,10)
 fit(r.Number,r.NumberBase or r.Number.TextSize,if r.Label.Text=="Cargo"then 9 else 10)
 if r.Giant then fit(r.Giant,r.GiantBase or r.Giant.TextSize,9)end
end
local function layoutRow(T,r,w,h,extra,giant)
 local giantH=if giant then 13 else 0
 local mainH=math.max(18,h-giantH)
 local iconSize=math.clamp(math.floor(math.min(mainH,w*.17)-1),math.min(24,mainH),31)
 local lane=iconSize+6
 local isCargo=r.Label.Text=="Cargo"
 local compact=isCargo and w<166
 local barH=if compact then 7 else math.clamp(math.floor(mainH*.31),7,11)
 local textH=math.max(10,mainH-barH-3)
 local size=math.clamp(math.floor(textH*.83)+(extra or 0),math.min(12,textH),math.min(19,textH))
 local labelW=if isCargo then math.min(44,math.floor((w-lane)*.35))else math.floor((w-lane)*.49)
 T.place(r.Icon,{X=0,Y=math.floor((mainH-iconSize)/2),W=iconSize,H=iconSize})
 if compact then
  -- On unusually narrow safe areas the cargo values get the entire text
  -- lane, not a truncating half row. Keep both actual slots and kg.
  local lineH=math.max(10,math.floor((mainH-barH-2)/2))
  T.place(r.Label,{X=lane,Y=0,W=math.max(1,w-lane),H=lineH})
  T.place(r.Number,{X=lane,Y=lineH,W=math.max(1,w-lane),H=lineH})
  r.LabelBase=math.min(lineH,12+extra)
  r.NumberBase=math.min(lineH,11+extra)
  r.Number.TextXAlignment=Enum.TextXAlignment.Left
 else
  T.place(r.Label,{X=lane,Y=0,W=labelW,H=textH})
  T.place(r.Number,{X=lane+labelW,Y=0,W=math.max(1,w-lane-labelW),H=textH})
  r.LabelBase=if isCargo then math.min(size,14)else size;r.NumberBase=if isCargo then math.min(size,14)else size
  r.Number.TextXAlignment=Enum.TextXAlignment.Right
 end
 T.place(r.Object,{X=lane,Y=mainH-barH-1,W=math.max(1,w-lane-2),H=barH})
 if r.Giant then
  T.place(r.Giant,{X=lane,Y=mainH,W=math.max(1,w-lane),H=giantH})
  r.GiantBase=math.clamp(11+(extra or 0),11,13)
 end
 fitMeter(r)
end

function H.CreateStatus(parent,T)
 local p=T.Colors
 local status=passive(T,parent,"Status",2)
 local pods=passive(T,parent,"Pods",2)
 local health=meter(T,status,"HullInstrument","Health",p.Mint,"Health")
 local shield=meter(T,status,"ShieldInstrument","Shield",p.Cyan,"Shield")
 local cargo=meter(T,pods,"CargoInstrument","Cargo",p.Gold,"Cargo")
 cargo.Giant=text(T,cargo.Row,"GiantCapacity","",11,false);cargo.Giant.Visible=false
 local h={Status=status,Pods=pods,Hull=health,Shield=shield,Cargo=cargo,HullRim=health.Rim,ShieldRim=shield.Rim,
  HullLabel=health.Label,HullNumber=health.Number,ShieldLabel=shield.Label,ShieldNumber=shield.Number,
  CargoLabel=cargo.Label,PodText=cargo.Number,GiantText=cargo.Giant,HasGiant=false,T=T}
 function h:layout(statusRect,podsRect,extra)
  if not statusRect or not podsRect then return end
  extra=if finite(extra)then math.clamp(extra,0,12)else 0
  -- Geometry is reapplied only for a physical layout/comfort/giant-row change.
  local key=table.concat({statusRect.X,statusRect.Y,statusRect.W,statusRect.H,podsRect.X,podsRect.Y,podsRect.W,podsRect.H,extra,tostring(self.HasGiant)},"|")
  if self.LayoutKey==key then return end
  self.LayoutKey=key;self.StatusRect=table.clone(statusRect);self.PodsRect=table.clone(podsRect);self.Extra=extra
  T.place(status,statusRect);T.place(pods,podsRect)
  local gap=4;local first=math.floor((statusRect.H-gap)/2);local second=statusRect.H-gap-first
  T.place(health.Row,{X=0,Y=0,W=statusRect.W,H=first})
  T.place(shield.Row,{X=0,Y=first+gap,W=statusRect.W,H=second})
  T.place(cargo.Row,{X=0,Y=0,W=podsRect.W,H=podsRect.H})
  layoutRow(T,health,statusRect.W,first,extra,false)
  layoutRow(T,shield,statusRect.W,second,extra,false)
  layoutRow(T,cargo,podsRect.W,podsRect.H,extra,self.HasGiant)
 end
 function h:set(data)
  data=if type(data)=="table"then data else {}
  local hr=fraction(data.Health,data.HealthMax);local sr=fraction(data.Shield,data.ShieldMax)
  health:set(hr,if hr and hr<.3 then p.Coral else p.Mint)
  shield:set(sr,p.Cyan)
  changed(health.Number,"Text",if hr then tostring(math.floor(hr*100+.5)).."%"else "—")
  changed(health.Number,"TextColor3",if (hr and hr<.3)or(data.DamageActive==true and data.DamageKind=="Hull")then p.Coral else p.White)
  changed(shield.Number,"Text",if sr then fmt(data.Shield).."/"..fmt(data.ShieldMax)else "—")
  changed(shield.Number,"TextColor3",if data.DamageActive==true and data.DamageKind=="Shield"then p.Cyan else p.White)
  local slots=fraction(data.PodCount,data.PodCapacity)
  local mass=fraction(data.MassKg,data.MassCapacityKg)
  local pieces={}
  if slots then pieces[#pieces+1]=fmt(data.PodCount).."/"..fmt(data.PodCapacity)end
  if mass then pieces[#pieces+1]=string.format("%.1f/%gkg",math.max(0,data.MassKg),data.MassCapacityKg)end
  changed(cargo.Number,"Text",if #pieces>0 then table.concat(pieces," · ")else "—")
  local full=data.CargoOverLimit==true or (slots~=nil and slots>=1)or(mass~=nil and mass>=1)
  cargo:set(math.max(slots or 0,mass or 0),if data.CargoOverLimit==true then p.Coral else p.Gold)
  changed(cargo.Number,"TextColor3",if full then p.Coral else p.White)
  local giant=finite(data.LargePodCount)and finite(data.LargePodCapacity)and data.LargePodCapacity>0
  local giantText=if giant then "Giant "..fmt(data.LargePodCount).."/"..fmt(data.LargePodCapacity)else ""
  if giant and finite(data.LargeMassKg)and finite(data.LargeMassCapacityKg)and data.LargeMassCapacityKg>0 then
   giantText..=" · "..string.format("%.1f/%gkg",math.max(0,data.LargeMassKg),data.LargeMassCapacityKg)
  end
  changed(cargo.Giant,"Text",giantText)
  changed(cargo.Giant,"Visible",giant)
  if self.HasGiant~=giant then
   self.HasGiant=giant
   if self.StatusRect and self.PodsRect then self:layout(self.StatusRect,self.PodsRect,self.Extra)end
  end
  fitMeter(health);fitMeter(shield);fitMeter(cargo)
 end
 return h
end

-- Compact accepted capture challenge. One true chase track and completion
-- percentage, no outer card, timer, independent meter or instruction heading.
-- The controller owns all normalized target/band and accepted progress.
function H.CreateChallenge(parent,T)
 local p=T.Colors
 local card=passive(T,parent,"Challenge",5);card.Visible=false
 local track=T.make("Frame",card,{Name="SkillTrack",BackgroundColor3=C(6,24,68),BackgroundTransparency=.04,BorderSizePixel=0,ZIndex=7,Active=false,Selectable=false,Interactable=false,ClipsDescendants=false})
 track:SetAttribute("HUDTransparency",.04);T.round(track,10);T.edge(track,C(105,211,255),2.5,.04)
 local band=T.make("Frame",track,{Name="ControlBand",BackgroundColor3=p.White,BorderSizePixel=0,ZIndex=9,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(.4,1),Active=false,Selectable=false,Interactable=false})
 T.round(band,9);local bandRim=T.edge(band,C(202,255,228),1.7,.05);T.gradient(band,C(96,255,197),C(11,169,167))
 local marker=passive(T,track,"MovingMarker",12);marker.AnchorPoint=Vector2.new(.5,.5);marker.Position=UDim2.fromScale(.5,.5)
 -- Existing approved generic tapered Fish silhouette with a warm enamel
 -- color only for this marker. Its center is the actual normalized target;
 -- no species, hidden target data, conversion or local reward logic.
 local fish=T.icon(marker,"Fish",C(255,199,65));fish.Size=UDim2.fromScale(1,1);fish.Position=UDim2.fromScale(0,0)
 HudArt.SoftenOriginal(fish,"Fish",C(216,142,49));OriginalArt.SetEnabled(fish,true);sprite(fish,"SkillFish",true)
 local value=text(T,card,"CapturePercent","0%",20,false);value.TextXAlignment=Enum.TextXAlignment.Center
 local progress={Ratio=0}
 function progress:set(ratio)
  if not finite(ratio)then changed(value,"Text","—");self.Ratio=nil;return end
  ratio=math.clamp(ratio,0,1)
  if self.Ratio~=ratio then self.Ratio=ratio;changed(value,"Text",tostring(math.floor(ratio*100+1e-7)).."%")end
 end
 local q={Object=card,ChallengeTrack=track,ChallengeBand=band,ChallengeBandRim=bandRim,ChallengeMarker=marker,
  ChallengeProgress=progress,ChallengeProgressLabel=value}
 function q:layout(rect,extra)
  if not rect then return end
  extra=if finite(extra)then math.clamp(extra,0,12)else 0
  local key=table.concat({rect.X,rect.Y,rect.W,rect.H,extra},"|")
  if self.LayoutKey==key then return end;self.LayoutKey=key
  T.place(card,rect)
  local w,h=rect.W,rect.H;local pad=math.min(20,math.floor(w*.09))
  local trackH=math.clamp(h-23,24,32);local trackY=2;local labelY=trackY+trackH+2
  T.place(track,{X=pad,Y=trackY,W=math.max(1,w-2*pad),H=trackH})
  local markerSize=math.min(pad*2,trackH+6);marker.Size=UDim2.fromOffset(markerSize,markerSize)
  local labelH=math.max(10,math.min(24,h-labelY))
  T.place(value,{X=pad,Y=labelY,W=math.max(1,w-2*pad),H=labelH});fit(value,math.min(labelH,19+extra),13)
 end
 return q
end

local function restoreHudIcon(rec,T)
 local icon=rec.Icon
 if not icon then return end
 H.ClearSprite(icon)
 if icon:GetAttribute("TT_HudIconArtKey")==nil and icon:GetAttribute("TT_HudSoftOriginal")==nil then return end
 icon:ClearAllChildren()
 icon:SetAttribute("TT_HudIconArtKey",nil);icon:SetAttribute("TT_HudSoftOriginal",nil)
 icon:SetAttribute("TT_IllustratedIcon",nil);icon:SetAttribute("TT_IconArtKey",nil);icon:SetAttribute("TT_IconEnabled",nil)
 -- Dedicated replacements only target original recognized keys. Rebuild
 -- the exact approved non-flight icon in the same existing button frame.
 OriginalArt.Draw(icon,rec.IconKey,T.Colors.Ink,T.Colors)
 OriginalArt.SetEnabled(icon,rec.Enabled~=false)
end
local function dedicatedIcon(rec,T,role)
 local icon=rec.Icon
 if not icon then return end
 local actualAttack=role=="Attack"and(rec.Object.Name=="Weapon1"or rec.Object.Name=="Weapon2")
 local actualNet=rec.Object.Name=="Primary"and(rec.IconKey=="Grab"or rec.IconKey=="Claw")
 local actualDock=rec.Object.Name=="Primary"and rec.IconKey=="Home"
 local fixedIcon=rec.IconKey=="BubbleRepeater"or rec.IconKey=="SonicDisruptor"or rec.IconKey=="TetherHarpoon"or rec.IconKey=="ArcLance"
 local key=if actualAttack then (if fixedIcon then rec.IconKey else "AttackFist")elseif actualNet then "Net"elseif actualDock then "Dock"elseif rec.Object.Name=="AimToggle"then "Aim"else rec.IconKey
 local spriteKey=key
 if role=="Nav"or rec.Object.Name=="Sonar"or not HudArt.Keys[key]or not OriginalArt.Keys[rec.IconKey]then
  if icon:GetAttribute("TT_HudIconArtKey")~=nil then restoreHudIcon(rec,T)end
  HudArt.SoftenOriginal(icon,rec.IconKey);OriginalArt.SetEnabled(icon,rec.Enabled~=false);sprite(icon,spriteKey,rec.Enabled~=false);return
 end
 if icon:GetAttribute("TT_HudIconArtKey")~=key then
  icon:ClearAllChildren();icon:SetAttribute("TT_HudIconArtKey",nil);icon:SetAttribute("TT_HudSoftOriginal",nil)
  HudArt.Draw(icon,key)
  -- Keep the real installed tool/icon metadata and the Theme's existing
  -- enabled-state tint protocol; never change gameplay association.
  icon:SetAttribute("TT_IllustratedIcon",true);icon:SetAttribute("TT_IconArtKey",rec.IconKey);icon:SetAttribute("TT_IconEnabled",nil)
 end
 OriginalArt.SetEnabled(icon,rec.Enabled~=false);sprite(icon,spriteKey,rec.Enabled~=false)
end

-- One passive visual treatment for the actual existing moving thumb.
-- No additional InputBegan/Ended, no fake controls, no movement changes.
function H.StyleJoystick(j,T,right)
 if not j or not j.Object or not j.Knob or j.HudStyled then return j end
 j.HudStyled=true
 local b,k=j.Object,j.Knob;local p=T.Colors
 local previous=b:FindFirstChild(if right then "Icon_Sonar"else "Icon_Sub")
 if previous then previous.Visible=false end
 b.BackgroundColor3=p.White;b.BackgroundTransparency=.12;b:SetAttribute("HUDTransparency",.12)
 local baseEdge=b:FindFirstChildOfClass("UIStroke");if baseEdge then baseEdge.Color=p.Outline;baseEdge.Thickness=3.2;baseEdge.Transparency=.06 end
 T.gradient(b,C(51,145,207),C(6,32,85))
 local ring=passive(T,b,"JoystickOuterRing",5);ring.Position=UDim2.fromScale(.052,.052);ring.Size=UDim2.fromScale(.896,.896);T.round(ring,99);T.edge(ring,C(133,223,255),2.5,.08)
 local inner=passive(T,b,"JoystickInnerRing",5);inner.Position=UDim2.fromScale(.20,.20);inner.Size=UDim2.fromScale(.60,.60);T.round(inner,99);T.edge(inner,C(38,133,216),1.5,.25)
 k.BackgroundColor3=p.White;k.BackgroundTransparency=0;k.Active=false;k.Selectable=false;k.Interactable=false
 local knobEdge=k:FindFirstChildOfClass("UIStroke");if knobEdge then knobEdge.Color=p.Outline;knobEdge.Thickness=2.7;knobEdge.Transparency=0 end
 T.gradient(k,C(105,207,255),C(9,75,194))
 local knobRim=passive(T,k,"ThumbBevel",k.ZIndex+1);knobRim.Position=UDim2.fromScale(.055,.055);knobRim.Size=UDim2.fromScale(.89,.89);T.round(knobRim,99);T.edge(knobRim,C(130,224,255),1.4,.10)
 local glyph=passive(T,k,"ActualThumbGlyph",k.ZIndex+2);glyph.Position=UDim2.fromScale(.12,.12);glyph.Size=UDim2.fromScale(.76,.76)
 local thumbKey=if right then "LookStick"else "MoveStick";HudArt.Draw(glyph,thumbKey);sprite(glyph,thumbKey,true)
 j.HudGlyph=glyph
 return j
end

-- Style only the supplied real HUD buttons. Original T.button callbacks,
-- accepted state, input holds, icon swapping, focus and reduced-motion press
-- microanimation stay attached to the same live TextButton.
local function actionStyle(rec,T)
 local s=rec.HudVisual
 if not s or not s.Active then return end
 local p=T.Colors;local b=rec.Object;local role=s.Role
 local w,h=s.W,s.H;local d=math.max(24,math.min(w,h))
 local attack=role=="Attack";local capture=role=="Capture";local large=attack or capture
 local hasLabel=rec.Text.Text~=""
 local wide=capture and w>=100 and w>=h*1.6 and hasLabel
 local uniform=s.Uniform==true and not wide
 local enabled=rec.Enabled~=false;local selected=role=="Tool"and rec.Style=="primary"
 dedicatedIcon(rec,T,role)
 local category=T.Category[rec.IconKey] or T.Category.More
 local a,z,accent=C(41,198,255),C(14,72,196),C(141,239,255)
 if attack then
  if b.Name=="Weapon2"then a,z,accent=C(129,141,255),C(53,49,164),C(226,211,255)
  else a,z,accent=C(61,206,255),C(11,78,204),C(255,217,132)end
 elseif capture then a,z,accent=C(73,242,205),C(6,130,183),C(201,255,224)
 elseif role=="Secondary"then a,z,accent=C(55,176,249),C(13,64,164),C(147,222,255)
 elseif role=="Nav"then
  if rec.IconKey=="Cargo"then a,z,accent=C(255,201,77),C(184,94,30),C(255,239,170)
  elseif rec.IconKey=="Quest"then a,z,accent=C(163,117,253),C(95,50,185),C(235,216,255)
  else a,z,accent=C(77,184,255),C(31,83,213),C(176,240,255)end
 elseif rec.IconKey=="Ability"then a,z,accent=C(124,175,255),C(41,70,192),C(211,228,255)
 end
 if selected then a=a:Lerp(p.White,.16);z=z:Lerp(C(28,112,233),.18);accent=p.Gold end
 if rec.Style=="danger"then a,z,accent=C(255,118,88),C(188,47,83),C(255,215,181)
 elseif rec.Style=="gold"and not attack and not capture then a,z,accent=C(255,208,86),C(190,100,37),C(255,245,198)end
 if not enabled then a,z,accent=C(86,112,151),C(30,52,88),C(145,168,199) end
 local radius=math.floor(d*(if wide then .24 else .20)+.5)
 local rimWidth=if uniform then 3.5 elseif large then 3.9 else 3.0
 local hasFocus=false;pcall(function()hasFocus=game:GetService("GuiService").SelectedObject==b end)
 rec.Round.CornerRadius=UDim.new(0,radius)
 rec.Edge.Color=if enabled and hasFocus then p.Gold else C(5,17,49)
 rec.Edge.Thickness=if enabled and hasFocus then rimWidth+1 else rimWidth
 rec.Edge.Transparency=if enabled then 0 else .12
 rec.Gradient.Color=ColorSequence.new(a,z)
 b.BackgroundTransparency=0;b:SetAttribute("HUDTransparency",0)
 if s.InsetRound then s.InsetRound.CornerRadius=UDim.new(0,math.max(3,radius-3))end
 if s.InsetEdge then
  s.InsetEdge.Color=if enabled and hasFocus then p.White else accent
  s.InsetEdge.Thickness=if uniform then 2.2 elseif large then 2.3 else 1.7
  s.InsetEdge.Transparency=if enabled then .08 else .56
 end
 rec.Text.TextColor3=if enabled then p.White else p.Muted
 rec.Text.Font=Enum.Font.GothamBlack;rec.Text.TextStrokeColor3=textEdge
 rec.Text.TextStrokeTransparency=if enabled then .15 else .47
 rec.Text.TextWrapped=false;rec.Text.TextTruncate=Enum.TextTruncate.AtEnd
 -- The accepted challenge uses an intentionally wide Hold/Release touch
 -- target, not the square contextual Capture button. Spend that real lane
 -- on large horizontal text instead of squeezing it below a small glyph.
 if rec.Icon then changed(rec.Icon,"AnchorPoint",Vector2.zero)end
 changed(rec.Text,"AnchorPoint",Vector2.zero)
 if rec.Icon and wide then
  local glyph=math.min(40,math.max(24,math.floor(h*.75)))
  local left=math.max(7,math.floor(h*.15));local textLeft=left+glyph+7
  changed(rec.Icon,"Size",UDim2.fromOffset(glyph,glyph))
  changed(rec.Icon,"Position",UDim2.fromOffset(left,math.floor((h-glyph)*.5)))
  changed(rec.Text,"Position",UDim2.fromOffset(textLeft,3))
  changed(rec.Text,"Size",UDim2.fromOffset(math.max(1,w-textLeft-6),math.max(1,h-6)))
 elseif rec.Icon then
  local glyph=math.floor(d*(if not hasLabel then .72 elseif uniform then .61 elseif attack then .64 elseif capture then .61 else .57)+.5)
  if attack and not uniform then glyph=math.min(54,glyph)end
  local top=if uniform or large then 5 else 4
  if not hasLabel then top=math.floor((h-glyph)/2)end
  rec.Icon.Size=UDim2.fromOffset(glyph,glyph)
  rec.Icon.Position=UDim2.fromOffset(math.floor((w-glyph)/2),top)
  local ty=top+glyph-1
  rec.Text.Position=UDim2.fromOffset(4,ty);rec.Text.Size=UDim2.fromOffset(math.max(1,w-8),math.max(1,h-ty-4))
 else
  rec.Text.Position=UDim2.fromOffset(4,3);rec.Text.Size=UDim2.fromOffset(math.max(1,w-8),math.max(1,h-6))
 end
 local labelSize=if wide then math.clamp(math.floor(h*.34+.5),16,18)elseif uniform then math.clamp(math.floor(d*.20+.5),10,15)else math.clamp(math.floor(d*(if attack then .19 elseif capture then .20 else .23)),if large then 12 else 10,if attack then 16 elseif capture then 14 else 12)
 fit(rec.Text,labelSize,if wide then 12 elseif uniform then 9 elseif attack then 11 else 10)
 if s.Inlay then s.Inlay.BackgroundTransparency=if enabled then .36 else .74;s.Inlay.Visible=enabled end
 -- Low-profile deeply inset label band, not a separate actionable button.
 if not s.LabelPlate then
  s.LabelPlate=passive(T,b,"StyleBLabelPlate",6);T.round(s.LabelPlate,5);T.gradient(s.LabelPlate,C(22,69,142),C(7,25,73))
 end
 local plate=s.LabelPlate
 plate.BackgroundColor3=C(255,255,255);plate.BackgroundTransparency=if enabled then .37 else .44
 plate.Visible=hasLabel and not wide
 if plate.Visible then
  plate.Position=UDim2.fromOffset(5,math.max(4,rec.Text.Position.Y.Offset))
  plate.Size=UDim2.fromOffset(math.max(1,w-10),math.max(1,rec.Text.Size.Y.Offset+1))
 end
end
local function saveActionGeometry(rec)
 local t=rec.Text
 return {TextPosition=t.Position,TextSize=t.Size,TextAnchor=t.AnchorPoint,FontSize=t.TextSize,Wrapped=t.TextWrapped,Truncate=t.TextTruncate,Stroke=t.TextStrokeTransparency,StrokeColor=t.TextStrokeColor3,
  IconPosition=rec.Icon and rec.Icon.Position,IconSize=rec.Icon and rec.Icon.Size,IconAnchor=rec.Icon and rec.Icon.AnchorPoint}
end
function H.StyleAction(rec,T,role,rect,uniform)
 if type(rec)~="table"or not rec.Object or type(rec.set)~="function"then return end
 uniform=uniform==true
 local d=if role=="Attack"then 84 elseif role=="Capture"then 60 else 44
 local w,h=d,d
 if rect and finite(rect.W)and finite(rect.H)and rect.W>0 and rect.H>0 then w,h=rect.W,rect.H end
 local s=rec.HudVisual
 if not s then
  local inset=rec.Object:FindFirstChild("ButtonInset")
  local original=rec.set
  s={Active=true,Role=role,W=w,H=h,Uniform=uniform,T=T,OriginalSet=original,ReleaseIcon=H.ClearSprite,Saved=saveActionGeometry(rec),
   InsetRound=inset and inset:FindFirstChildOfClass("UICorner"),
   InsetEdge=inset and inset:FindFirstChildOfClass("UIStroke"),Inlay=rec.Object:FindFirstChild("Inlay")}
  rec.HudVisual=s
  function rec:set(label,enabled,kind,force)
   local oldLabel=self.RenderedLabel;local oldEnabled=self.RenderedEnabled;local oldKind=self.RenderedKind
   original(self,label,enabled,kind,force)
   if s.Active and(force or oldLabel~=self.RenderedLabel or oldEnabled~=self.RenderedEnabled or oldKind~=self.RenderedKind)then actionStyle(self,T)end
  end
  actionStyle(rec,T)
 elseif not s.Active then
  s.Saved=saveActionGeometry(rec);s.Active=true;s.Role=role;s.W=w;s.H=h;s.Uniform=uniform;actionStyle(rec,T)
 elseif s.Role~=role or s.W~=w or s.H~=h or s.Uniform~=uniform then
  s.Role=role;s.W=w;s.H=h;s.Uniform=uniform;actionStyle(rec,T)
 end
 return rec
end
function H.ResetAction(rec)
 local s=rec and rec.HudVisual
 if not s or not s.Active then return rec end
 s.Active=false;if s.LabelPlate then s.LabelPlate.Visible=false end;restoreHudIcon(rec,s.T)
 -- Shared dock/aquarium buttons leave this flight-only style without
 -- reconnecting callbacks or recursively wrapping their state methods.
 s.OriginalSet(rec,rec.Text.Text,rec.Enabled,rec.Style,true)
 local old=s.Saved
 if old then
  rec.Text.Position=old.TextPosition;rec.Text.Size=old.TextSize;rec.Text.AnchorPoint=old.TextAnchor;rec.Text.TextSize=old.FontSize
  rec.Text.TextWrapped=old.Wrapped;rec.Text.TextTruncate=old.Truncate;rec.Text.TextStrokeTransparency=old.Stroke;rec.Text.TextStrokeColor3=old.StrokeColor
  if rec.Icon and old.IconPosition and old.IconSize then rec.Icon.Position=old.IconPosition;rec.Icon.Size=old.IconSize;rec.Icon.AnchorPoint=old.IconAnchor end
 end
 return rec
end
return H
