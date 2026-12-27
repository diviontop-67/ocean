--!nonstrict
-- Flight-only HUD components. Existing Garage, title, collection and approved
-- illustrated icon trees are untouched. Values and button actions are supplied
-- by the actual accepted client presentation; this module owns no authority.
local H={}
local HudArt=require(script.Parent.OverhaulUIHudIconArt)
local OriginalArt=require(script.Parent.OverhaulUIIconArt)
local C=Color3.fromRGB
local textEdge=C(12,43,68)
local textEdgeTransparency=.55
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
 HudArt.SoftenOriginal(icon,iconKey);OriginalArt.SetEnabled(icon,true)
 local title=text(T,row,name.."Label",label,14,false)
 local number=text(T,row,name.."Number","—",14,true)
 local track=T.make("Frame",row,{Name="Track",BackgroundColor3=p.HudBottom,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=4})
 T.round(track,99);local rim=T.edge(track,p.Outline,1.7,.05)
 local fill=T.make("Frame",track,{Name="ActualFill",Size=UDim2.fromScale(0,1),BackgroundColor3=p.White,BorderSizePixel=0,ClipsDescendants=true,Active=false,Selectable=false,Interactable=false,ZIndex=5})
 T.round(fill,99)
 local gradient=T.gradient(fill,tone:Lerp(p.White,.22),tone)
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
 local size=math.clamp(math.floor(textH*.83)+(extra or 0),math.min(12,textH),math.min(18,textH))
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
 local track=T.make("Frame",card,{Name="SkillTrack",BackgroundColor3=C(5,33,62),BackgroundTransparency=.08,BorderSizePixel=0,ZIndex=7,Active=false,Selectable=false,Interactable=false,ClipsDescendants=false})
 track:SetAttribute("HUDTransparency",.08);T.round(track,8);T.edge(track,C(74,169,213),1.4,.08)
 local band=T.make("Frame",track,{Name="ControlBand",BackgroundColor3=p.White,BorderSizePixel=0,ZIndex=9,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(.4,1),Active=false,Selectable=false,Interactable=false})
 T.round(band,7);local bandRim=T.edge(band,p.Cyan,1.5,.05);T.gradient(band,C(69,221,183),C(15,149,137))
 local marker=passive(T,track,"MovingMarker",12);marker.AnchorPoint=Vector2.new(.5,.5);marker.Position=UDim2.fromScale(.5,.5)
 -- Existing approved generic tapered Fish silhouette with a warm enamel
 -- color only for this marker. Its center is the actual normalized target;
 -- no species, hidden target data, conversion or local reward logic.
 local fish=T.icon(marker,"Fish",C(255,199,65));fish.Size=UDim2.fromScale(1,1);fish.Position=UDim2.fromScale(0,0)
 HudArt.SoftenOriginal(fish,"Fish",C(216,142,49));OriginalArt.SetEnabled(fish,true)
 local value=text(T,card,"CapturePercent","0%",18,false);value.TextXAlignment=Enum.TextXAlignment.Center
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
 if not icon or (icon:GetAttribute("TT_HudIconArtKey")==nil and icon:GetAttribute("TT_HudSoftOriginal")==nil)then return end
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
 local key=if actualAttack then "AttackFist"elseif rec.Object.Name=="AimToggle"then "Aim"else rec.IconKey
 if role=="Nav"or rec.Object.Name=="Sonar"or not HudArt.Keys[key]or not OriginalArt.Keys[rec.IconKey]then
  if icon:GetAttribute("TT_HudIconArtKey")~=nil then restoreHudIcon(rec,T)end
  HudArt.SoftenOriginal(icon,rec.IconKey);OriginalArt.SetEnabled(icon,rec.Enabled~=false);return
 end
 if icon:GetAttribute("TT_HudIconArtKey")~=key then
  icon:ClearAllChildren();icon:SetAttribute("TT_HudIconArtKey",nil);icon:SetAttribute("TT_HudSoftOriginal",nil)
  HudArt.Draw(icon,key)
  -- Keep the real installed tool/icon metadata and the Theme's existing
  -- enabled-state tint protocol; never change gameplay association.
  icon:SetAttribute("TT_IllustratedIcon",true);icon:SetAttribute("TT_IconArtKey",rec.IconKey);icon:SetAttribute("TT_IconEnabled",nil)
 end
 OriginalArt.SetEnabled(icon,rec.Enabled~=false)
end

-- One passive visual treatment for the actual existing moving thumb.
-- No additional InputBegan/Ended, no fake controls, no movement changes.
function H.StyleJoystick(j,T,right)
 if not j or not j.Object or not j.Knob or j.HudStyled then return j end
 j.HudStyled=true
 local b,k=j.Object,j.Knob;local p=T.Colors
 local previous=b:FindFirstChild(if right then "Icon_Sonar"else "Icon_Sub")
 if previous then previous.Visible=false end
 b.BackgroundColor3=p.White;b.BackgroundTransparency=.26;b:SetAttribute("HUDTransparency",.26)
 local baseEdge=b:FindFirstChildOfClass("UIStroke");if baseEdge then baseEdge.Color=p.Outline;baseEdge.Thickness=3.2;baseEdge.Transparency=.06 end
 T.gradient(b,C(34,107,162),C(5,29,67))
 local ring=passive(T,b,"JoystickOuterRing",5);ring.Position=UDim2.fromScale(.052,.052);ring.Size=UDim2.fromScale(.896,.896);T.round(ring,99);T.edge(ring,C(65,177,244),1.7,.16)
 local inner=passive(T,b,"JoystickInnerRing",5);inner.Position=UDim2.fromScale(.20,.20);inner.Size=UDim2.fromScale(.60,.60);T.round(inner,99);T.edge(inner,C(28,92,144),1.3,.32)
 k.BackgroundColor3=p.White;k.BackgroundTransparency=0;k.Active=false;k.Selectable=false;k.Interactable=false
 local knobEdge=k:FindFirstChildOfClass("UIStroke");if knobEdge then knobEdge.Color=p.Outline;knobEdge.Thickness=2.7;knobEdge.Transparency=0 end
 T.gradient(k,C(59,142,224),C(9,57,137))
 local knobRim=passive(T,k,"ThumbBevel",k.ZIndex+1);knobRim.Position=UDim2.fromScale(.055,.055);knobRim.Size=UDim2.fromScale(.89,.89);T.round(knobRim,99);T.edge(knobRim,C(130,224,255),1.4,.10)
 local glyph=passive(T,k,"ActualThumbGlyph",k.ZIndex+2);glyph.Position=UDim2.fromScale(.12,.12);glyph.Size=UDim2.fromScale(.76,.76)
 HudArt.Draw(glyph,if right then "LookStick"else "MoveStick")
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
 local a,z=category[1],category[2]
 if attack then
  a=a:Lerp(p.Deep,.40);z=z:Lerp(p.Outline,.23)
 elseif capture then
  a=C(28,194,163);z=C(13,105,130)
 elseif role=="Secondary"then
  a=C(54,103,148);z=C(19,48,83)
 else
  a=a:Lerp(p.Deep,.14);z=z:Lerp(p.Outline,.13)
 end
 local accent=if capture then C(136,250,182)else category[1]:Lerp(p.White,.22)
 if not uniform then
  -- Brighter arcade enamel over a rich blue base, with separate vivid
  -- semantic icon colors rather than a muted monochrome instrument.
  if attack then a=category[1]:Lerp(C(20,72,155),.20);z=category[2]:Lerp(C(6,30,104),.13)
  elseif capture then a=C(32,220,193);z=C(11,113,174);accent=C(155,255,203)
  elseif role=="Secondary"then a=C(38,110,187);z=C(10,42,102);accent=C(79,198,255)
  elseif role=="Nav"and rec.IconKey=="Quest"then a=C(248,175,42);z=C(181,88,26);accent=C(255,233,130)
  else a=category[1]:Lerp(C(16,63,139),.10);z=category[2]:Lerp(C(6,28,90),.10)end
 end
 if selected then a=category[1];z=category[2];accent=p.Gold end
 if rec.Style=="danger"then a=C(231,81,76);z=C(149,36,66);accent=C(255,183,155)
 elseif rec.Style=="gold"and not attack and not capture then a=C(242,187,51);z=C(181,107,29);accent=p.White end
 if not enabled then a=p.SteelDark;z=p.PanelBottom;accent=p.Steel end
 local radius=math.floor(d*(if uniform then .23 elseif attack then .24 elseif capture then .25 else .22)+.5)
 local rimWidth=if uniform then 3.2 elseif large then 3.8 else 3.0
 local hasFocus=false;pcall(function()hasFocus=game:GetService("GuiService").SelectedObject==b end)
 rec.Round.CornerRadius=UDim.new(0,radius)
 rec.Edge.Color=if enabled and hasFocus then p.Gold else p.Outline
 rec.Edge.Thickness=if enabled and hasFocus then rimWidth+1 else rimWidth
 rec.Edge.Transparency=if enabled then 0 else .12
 rec.Gradient.Color=ColorSequence.new(a,z)
 b.BackgroundTransparency=0;b:SetAttribute("HUDTransparency",0)
 if s.InsetRound then s.InsetRound.CornerRadius=UDim.new(0,math.max(3,radius-3))end
 if s.InsetEdge then
  s.InsetEdge.Color=if enabled and hasFocus then p.White else accent
  s.InsetEdge.Thickness=if uniform then 1.9 elseif large then 2.5 else 1.8
  s.InsetEdge.Transparency=if enabled then .08 else .56
 end
 rec.Text.TextColor3=if enabled then p.White else p.Muted
 rec.Text.Font=Enum.Font.GothamBlack;rec.Text.TextStrokeColor3=textEdge
 rec.Text.TextStrokeTransparency=if enabled then textEdgeTransparency else .72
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
  local glyph=math.floor(d*(if not hasLabel then .72 elseif uniform then .60 elseif attack then .62 elseif capture then .61 else .60)+.5)
  local top=if uniform or large then 4 else 3
  if not hasLabel then top=math.floor((h-glyph)/2)end
  rec.Icon.Size=UDim2.fromOffset(glyph,glyph)
  rec.Icon.Position=UDim2.fromOffset(math.floor((w-glyph)/2),top)
  local ty=top+glyph-1
  rec.Text.Position=UDim2.fromOffset(3,ty);rec.Text.Size=UDim2.fromOffset(math.max(1,w-6),math.max(1,h-ty-2))
 else
  rec.Text.Position=UDim2.fromOffset(4,3);rec.Text.Size=UDim2.fromOffset(math.max(1,w-8),math.max(1,h-6))
 end
 local labelSize=if wide then math.clamp(math.floor(h*.32+.5),16,18)elseif uniform then math.clamp(math.floor(d*.19+.5),10,13)else math.clamp(math.floor(d*(if attack then .19 elseif capture then .21 else .24)),if large then 12 else 10,if attack then 16 elseif capture then 14 else 12)
 fit(rec.Text,labelSize,if wide then 12 elseif uniform then 9 elseif attack then 11 else 10)
 if s.Inlay then s.Inlay.BackgroundTransparency=if enabled then (if uniform then .30 else .18)else .70;s.Inlay.Visible=enabled end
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
  s={Active=true,Role=role,W=w,H=h,Uniform=uniform,T=T,OriginalSet=original,Saved=saveActionGeometry(rec),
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
 s.Active=false;restoreHudIcon(rec,s.T)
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
