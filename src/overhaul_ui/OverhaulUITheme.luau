--!nonstrict
-- Original aqua-arcade interface: embossed shells, inlaid sea-glass, expressive
-- large type, friendly geometry. All art is code-native (no external image IDs).
local T={}
local C=Color3.fromRGB
T.Colors={Ink=C(24,65,82),Text=C(40,90,104),Muted=C(80,120,127),Paper=C(247,253,248),White=C(255,255,252),Foam=C(217,245,237),Edge=C(169,218,208),Deep=C(22,92,108),Teal=C(31,158,157),Mint=C(83,204,174),Cyan=C(116,221,243),Gold=C(251,204,100),GoldDark=C(155,106,34),Green=C(48,140,98),Coral=C(237,102,99),CoralDark=C(165,60,60),Steel=C(155,188,188),Shadow=C(13,47,57)}
local P=T.Colors
T.Rarity={Common=P.Green,Uncommon=P.Teal,Rare=C(120,84,166),Boss=P.CoralDark,Legendary=P.GoldDark,Signature=P.GoldDark}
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
 return T.make('TextLabel',parent,{Name=opts.Name or 'Label',BackgroundTransparency=1,BorderSizePixel=0,Text=text or '',TextColor3=opts.Color or P.Ink,Font=if opts.Bold then Enum.Font.GothamBold else Enum.Font.GothamMedium,TextSize=size or 16,TextWrapped=opts.Wrap==true,TextTruncate=if opts.Wrap then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,TextXAlignment=opts.X or Enum.TextXAlignment.Left,TextYAlignment=opts.Y or Enum.TextYAlignment.Center,Size=opts.Size or UDim2.fromScale(1,1),ZIndex=opts.Z or (if parent:IsA('GuiObject') then parent.ZIndex+1 else 1)})
end
function T.panel(parent,name,style)
 local o=T.make('Frame',parent,{Name=name,BackgroundColor3=P.Paper,BorderSizePixel=0,ZIndex=2})
 local dark=style=='dark';local solid=style=='solid'
 o.BackgroundColor3=P.White
 T.round(o,if solid then 22 else 16);T.edge(o,if dark then P.Mint else P.Edge,1.5,if dark then .25 else .1)
 T.gradient(o,if dark then Color3.fromRGB(47,112,124) else P.White,if dark then Color3.fromRGB(23,81,96) else P.Foam)
 -- Thin top lip creates the impression of molded sea-glass.
 local lip=T.make('Frame',o,{Name='Highlight',Position=UDim2.new(0,12,0,3),Size=UDim2.new(1,-24,0,2),BackgroundColor3=P.White,BackgroundTransparency=if dark then .68 else .15,BorderSizePixel=0,ZIndex=3});T.round(lip,2)
 return o
end
local function shape(p,x,y,w,h,clr,rot,rad,trans)
 local a=T.make('Frame',p,{Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),BackgroundColor3=clr,BackgroundTransparency=trans or 0,BorderSizePixel=0,Rotation=rot or 0,ZIndex=p.ZIndex+1});T.make('UICorner',a,{CornerRadius=UDim.new(rad or 1,0)});return a
end
function T.icon(parent,key,color)
 local i=T.make('Frame',parent,{Name='Icon_'..key,BackgroundTransparency=1,BorderSizePixel=0,ZIndex=parent.ZIndex+2});local c=color or P.Ink
 local function s(x,y,w,h,r,radius,a)local node=shape(i,x,y,w,h,c,r,radius,a);node:SetAttribute("TintRole","Primary");return node end
 if key=='Coin' then s(.13,.13,.74,.74,0,1);local a=shape(i,.25,.25,.5,.5,P.Gold,0,1);T.edge(a,c,1.5);s(.45,.31,.1,.38,0,.4)
 elseif key=='Fish' or key=='Index' then s(.22,.26,.56,.48,0,1);s(.03,.36,.31,.28,45,.18);shape(i,.61,.39,.1,.1,P.White,0,1)
 elseif key=='Home' or key=='Build' then s(.13,.23,.74,.19,0,.2);s(.24,.34,.52,.53,0,.16);s(.32,.16,.36,.30,45,.13);shape(i,.43,.56,.15,.31,P.White,0,.2)
 elseif key=='Shield' then s(.18,.12,.64,.58,0,.26);s(.26,.45,.48,.39,45,.2);shape(i,.43,.27,.14,.42,P.White,0,.35)
 elseif key=='Hull' or key=='Sub' then s(.13,.34,.74,.38,0,1);s(.38,.21,.27,.24,0,.35);shape(i,.61,.42,.15,.15,P.Cyan,0,1);s(.06,.42,.13,.18,0,.2)
 elseif key=='Sonar' then local a=s(.10,.10,.8,.8,0,1,.78);T.edge(a,c,2);local b=s(.29,.29,.42,.42,0,1,.78);T.edge(b,c,2);s(.47,.45,.35,.08,-45,1);s(.43,.43,.14,.14,0,1)
 elseif key=='Ability' then s(.45,.08,.15,.84,28,.2);s(.16,.43,.68,.17,-12,.2)
 elseif key=='RollLeft' or key=='RollRight' then local a=s(.18,.18,.64,.64,0,1,.85);T.edge(a,c,2);s(if key=='RollLeft' then .11 else .64,.35,.24,.17,if key=='RollLeft' then -34 else 34,.2);s(if key=='RollLeft' then .12 else .63,.49,.24,.14,if key=='RollLeft' then 34 else -34,.2)
 elseif key=='Up' or key=='Down' then local r=if key=='Up' then 0 else 180;s(.44,.13,.12,.76,r,.3);s(.22,if key=='Up' then .28 else .60,.35,.12,-45,.3);s(.43,if key=='Up' then .28 else .60,.35,.12,45,.3)
 elseif key=='More' then for n=0,2 do s(.12+n*.29,.41,.18,.18,0,1)end
 elseif key=='Close' then s(.14,.44,.72,.12,45,1);s(.14,.44,.72,.12,-45,1)
 elseif key=='Quest' then s(.20,.09,.60,.82,0,.18);shape(i,.31,.26,.38,.08,P.White,0,1);shape(i,.31,.44,.38,.08,P.White,0,1);shape(i,.31,.62,.26,.08,P.White,0,1)
 elseif key=='Supplies' then s(.20,.25,.60,.61,0,.22);s(.33,.10,.34,.23,0,.25);shape(i,.33,.42,.34,.21,P.White,0,.2)
 elseif key=='Manage' then s(.16,.15,.68,.70,0,.18);for n=0,2 do shape(i,.28,.30+n*.19,.44,.08,P.White,0,1)end
 elseif key=='Hangar' then s(.11,.39,.78,.44,0,.13);s(.23,.23,.54,.28,0,.25);shape(i,.28,.5,.44,.33,P.White,0,.15)
 elseif key=='Weapon1' or key=='Weapon2' then s(.11,.40,.78,.21,0,.4);s(.24,.54,.17,.28,22,.3);s(.75,.30,.16,.36,0,.18)
 elseif key=='Grab' then s(.18,.19,.18,.6,-18,.4);s(.64,.19,.18,.6,18,.4);s(.32,.62,.36,.20,0,.25)
 else s(.15,.15,.7,.7,0,1);shape(i,.39,.39,.22,.22,P.White,0,1) end
 return i
end
function T.button(parent,name,text,style,icon,callback)
 local b=T.make('TextButton',parent,{Name=name,Text='',AutoButtonColor=false,BackgroundColor3=P.Paper,BorderSizePixel=0,Selectable=true,Active=true,ZIndex=4})
 local r=T.round(b,15);local e=T.edge(b,P.Edge,1.6);local g=T.gradient(b,P.White,P.Foam)
 local i=icon and T.icon(b,icon,P.Ink) or nil
 local l=T.label(b,text,15,{Name='ButtonText',Bold=true,X=Enum.TextXAlignment.Center,Z=7,Wrap=true})
 if i then i.Size=UDim2.fromOffset(23,23);i.Position=UDim2.new(.5,-12,0,5);l.Position=UDim2.new(0,4,0,24);l.Size=UDim2.new(1,-8,1,-26);l.TextSize=11 else l.Position=UDim2.fromOffset(7,3);l.Size=UDim2.new(1,-14,1,-6) end
 local rec={Object=b,Text=l,Icon=i,Edge=e,Gradient=g,Round=r,Style=style,Enabled=true}
 function rec:set(label,enabled,kind)
  self.Text.Text=label or '';self.Enabled=enabled~=false;local k=kind or self.Style
  self.Style=k;b.Active=self.Enabled;b.Selectable=self.Enabled;b.Interactable=self.Enabled
  local a,z,c,stroke=P.White,P.Foam,P.Ink,P.Edge
  if k=='primary' then a,z,c,stroke=P.Mint,P.Teal,P.Deep,P.Teal elseif k=='gold' then a,z,c,stroke=P.Gold,Color3.fromRGB(246,180,75),P.Ink,P.GoldDark elseif k=='danger' then a,z,c,stroke=Color3.fromRGB(255,202,190),P.Coral,P.CoralDark,P.CoralDark elseif k=='dark' then a,z,c,stroke=Color3.fromRGB(62,133,145),P.Deep,P.White,P.Mint end
  if not self.Enabled then a,z,c,stroke=Color3.fromRGB(226,239,235),Color3.fromRGB(203,220,217),P.Muted,P.Steel end
  b.BackgroundColor3=P.White;g.Color=ColorSequence.new(a,z);e.Color=stroke;l.TextColor3=c
  if i then for _,node in ipairs(i:GetDescendants())do if node:IsA("Frame") and node:GetAttribute("TintRole")=="Primary" then node.BackgroundColor3=c;local edge=node:FindFirstChildOfClass("UIStroke");if edge then edge.Color=c end end end end
  e.Thickness=if self.Enabled and game:GetService('GuiService').SelectedObject==b then 3 else 1.6
 end
 b.SelectionGained:Connect(function()if rec.Enabled then e.Thickness=3;e.Color=P.GoldDark end end)
 b.SelectionLost:Connect(function()rec:set(l.Text,rec.Enabled,rec.Style)end)
 b.Activated:Connect(function()if rec.Enabled and callback then callback()end end)
 rec:set(text,true,style);return rec
end
function T.bar(parent,name,color,height)
 local f=T.make('Frame',parent,{Name=name,BackgroundColor3=Color3.fromRGB(191,223,216),BorderSizePixel=0,ZIndex=4,Size=UDim2.new(1,0,0,height or 10)});T.round(f,99)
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
