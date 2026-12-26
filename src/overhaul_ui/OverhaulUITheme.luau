--!nonstrict
-- Original aqua-arcade interface: embossed shells, inlaid sea-glass, expressive
-- large type, friendly geometry. All art is code-native (no external image IDs).
local T={}
local C=Color3.fromRGB
T.Colors={Ink=C(25,53,61),Text=C(38,73,80),Muted=C(88,118,118),Paper=C(244,246,237),White=C(255,254,246),Foam=C(221,238,229),Edge=C(167,199,188),Deep=C(12,48,60),Teal=C(30,123,128),Mint=C(102,203,169),Cyan=C(128,213,232),Gold=C(232,194,114),GoldDark=C(140,96,39),Green=C(39,122,82),Coral=C(239,118,105),CoralDark=C(150,56,53),Steel=C(163,185,182),Shadow=C(9,28,39),HudText=C(235,244,232),HudEdge=C(126,174,169),HudTop=C(23,68,77),HudBottom=C(10,39,52),HudMuted=C(180,210,201)}
local P=T.Colors
T.Rarity={Common=P.Green,Uncommon=P.Teal,Rare=C(120,84,166),Boss=P.CoralDark,Apex=P.GoldDark,Legendary=P.GoldDark,Signature=P.GoldDark}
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
 return T.make('TextLabel',parent,{Name=opts.Name or 'Label',BackgroundTransparency=1,BorderSizePixel=0,Text=text or '',TextColor3=opts.Color or P.Ink,Font=if opts.Bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSansMedium,TextSize=size or 16,TextWrapped=opts.Wrap==true,TextTruncate=if opts.Wrap then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,TextXAlignment=opts.X or Enum.TextXAlignment.Left,TextYAlignment=opts.Y or Enum.TextYAlignment.Center,Size=opts.Size or UDim2.fromScale(1,1),ZIndex=opts.Z or (if parent:IsA('GuiObject') then parent.ZIndex+1 else 1)})
end
function T.panel(parent,name,style)
 local o=T.make('Frame',parent,{Name=name,BackgroundColor3=P.Paper,BorderSizePixel=0,ZIndex=2})
 local dark=style=='dark' or style=='hud';local solid=style=='solid'
 o.BackgroundColor3=P.White
 T.round(o,if solid then 20 elseif dark then 13 else 12);T.edge(o,if dark then P.HudEdge else P.Edge,if solid then 2 else 1,if dark then .42 elseif solid then .08 else .25)
 T.gradient(o,if dark then P.HudTop else P.White,if dark then P.HudBottom elseif solid then P.Paper else P.White:Lerp(P.Foam,.32))
 o.BackgroundTransparency=if dark then .16*T.transparency() else 0;o:SetAttribute("HUDTransparency",if dark then .16 else 0)
 if dark or solid then local lip=T.make('Frame',o,{Name='Highlight',Position=UDim2.new(0,12,0,2),Size=UDim2.new(1,-24,0,1),BackgroundColor3=if solid then P.Gold else P.HudEdge,BackgroundTransparency=if dark then .5 else .15,BorderSizePixel=0,ZIndex=3});T.round(lip,2)end
 return o
end
local function shape(p,x,y,w,h,clr,rot,rad,trans)
 local a=T.make('Frame',p,{Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),BackgroundColor3=clr,BackgroundTransparency=trans or 0,BorderSizePixel=0,Rotation=rot or 0,ZIndex=p.ZIndex+1});T.make('UICorner',a,{CornerRadius=UDim.new(rad or 1,0)});return a
end
function T.icon(parent,key,color)
 local i=T.make('Frame',parent,{Name='Icon_'..key,BackgroundTransparency=1,BorderSizePixel=0,ZIndex=parent.ZIndex+2});local c=color or P.Ink
 local function s(x,y,w,h,r,radius,a)local node=shape(i,x,y,w,h,c,r,radius,a);node:SetAttribute("TintRole","Primary");return node end
 local function cut(x,y,w,h,r,radius)local node=shape(i,x,y,w,h,P.White,r,radius);node:SetAttribute("TintRole","Cut");return node end
 if key=='Coin' then
  local rim=shape(i,.10,.10,.80,.80,P.GoldDark,0,1);T.edge(rim,P.Shadow,1,.20);local disc=shape(i,.15,.12,.70,.70,P.Gold,0,1);T.edge(disc,P.GoldDark,1.25);T.gradient(disc,P.White:Lerp(P.Gold,.68),P.Gold);shape(i,.25,.23,.49,.49,P.Gold,0,1);shape(i,.44,.28,.12,.42,P.GoldDark,0,.4);shape(i,.34,.42,.32,.10,P.GoldDark,0,.4);shape(i,.22,.16,.27,.07,P.White, -18,.6,.3)
 elseif key=='Fish' or key=='Index' then
  local tail=s(.05,.34,.30,.34,45,.13);local body=s(.22,.27,.61,.47,0,1);T.edge(body,P.Shadow,1,.35);s(.36,.19,.21,.18,-24,.2);s(.38,.64,.14,.14,22,.2);shape(i,.32,.36,.30,.07,P.Cyan,0,.5,.23);cut(.64,.39,.105,.105,0,1)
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
 local b=T.make('TextButton',parent,{Name=name,Text='',AutoButtonColor=false,BackgroundColor3=P.Paper,BorderSizePixel=0,Selectable=true,Active=true,ZIndex=4})
 local r=T.round(b,16);local e=T.edge(b,P.Edge,1.4);local g=T.gradient(b,P.White,P.Foam)
 local lip=T.make('Frame',b,{Name='Inlay',Position=UDim2.new(.17,0,0,3),Size=UDim2.new(.66,0,0,1),BackgroundColor3=P.White,BackgroundTransparency=.72,BorderSizePixel=0,ZIndex=5});T.round(lip,2)
 local i=icon and T.icon(b,icon,P.Ink) or nil
 local l=T.label(b,text,15,{Name='ButtonText',Bold=true,X=Enum.TextXAlignment.Center,Z=7,Wrap=true})
 if i then i.Size=UDim2.fromOffset(23,23);i.Position=UDim2.new(.5,-12,0,5);l.Position=UDim2.new(0,4,0,24);l.Size=UDim2.new(1,-8,1,-26);l.TextSize=12 else l.Position=UDim2.fromOffset(7,3);l.Size=UDim2.new(1,-14,1,-6) end
 local rec={Object=b,Text=l,Icon=i,IconKey=icon,Edge=e,Gradient=g,Round=r,Style=style,Enabled=true}
 function rec:set(label,enabled,kind,force)
  if not force and self.RenderedLabel==label and self.RenderedEnabled==(enabled~=false) and self.RenderedKind==(kind or self.Style) then return end
  self.RenderedLabel=label;self.RenderedEnabled=enabled~=false;self.RenderedKind=kind or self.Style
  self.Text.Text=label or '';self.Enabled=enabled~=false;local k=kind or self.Style
  self.Style=k;b.Active=self.Enabled;b.Selectable=self.Enabled;b.Interactable=self.Enabled
  local a,z,c,stroke=P.White,P.Foam,P.Ink,P.Edge
  if k=='primary' then a,z,c,stroke=Color3.fromRGB(46,146,146),Color3.fromRGB(20,98,112),P.White,P.HudEdge elseif k=='gold' then a,z,c,stroke=Color3.fromRGB(243,212,143),P.Gold,P.Ink,P.GoldDark elseif k=='danger' then a,z,c,stroke=Color3.fromRGB(255,223,211),Color3.fromRGB(242,186,175),P.CoralDark,P.CoralDark elseif k=='dark' or k=='hud' then a,z,c,stroke=P.HudTop,P.HudBottom,P.HudText,P.HudEdge end
  r.CornerRadius=UDim.new(0,if k=='primary' or k=='gold' then 23 elseif k=='dark' or k=='hud' then 17 else 12);lip.Visible=k=='primary' or k=='gold' or k=='dark' or k=='hud';lip.BackgroundColor3=if k=='gold' then P.White else P.Cyan;lip.BackgroundTransparency=if k=='primary' or k=='gold' then .45 else .72
  if not self.Enabled then if k=='dark' or k=='hud' then a,z,c,stroke=P.HudBottom,P.Shadow,P.HudMuted,P.HudEdge else a,z,c,stroke=Color3.fromRGB(227,233,225),Color3.fromRGB(211,220,210),P.Muted,P.Steel end end
  b.BackgroundTransparency=if k=='hud' or k=='dark' then .18*T.transparency() else 0;b:SetAttribute("HUDTransparency",if k=='hud' or k=='dark' then .18 else 0);e.Transparency=if k=='hud' or k=='dark' then .35 else .1
  b.BackgroundColor3=P.White;g.Color=ColorSequence.new(a,z);e.Color=stroke;l.TextColor3=c
  if i then for _,node in ipairs(i:GetDescendants())do if node:IsA("Frame") and node:GetAttribute("TintRole")=="Primary" then node.BackgroundColor3=c;local edge=node:FindFirstChildOfClass("UIStroke");if edge then edge.Color=c end elseif node:IsA("Frame") and node:GetAttribute("TintRole")=="Cut" then node.BackgroundColor3=if k=="hud" or k=="dark" or k=="primary" then P.HudBottom else P.White end end end
  e.Thickness=if self.Enabled and game:GetService('GuiService').SelectedObject==b then 3.2 elseif k=='primary' or k=='gold' then 2.35 else 1.7;l.TextStrokeColor3=P.Shadow;l.TextStrokeTransparency=if k=='primary' or k=='dark' or k=='hud' then .65 else 1
 end
 function rec:setIcon(key)
  if not i or key==self.IconKey then return end;local position,size=i.Position,i.Size;i:Destroy();i=T.icon(b,key,P.Ink);i.Position=position;i.Size=size;self.Icon=i;self.IconKey=key;self:set(l.Text,self.Enabled,self.Style,true)
 end
 b.SelectionGained:Connect(function()if rec.Enabled then e.Thickness=3;e.Color=P.Gold end end)
 b.SelectionLost:Connect(function()rec:set(l.Text,rec.Enabled,rec.Style,true)end)
 b.Activated:Connect(function()if rec.Enabled and callback then T.pop(b,'press',pressReduced());callback()end end)
 rec:set(text,true,style);return rec
end
function T.bar(parent,name,color,height)
 local f=T.make('Frame',parent,{Name=name,BackgroundColor3=Color3.fromRGB(145,186,177),BorderSizePixel=0,ZIndex=4,Size=UDim2.new(1,0,0,height or 10)});T.round(f,99)
 local fill=T.make('Frame',f,{Name='Fill',BackgroundColor3=P.White,Size=UDim2.fromScale(0,1),BorderSizePixel=0,ZIndex=5});T.round(fill,99);local g=T.gradient(fill,color,P.White:Lerp(color,.85));local r={Object=f,Fill=fill,Gradient=g}
 function r:set(value,clr)self.Fill.Size=UDim2.fromScale(math.clamp(value or 0,0,1),1);if clr then g.Color=ColorSequence.new(clr,clr:Lerp(P.White,.22))end end
 return r
end
function T.scroller(parent,name,r)
 local s=T.make('ScrollingFrame',parent,{Name=name,BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=6,ScrollBarImageColor3=P.Teal,ClipsDescendants=true,ZIndex=4});T.place(s,r)
 T.make('UIListLayout',s,{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder});T.make('UIPadding',s,{PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,8),PaddingRight=UDim.new(0,9),PaddingLeft=UDim.new(0,2)})
 return s
end
return T
