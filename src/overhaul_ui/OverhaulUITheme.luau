--!nonstrict
-- Original marine instrument design: deep ink, sea-glass enamel, brass edging,
-- bold pictograms, concise type. All art is code-native, no external IDs.
local T={}
local Art=require(script.Parent.OverhaulUIIconArt)
local C=Color3.fromRGB
T.Colors={
 Ink=C(255,255,248),Text=C(233,246,249),Muted=C(187,215,222),Paper=C(24,42,59),White=C(255,255,255),
 Foam=C(56,88,109),Edge=C(98,166,196),Deep=C(12,31,46),Teal=C(38,219,232),Mint=C(83,232,82),
 Cyan=C(42,194,255),Gold=C(255,213,68),GoldDark=C(255,183,45),Green=C(108,243,91),
 Coral=C(255,70,75),CoralDark=C(255,120,108),Steel=C(151,181,197),Shadow=C(6,15,25),
 HudText=C(255,255,250),HudEdge=C(109,195,232),HudTop=C(45,84,117),HudBottom=C(13,35,58),HudMuted=C(204,227,233),
 DarkInk=C(13,23,32),Slate=C(40,65,87),SteelDark=C(50,77,98),Outline=C(5,9,18),
 PanelTop=C(31,60,83),PanelBottom=C(12,30,49),Accent=C(12,159,229)
}
local P=T.Colors
T.Rarity={Common=C(206,237,211),Uncommon=P.Mint,Rare=C(207,126,255),Boss=P.Coral,Apex=P.Gold,Legendary=P.Gold,Signature=P.Gold}
-- Rich category enamel, keyed to actual actions and panels. Bright color
-- is meaningful, not randomly assigned decorative noise.
T.Category={
 Quest={C(168,94,255),C(86,41,173)},Index={C(65,181,255),C(26,66,195)},Fish={C(75,224,125),C(13,124,101)},
 Cargo={C(255,188,68),C(181,100,38)},Map={C(58,223,193),C(11,117,151)},Home={C(91,197,245),C(30,95,183)},
 Build={C(255,185,49),C(192,103,30)},Hangar={C(53,185,255),C(25,89,206)},Sub={C(53,182,247),C(26,86,184)},
 Merchant={C(255,180,74),C(172,87,45)},Calendar={C(255,162,61),C(183,69,44)},Settings={C(91,162,223),C(42,82,145)},
 Manage={C(93,162,250),C(40,89,173)},Supplies={C(255,149,71),C(166,69,90)},Shield={C(47,170,255),C(26,80,194)},
 Sonar={C(33,214,250),C(17,109,197)},Ability={C(171,107,244),C(87,46,170)},Award={C(255,198,67),C(197,113,28)},
 More={C(88,125,174),C(34,63,111)},Weapon1={C(75,221,226),C(15,114,190)},Weapon2={C(173,129,255),C(70,58,171)},Grab={C(48,218,245),C(10,106,211)},BubbleRepeater={C(93,227,255),C(17,118,213)},SonicDisruptor={C(181,119,255),C(91,44,196)},TetherHarpoon={C(255,197,87),C(192,101,31)},ArcLance={C(78,238,194),C(12,139,145)}
}
local Gui=game:GetService('GuiService')
function T.transparency()local ok,v=pcall(function()return Gui.PreferredTransparency end);return if ok and type(v)=='number' then math.clamp(v,0,1) else 1 end
function T.textExtra()local ok,v=pcall(function()return Gui.PreferredTextSize end);if not ok then return 0 end;local name=tostring(v);return if name:find('Largest') then 12 elseif name:find('Larger') then 8 elseif name:find('Large') then 4 else 0 end
function T.reduced(player,settings)local ok,v=pcall(function()return Gui.ReducedMotionEnabled end);return (ok and v==true) or settings.ReducedMotion==true or player:GetAttribute('TT_ReducedMotion')==true end
-- One owned, cancelable micro-animation per actual node. No infinite tween,
-- no global flash or size outside the allocated touch/safe-area rectangle.
local pops=setmetatable({}, {__mode='k'})
function T.pop(node,kind,reduced)
 if not node then return end;local old=pops[node];if old then pcall(function()old:Cancel()end);pops[node]=nil end
 local scale=node:FindFirstChildOfClass('UIScale');if reduced then if scale then scale.Scale=1 end;return end
 scale=scale or T.make('UIScale',node,{Scale=1});scale.Scale=if kind=='receipt' then .93 elseif kind=='press' then .96 else .98
 local tween=game:GetService('TweenService'):Create(scale,TweenInfo.new(if kind=='receipt' then .28 elseif kind=='press' then .13 else .20,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{Scale=1});pops[node]=tween;pcall(function()tween.Completed:Once(function()if pops[node]==tween then pops[node]=nil end end)end);tween:Play()
end
local function pressReduced()local player=game:GetService('Players').LocalPlayer;return not player or T.reduced(player,{})end
function T.make(class,parent,props)
 local u=Instance.new(class);for k,v in pairs(props or {})do u[k]=v end;u.Parent=parent;return u
end
function T.place(o,r)
 o.Position=UDim2.fromOffset(r.X,r.Y);o.Size=UDim2.fromOffset(r.W,r.H);return o
end
function T.round(o,size)return T.make('UICorner',o,{CornerRadius=UDim.new(0,size or 14)})end
function T.edge(o,color,thickness,transparency)return T.make('UIStroke',o,{Color=color or P.Edge,Thickness=thickness or 1.5,Transparency=transparency or 0,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})end
function T.gradient(o,top,bottom,rotation)return T.make('UIGradient',o,{Color=ColorSequence.new(top,bottom),Rotation=rotation or 90})end
function T.label(parent,text,size,opts)
 opts=opts or {}
 return T.make('TextLabel',parent,{Name=opts.Name or 'Label',BackgroundTransparency=1,BorderSizePixel=0,Text=text or '',TextColor3=opts.Color or P.Ink,Font=if opts.Bold then Enum.Font.GothamBold else Enum.Font.BuilderSansMedium,TextStrokeColor3=P.Outline,TextStrokeTransparency=if opts.Bold then .24 else .72,TextSize=size or 16,TextWrapped=opts.Wrap==true,TextTruncate=if opts.Wrap then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,TextXAlignment=opts.X or Enum.TextXAlignment.Left,TextYAlignment=opts.Y or Enum.TextYAlignment.Center,Size=opts.Size or UDim2.fromScale(1,1),ZIndex=opts.Z or (if parent:IsA('GuiObject') then parent.ZIndex+1 else 1)})
end
function T.panel(parent,name,style)
 local o=T.make('Frame',parent,{Name=name,BackgroundColor3=P.White,BorderSizePixel=0,ZIndex=2})
 local dark=style=='dark' or style=='hud';local solid=style=='solid';local radius=if solid then 13 elseif dark then 14 else 9
 T.round(o,radius);T.edge(o,P.Outline,if solid then 3.4 else 2.6,.02)
 T.gradient(o,if dark then P.HudTop elseif solid then P.PanelTop else P.Slate,if dark then P.HudBottom elseif solid then P.PanelBottom else P.Paper)
 o.BackgroundTransparency=if dark then .12*T.transparency() else 0;o:SetAttribute('HUDTransparency',if dark then .12 else 0)
 local inset=T.make('Frame',o,{Name='InsetRim',Position=UDim2.fromOffset(3,3),Size=UDim2.new(1,-6,1,-6),BackgroundTransparency=1,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=3})
 T.round(inset,math.max(3,radius-3));T.edge(inset,P.HudEdge,if solid then 1.7 else 1.1,if solid then .24 elseif dark then .45 else .52)
 if solid then
  local accent=T.make('Frame',o,{Name='Highlight',Position=UDim2.new(0,16,0,4),Size=UDim2.new(.22,0,0,2),BackgroundColor3=P.Cyan,BackgroundTransparency=.17,BorderSizePixel=0,ZIndex=3});T.round(accent,2)
 end
 return o
end
-- Unboxed read-only instrument labels; important meters/buttons retain
-- their thick, high-contrast frame.
function T.instrumentLabel(o)
 for _,child in ipairs(o:GetChildren())do if child:IsA('UIGradient') or child:IsA('UIStroke') or child.Name=='InsetRim' or child.Name=='Highlight' then child:Destroy()end end
 o.BackgroundColor3=P.HudBottom;o.BackgroundTransparency=1;o:SetAttribute('HUDTransparency',1)
end
local function shape(p,x,y,w,h,clr,rot,rad,trans)
 local a=T.make('Frame',p,{Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),BackgroundColor3=clr,BackgroundTransparency=trans or 0,BorderSizePixel=0,Rotation=rot or 0,ZIndex=p.ZIndex+1});T.make('UICorner',a,{CornerRadius=UDim.new(rad or 1,0)});return a
end
function T.icon(parent,key,color)
 local i=T.make('Frame',parent,{Name='Icon_'..key,BackgroundTransparency=1,BorderSizePixel=0,ZIndex=parent.ZIndex+2});local c=color or P.Ink
 if Art.Draw(i,key,c,P)then return i end
 local function s(x,y,w,h,r,radius,a)local node=shape(i,x,y,w,h,c,r,radius,a);node:SetAttribute("TintRole","Primary");return node end
 local function cut(x,y,w,h,r,radius)local node=shape(i,x,y,w,h,P.DarkInk,r,radius);node:SetAttribute("TintRole","Cut");return node end
 if key=='Coin' then
  local rim=shape(i,.10,.10,.80,.80,P.GoldDark,0,1);T.edge(rim,P.Shadow,1,.20);local disc=shape(i,.15,.12,.70,.70,P.Gold,0,1);T.edge(disc,P.GoldDark,1.25);T.gradient(disc,P.White:Lerp(P.Gold,.68),P.Gold);shape(i,.25,.23,.49,.49,P.Gold,0,1);shape(i,.44,.28,.12,.42,P.GoldDark,0,.4);shape(i,.34,.42,.32,.10,P.GoldDark,0,.4);shape(i,.22,.16,.27,.07,P.White, -18,.6,.3)
 elseif key=='Fish' or key=='Index' then
  s(.05,.34,.30,.34,45,.13);local body=s(.22,.27,.61,.47,0,1);T.edge(body,P.Shadow,1,.35);s(.36,.19,.21,.18,-24,.2);s(.38,.64,.14,.14,22,.2);shape(i,.32,.36,.30,.07,P.Cyan,0,.5,.23);cut(.64,.39,.105,.105,0,1)
 elseif key=='Home' then s(.13,.23,.74,.19,0,.2);s(.24,.34,.52,.53,0,.16);s(.32,.16,.36,.30,45,.13);cut(.43,.56,.15,.31,0,.2)
 elseif key=='Build' then
  s(.08,.57,.84,.27,0,.14);s(.15,.29,.30,.27,0,.12);s(.53,.29,.30,.27,0,.12);cut(.45,.57,.08,.25,0,0);shape(i,.22,.23,.55,.10,P.Gold,0,.1)
 elseif key=='Award' then
  local medal=s(.22,.08,.56,.56,0,1);T.edge(medal,P.GoldDark,1.4);shape(i,.28,.16,.44,.44,P.Gold,0,1);shape(i,.39,.27,.22,.22,P.White,45,.12,.2);s(.30,.57,.14,.31,12,.1);s(.56,.57,.14,.31,-12,.1)
 elseif key=='Rare' then
  local gem=shape(i,.23,.20,.54,.54,P.Cyan,45,.10);T.edge(gem,P.GoldDark,1.2);shape(i,.27,.20,.39,.29,P.White,45,.09,.20);shape(i,.48,.43,.23,.23,P.Teal,45,.12,.25);shape(i,.75,.07,.09,.27,P.Gold,45,.3);shape(i,.66,.16,.27,.09,P.Gold,45,.3)
 elseif key=='Shield' then s(.18,.12,.64,.58,0,.26);s(.26,.45,.48,.39,45,.2);shape(i,.28,.23,.18,.28,P.Cyan,0,.3,.25);cut(.43,.27,.14,.42,0,.35)
 elseif key=='Hull' or key=='Sub' then s(.13,.34,.74,.38,0,1);s(.38,.21,.27,.24,0,.35);shape(i,.61,.42,.15,.15,P.Cyan,0,1);s(.06,.42,.13,.18,0,.2)
 elseif key=='Sonar' then local a=s(.10,.10,.8,.8,0,1,.78);T.edge(a,c,2);local b=s(.29,.29,.42,.42,0,1,.78);T.edge(b,c,2);s(.47,.45,.35,.08,-45,1);s(.43,.43,.14,.14,0,1)
 elseif key=='Ability' then s(.45,.08,.15,.84,28,.2);s(.16,.43,.68,.17,-12,.2);shape(i,.59,.18,.10,.18,P.Gold,30,.2)
 elseif key=='RollLeft' or key=='RollRight' then local a=s(.18,.18,.64,.64,0,1,.85);T.edge(a,c,2);s(if key=='RollLeft' then .11 else .64,.35,.24,.17,if key=='RollLeft' then -34 else 34,.2);s(if key=='RollLeft' then .12 else .63,.49,.24,.14,if key=='RollLeft' then 34 else -34,.2)
 elseif key=='Up' or key=='Down' then local r=if key=='Up' then 0 else 180;s(.44,.13,.12,.76,r,.3);s(.22,if key=='Up' then .28 else .60,.35,.12,-45,.3);s(.43,if key=='Up' then .28 else .60,.35,.12,45,.3)
 elseif key=='ReLevel' then
  local ring=s(.11,.11,.78,.78,0,1,.86);T.edge(ring,c,1.7);s(.15,.45,.70,.10,0,.5);s(.40,.34,.20,.08,0,.2);s(.40,.58,.20,.08,0,.2);shape(i,.44,.44,.12,.12,P.Gold,0,1)
 elseif key=='Map' then
  local m=s(.12,.20,.76,.60,-5,.13);T.edge(m,P.Outline,1.8);cut(.37,.23,.07,.54,-5,.16);cut(.62,.22,.07,.55,-5,.16);shape(i,.24,.37,.43,.065,P.Gold,-26,.5);shape(i,.53,.32,.16,.16,P.Mint,0,1)
 elseif key=='Cargo' then
  local box=s(.14,.27,.72,.57,0,.10);T.edge(box,P.Outline,1.6);cut(.20,.45,.60,.065,0,.10);cut(.45,.30,.10,.48,0,.10);shape(i,.36,.10,.28,.18,P.Gold,0,.23);shape(i,.60,.52,.13,.13,P.Gold,0,1)
 elseif key=='Settings' then
  local gear=s(.20,.20,.60,.60,0,1);T.edge(gear,P.Outline,1.5);for n=0,3 do shape(i,.43,.08,.14,.84,c,n*45,.3)end;cut(.35,.35,.30,.30,0,1);shape(i,.44,.44,.12,.12,P.Gold,0,1)
 elseif key=='Merchant' then
  s(.18,.14,.64,.22,0,.10);s(.23,.30,.54,.55,0,.16);cut(.36,.44,.28,.20,0,.15);shape(i,.12,.19,.76,.14,P.Gold,0,.25);shape(i,.36,.71,.28,.10,P.Cyan,0,.10)
 elseif key=='Calendar' then s(.17,.17,.66,.67,0,.14);cut(.24,.36,.52,.40,0,.07);shape(i,.28,.10,.08,.24,P.Gold,0,.25);shape(i,.64,.10,.08,.24,P.Gold,0,.25);shape(i,.44,.45,.12,.12,P.Gold,0,.14)
 elseif key=='More' then for n=0,2 do s(.12+n*.29,.41,.18,.18,0,1)end
 elseif key=='Close' then s(.14,.44,.72,.12,45,1);s(.14,.44,.72,.12,-45,1)
 elseif key=='Quest' then local page=s(.20,.09,.60,.82,0,.18);T.edge(page,P.Shadow,1,.35);shape(i,.25,.15,.48,.09,P.Gold,0,.3);cut(.31,.33,.38,.08,0,1);cut(.31,.50,.38,.08,0,1);cut(.31,.67,.26,.08,0,1)
 elseif key=='Supplies' then s(.20,.25,.60,.61,0,.22);s(.33,.10,.34,.23,0,.25);cut(.33,.42,.34,.21,0,.2)
 elseif key=='Manage' then s(.16,.15,.68,.70,0,.18);for n=0,2 do cut(.28,.30+n*.19,.44,.08,0,1)end
 elseif key=='Hangar' then s(.12,.25,.76,.62,0,.24);cut(.24,.42,.52,.44,0,.22);shape(i,.28,.56,.44,.21,P.Cyan,0,1);shape(i,.44,.47,.15,.10,P.Gold,0,.4)
 elseif key=='BubbleRepeater' then local q=s(.23,.28,.48,.48,0,1,.20);T.edge(q,c,1.5);shape(i,.56,.13,.24,.24,P.Cyan,0,1);shape(i,.13,.64,.17,.17,P.Cyan,0,1);cut(.35,.38,.12,.12,0,1)
 elseif key=='SonicDisruptor' then for j=0,2 do local q=s(.17+j*.12,.14+j*.13,.69-j*.24,.69-j*.24,0,1,.84);T.edge(q,c,1.4)end;shape(i,.45,.46,.11,.11,P.Gold,0,1)
 elseif key=='TetherHarpoon' then local q=s(.16,.16,.68,.68,0,1,.82);T.edge(q,c,1.5);s(.27,.45,.46,.11,-35,.4);s(.57,.29,.18,.18,45,.12);shape(i,.25,.59,.17,.17,P.Gold,0,1)
 elseif key=='ArcLance' then s(.44,.13,.15,.74,26,.2);s(.18,.43,.65,.14,-12,.2);shape(i,.62,.14,.14,.14,P.Cyan,0,1)
 elseif key=='Weapon1' or key=='Weapon2' then s(.17,.33,.65,.34,0,1);cut(.32,.41,.35,.18,0,1)
 elseif key=='Grab' then s(.18,.19,.18,.6,-18,.4);s(.64,.19,.18,.6,18,.4);s(.32,.62,.36,.20,0,.25)
 else s(.15,.15,.7,.7,0,1);cut(.39,.39,.22,.22,0,1) end
 return i
end
-- Semantic receipt seal: one lightweight instrument badge, never a second
-- notification/panel. Tiny highlights live INSIDE the allocated round badge.
function T.receiptSeal(parent,name)
 local box=T.make('Frame',parent,{Name=name,Visible=false,Active=false,BackgroundColor3=P.HudBottom,BackgroundTransparency=.08,BorderSizePixel=0,ZIndex=parent.ZIndex+1});T.round(box,99);local rim=T.edge(box,P.Gold,1.6,.24)
 local icon=T.icon(box,'Award',P.Gold);icon.Position=UDim2.fromScale(.15,.15);icon.Size=UDim2.fromScale(.70,.70)
 local glints={};for j=1,3 do local a=T.make('Frame',box,{Name='Gleam'..j,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(({.17,.79,.82})[j],({.23,.15,.77})[j]),Size=UDim2.fromOffset(3,3),Rotation=45,BackgroundColor3=P.White,BackgroundTransparency=1,BorderSizePixel=0,ZIndex=box.ZIndex+4});glints[j]=a end
 local rec={Object=box,Rim=rim,Icon=icon,Key='Award',Tone=P.Gold,Glints=glints}
 function rec:set(key,tone)
  if key~=self.Key or tone~=self.Tone then self.Icon:Destroy();self.Icon=T.icon(box,key,tone);self.Icon.Position=UDim2.fromScale(.15,.15);self.Icon.Size=UDim2.fromScale(.70,.70);self.Key=key;self.Tone=tone;rim.Color=tone end
 end
 function rec:animate(age,reduced,major)
  local phase=if reduced then 1 else math.clamp(age/.62,0,1);rim.Thickness=if reduced then 1.6 else 1.6+(1-phase)*1.4;rim.Transparency=.18+.15*phase
  for j,a in ipairs(glints)do local value=if reduced or not major then 0 else math.max(0,1-math.abs(phase*2.5-(.45+j*.22))/.45);a.BackgroundTransparency=1-value*.75 end
 end
 return rec
end
function T.button(parent,name,text,style,icon,callback)
 local b=T.make('TextButton',parent,{Name=name,Text='',AutoButtonColor=false,BackgroundColor3=P.White,BorderSizePixel=0,Selectable=true,Active=true,ZIndex=4})
 local r=T.round(b,13);local e=T.edge(b,P.Outline,3.25);local g=T.gradient(b,P.HudTop,P.HudBottom)
 local inner=T.make('Frame',b,{Name='ButtonInset',Position=UDim2.fromOffset(3,3),Size=UDim2.new(1,-6,1,-6),BackgroundTransparency=1,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=5});local innerRound=T.round(inner,10);local innerEdge=T.edge(inner,P.Cyan,1.5,.24)
 local bottom=T.make('Frame',b,{Name='LowerBevel',Position=UDim2.new(.12,0,1,-6),Size=UDim2.new(.76,0,0,3),BackgroundColor3=P.Outline,BackgroundTransparency=.65,BorderSizePixel=0,Active=false,ZIndex=5});T.round(bottom,2)
 local lip=T.make('Frame',b,{Name='Inlay',Position=UDim2.new(.14,0,0,5),Size=UDim2.new(.72,0,0,2),BackgroundColor3=P.White,BackgroundTransparency=.72,BorderSizePixel=0,ZIndex=5});T.round(lip,2)
 local i=icon and T.icon(b,icon,P.Ink) or nil
 local l=T.label(b,text,16,{Name='ButtonText',Bold=true,X=Enum.TextXAlignment.Center,Z=7,Wrap=true});l.Font=Enum.Font.GothamBlack
 if i then i.Size=UDim2.fromOffset(23,23);i.Position=UDim2.new(.5,-12,0,5);l.Position=UDim2.new(0,4,0,24);l.Size=UDim2.new(1,-8,1,-26);l.TextSize=12 else l.Position=UDim2.fromOffset(7,3);l.Size=UDim2.new(1,-14,1,-6) end
 local rec={Object=b,Text=l,Icon=i,IconKey=icon,Edge=e,Gradient=g,Round=r,Style=style,Enabled=true}
 function rec:set(label,enabled,kind,force)
  if not force and self.RenderedLabel==label and self.RenderedEnabled==(enabled~=false) and self.RenderedKind==(kind or self.Style) then return end
  self.RenderedLabel=label;self.RenderedEnabled=enabled~=false;self.RenderedKind=kind or self.Style
  self.Text.Text=label or '';self.Enabled=enabled~=false;local k=kind or self.Style
  self.Style=k;b.Active=self.Enabled;b.Selectable=self.Enabled;b.Interactable=self.Enabled
  local a,z,c,stroke=P.SteelDark,P.Slate,P.White,P.Outline
  if k=='primary' then a,z,c=C(57,222,255),C(8,103,216),P.White
  elseif k=='gold' then a,z,c=C(255,224,81),C(238,149,23),P.White
  elseif k=='danger' then a,z,c=C(255,108,92),C(196,39,63),P.White
  elseif k=='dark' or k=='hud' then a,z,c=P.HudTop,P.HudBottom,P.HudText end
  local medallion=name=='Ability' or name=='Weapon1' or name=='Weapon2' or name=='Sonar' or name=='AimToggle' or name=='RollLeft' or name=='RollRight' or name=='Rise' or name=='Dive' or name=='Secondary'
  local category=(k=='hud' or k=='paper' or medallion and k=='primary') and T.Category[self.IconKey]
  if category then a,z=category[1],category[2]end
  local radius=if medallion then 26 elseif k=='primary' or k=='gold' or k=='danger' then 13 elseif k=='hud' and (self.IconKey=='More' or self.IconKey=='Map') then 24 elseif k=='hud' then 12 elseif k=='dark' then 12 else 9
  r.CornerRadius=UDim.new(0,radius);innerRound.CornerRadius=UDim.new(0,math.max(3,radius-3));lip.Visible=self.Enabled;lip.BackgroundColor3=P.White;lip.BackgroundTransparency=if self.Enabled and (category or k=='primary' or k=='gold' or k=='danger') then .24 else .58
  if not self.Enabled then a,z,c,stroke=P.SteelDark,P.PanelBottom,P.Muted,P.Outline end
  b.BackgroundTransparency=if (k=='hud' or k=='dark') and not category then .07*T.transparency() else 0;b:SetAttribute('HUDTransparency',if (k=='hud' or k=='dark') and not category then .07 else 0)
  e.Transparency=if self.Enabled then 0 else .26;b.BackgroundColor3=P.White;g.Color=ColorSequence.new(a,z);e.Color=stroke;l.TextColor3=c
  innerEdge.Color=if self.Enabled then (if medallion then P.Gold else a:Lerp(P.White,.56)) else P.Steel;innerEdge.Thickness=if medallion then 2 else 1.5;innerEdge.Transparency=if self.Enabled then .12 else .66
  bottom.Visible=self.Enabled
  if i then
   Art.SetEnabled(i,self.Enabled)
   -- Art.draw uses immutable multicolor surfaces. Only the simpler fallback
   -- glyphs opt in to these tints.
   for _,node in ipairs(i:GetDescendants())do
    if node:IsA('Frame') and node:GetAttribute('TintRole')=='Primary' then node.BackgroundColor3=if self.Enabled then c else P.Steel;local edge=node:FindFirstChildOfClass('UIStroke');if edge then edge.Color=P.Outline end
    elseif node:IsA('Frame') and node:GetAttribute('TintRole')=='Cut' then node.BackgroundColor3=P.Deep end
   end
  end
  e.Thickness=if self.Enabled and game:GetService('GuiService').SelectedObject==b then 3.8 else 3.0
  l.TextStrokeColor3=P.Outline;l.TextStrokeTransparency=if self.Enabled then .05 else .40
 end
 function rec:setIcon(key)
  if not i or key==self.IconKey then return end;local position,size=i.Position,i.Size;if self.HudVisual and type(self.HudVisual.ReleaseIcon)=="function"then self.HudVisual.ReleaseIcon(i)end;i:Destroy();i=T.icon(b,key,P.Ink);i.Position=position;i.Size=size;self.Icon=i;self.IconKey=key;self:set(l.Text,self.Enabled,self.Style,true)
 end
 b.SelectionGained:Connect(function()if rec.Enabled then e.Thickness=3.8;innerEdge.Color=P.White;e.Color=P.Gold end end)
 b.SelectionLost:Connect(function()rec:set(l.Text,rec.Enabled,rec.Style,true)end)
 if b.MouseEnter then b.MouseEnter:Connect(function()if rec.Enabled then innerEdge.Color=P.White;innerEdge.Transparency=.02 end end)end
 if b.MouseLeave then b.MouseLeave:Connect(function()rec:set(l.Text,rec.Enabled,rec.Style,true)end)end
 b.Activated:Connect(function()if rec.Enabled and callback then T.pop(b,'press',pressReduced());callback()end end)
 rec:set(text,true,style);return rec
end
function T.bar(parent,name,color,height)
 local f=T.make('Frame',parent,{Name=name,BackgroundColor3=P.HudBottom,BorderSizePixel=0,ZIndex=4,Size=UDim2.new(1,0,0,height or 10)});T.round(f,99);if (height or 10)>=7 then T.edge(f,P.Outline,1.7,.05)end
 local fill=T.make('Frame',f,{Name='Fill',BackgroundColor3=P.White,Size=UDim2.fromScale(0,1),BorderSizePixel=0,ZIndex=5});T.round(fill,99);local g=T.gradient(fill,color,P.White:Lerp(color,.85));local r={Object=f,Fill=fill,Gradient=g}
 function r:set(value,clr)self.Fill.Size=UDim2.fromScale(math.clamp(value or 0,0,1),1);if clr then g.Color=ColorSequence.new(clr,clr:Lerp(P.White,.22))end end
 return r
end
function T.scroller(parent,name,r)
 local s=T.make('ScrollingFrame',parent,{Name=name,BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=6,ScrollBarImageColor3=P.HudEdge,ClipsDescendants=true,ZIndex=4});T.place(s,r);s:SetAttribute('ContentWidth',r.W)
 T.make('UIListLayout',s,{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder});T.make('UIPadding',s,{PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,8),PaddingRight=UDim.new(0,9),PaddingLeft=UDim.new(0,2)})
 return s
end
return T
