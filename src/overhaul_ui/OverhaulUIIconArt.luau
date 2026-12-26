--!nonstrict
-- Original embossed/illustrated marine pictograms. Full-color silhouettes
-- built solely from native GUI primitives; no uploaded IDs, fonts-as-icons,
-- external art, or Theme dependency. At the smallest HUD sizes the ink
-- outline and major shape carry the meaning, with secondary enamel facets.
local A={}
local C=Color3.fromRGB
local ink=C(15,22,35);local midnight=C(27,42,58);local white=C(255,249,224)
local gold=C(255,198,63);local goldLight=C(255,236,137);local amber=C(213,115,34)
local coral=C(255,91,109);local ruby=C(179,50,74);local paleRed=C(255,173,159)
local aqua=C(69,210,242);local ocean=C(40,116,198);local deepBlue=C(44,71,133)
local mint=C(88,235,165);local jade=C(30,159,121);local emerald=C(23,100,96)
local cream=C(255,226,169);local parchment=C(218,150,77);local orange=C(255,145,65);local burn=C(196,83,37)
local lilac=C(188,139,255);local violet=C(116,73,187);local lavender=C(230,207,255)
local silver=C(188,217,227);local slate=C(95,132,153);local paleBlue=C(209,249,255)
-- Fish only: merged horizontal native bands of an ORIGINAL continuous
-- cubic-Bezier silhouette (fork tail, swept dorsal/pelvic fins, curved
-- tapered body and snout). A 128x32 analytical sample provides fine X
-- contour, while merging equal neighboring spans keeps the instance
-- budget bounded. Two joined fill layers, no visible seams or separate
-- tail rectangles. Precomputed once offline; no runtime pixel work.
-- Band fields: x / 128, y / 32, width / 128, height / 32.
local FISH_OUTLINE={
 {72,5,1,1} , {66,6,7,1} , {63,7,12,1} , {60,8,18,1} , {7,9,7,1} , {58,9,26,1} , {8,10,12,1} , {51,10,47,1},
 {10,11,15,1},{45,11,61,1},{11,12,19,1},{40,12,71,1},{13,13,23,1},{37,13,79,1},{15,14,104,1},{18,15,103,1},
 {18,16,102,1},{15,17,103,1},{13,18,18,1},{37,18,77,1},{11,19,15,1},{41,19,67,1},{9,20,13,1},{46,20,52,1},
 {8,21,9,1},{59,21,22,1},{7,22,5,1},{65,22,12,1},{66,23,7,1}
}
local FISH_FILL={
 {67,8,4,1} , {64,9,10,1} , {12,10,2,1} , {62,10,17,1} , {13,11,6,1} , {54,11,40,1} , {15,12,9,1} , {48,12,54,1},
 {17,13,12,1},{44,13,64,1},{19,14,19,1},{40,14,72,1},{22,15,94,1},{22,16,92,1},{19,17,11,1},{40,17,70,1},
 {16,18,9,1},{44,18,60,1},{14,19,7,1},{50,19,43,1},{13,20,4,1},{64,20,13,1},{68,21,6,1}
}
local keys={
 Coin=true,Fish=true,Index=true,Home=true,Build=true,Upgrade=true,Award=true,Rare=true,
 Shield=true,Hull=true,Health=true,Sub=true,Sonar=true,Ability=true,RollLeft=true,RollRight=true,
 Up=true,Down=true,ReLevel=true,Map=true,Cargo=true,Inventory=true,Settings=true,Merchant=true,
 Calendar=true,More=true,Close=true,Quest=true,Supplies=true,Manage=true,Hangar=true,
 Grab=true,Claw=true,Net=true,BubbleRepeater=true,SonicDisruptor=true,TetherHarpoon=true,ArcLance=true,
 Weapon1=true,Weapon2=true,
}
A.Keys=table.freeze(keys)
local function make(class,parent,props)
 local o=Instance.new(class);for k,v in pairs(props)do o[k]=v end;o.Parent=parent;return o
end
-- Color parameters are only a semantic override where caller really provides
-- an actual rarity/unknown/role hue. Never recolor an illustrated icon into
-- a single glyph just because the button label is off-white.
local function requested(tone,palette,fallback)
 if typeof(tone)~="Color3"then return fallback end
 if palette and(tone==palette.Ink or tone==palette.White or tone==palette.HudText or tone==palette.DarkInk)then return fallback end
 if tone.R>.89 and tone.G>.89 and tone.B>.89 then return fallback end
 return tone
end
local function muted(c)
 local m=(c.R*.25+c.G*.55+c.B*.20)
 return c:Lerp(Color3.new(m,m,m),.55):Lerp(midnight,.30)
end
function A.SetEnabled(parent,enabled)
 if not parent or parent:GetAttribute("TT_IllustratedIcon")~=true then return false end
 enabled=enabled~=false
 if parent:GetAttribute("TT_IconEnabled")==enabled then return true end
 parent:SetAttribute("TT_IconEnabled",enabled)
 for _,o in ipairs(parent:GetChildren())do
  local c=o:GetAttribute("TT_IconBase")
  if o:IsA("Frame")and typeof(c)=="Color3"then o.BackgroundColor3=if enabled or o:GetAttribute("TT_IconInk")==true then c else muted(c)end
 end
 return true
end
function A.Draw(parent,key,primaryColor,palette)
 if not parent or not keys[key]then return false end
 if parent:GetAttribute("TT_IllustratedIcon")==true then return parent:GetAttribute("TT_IconArtKey")==key end
 parent:SetAttribute("TT_IllustratedIcon",true);parent:SetAttribute("TT_IconArtKey",key);parent:SetAttribute("TT_IconEnabled",true)
 local layer=0
 local function r(x,y,w,h,col,rot,round,outline,gloss)
  layer+=1
  local node=make("Frame",parent,{Name="Art_"..layer,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(x+w*.5,y+h*.5),
   Size=UDim2.fromScale(w,h),BackgroundColor3=col,BackgroundTransparency=0,BorderSizePixel=0,Rotation=rot or 0,
   -- ScreenGui uses GLOBAL layering. The hierarchy order breaks
   -- equal-Z ties, so all art stays on ONE intended icon layer under
   -- modal scrims and above its own transparent frame.
   ZIndex=parent.ZIndex+1,Active=false,Selectable=false})
  node:SetAttribute("TT_IconBase",col);if col==ink then node:SetAttribute("TT_IconInk",true)end
  -- Dark outline on substantive shape (never every tiny highlight).
  if round and round>0 then make("UICorner",node,{CornerRadius=UDim.new(round,0)})end
  if outline then make("UIStroke",node,{Color=ink,Thickness=outline,Transparency=0,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})end
  if gloss then make("UIGradient",node,{Color=ColorSequence.new(C(255,255,255),C(213,219,235)),Rotation=90})end
  return node
 end
 local function disc(x,y,w,h,col,outline,gloss)return r(x,y,w,h,col,0,1,outline,gloss)end
 local function bar(x,y,w,h,col,angle,outline)return r(x,y,w,h,col,angle,.46,outline)end
 local function glint(x,y,w,h,angle,col)return r(x,y,w,h,col or white,angle,.45)end
 local function smallDiamond(x,y,w,h,col,outline)return r(x,y,w,h,col,45,.10,outline)end
 local heavy=1.7;local fine=1.25
 if key=="Coin"then
  disc(.10,.10,.80,.80,amber,heavy)
  disc(.14,.11,.71,.71,gold,1.6,true)
  disc(.23,.20,.54,.54,goldLight,fine)
  -- An original nautical compass stamp, not a currency/brand image.
  smallDiamond(.37,.32,.27,.27,amber,nil)
  bar(.46,.29,.09,.34,amber,0);bar(.34,.42,.34,.09,amber,0)
  glint(.24,.20,.24,.07,-30)
 elseif key=="Fish"then
  local body=requested(primaryColor,palette,mint)
  local dark=body:Lerp(midnight,.36);local light=body:Lerp(white,.34)
  -- Keep the user's slightly smaller art inside the unchanged hitbox.
  local function f(x,y,w,h,col,rot,round,outline)
   return r(.5+(x-.5)*.88,.5+(y-.5)*.88,w*.88,h*.88,col,rot,round,outline)
  end
  local function bands(rows,color,role)
   -- A negligible overlap suppresses fractional-pixel seams; the
   -- outer and enamel layers are both the same single vector profile.
   local e=.0012
   for _,q in ipairs(rows)do
    local node=f(q[1]/128-e,q[2]/32-e,q[3]/128+2*e,q[4]/32+2*e,color,0,0)
    node:SetAttribute("TT_FishVectorBand",role)
   end
  end
  bands(FISH_OUTLINE,ink,"Outline");bands(FISH_FILL,body,"Enamel")
  -- These tiny in-body highlights follow the SAME connected contour;
  -- the fork and dorsal/pelvic fins already belong to the silhouette.
  f(.397,.377,.22,.069,light,-12,.45)
  f(.684,.424,.044,.12,dark,-13,.40)
  f(.748,.409,.128,.128,white,0,1,fine)
  f(.800,.447,.056,.056,ink,0,1)
 elseif key=="Index"then
  r(.12,.13,.76,.75,deepBlue,-4,.12,heavy)
  r(.19,.20,.30,.57,cream,0,.09,fine);r(.51,.20,.30,.57,white,0,.09,fine)
  bar(.47,.23,.06,.51,parchment,0)
  r(.60,.13,.11,.23,coral,0,.15,fine)
  r(.28,.47,.15,.15,jade,45,.18)
  disc(.36,.41,.29,.23,mint,fine)
  disc(.55,.47,.065,.065,ink)
  glint(.22,.26,.14,.05,0,white)
 elseif key=="Hull"or key=="Health"then
  -- Joined ink silhouette first; fills overlap to avoid seams in the heart.
  r(.247,.30,.506,.506,ink,45,.12)
  disc(.105,.17,.47,.47,ink);disc(.425,.17,.47,.47,ink)
  r(.291,.32,.418,.418,ruby,45,.12)
  disc(.15,.21,.40,.40,ruby);disc(.45,.21,.40,.40,ruby)
  r(.292,.27,.416,.416,coral,45,.10)
  disc(.15,.20,.40,.40,coral);disc(.45,.20,.40,.40,coral)
  glint(.22,.25,.20,.085,-27,paleRed)
 elseif key=="Shield"then
  -- Classic broad heraldic shoulders, continuous curved lower bowl.
  -- Circular primitives form an actual smooth rounded parabolic-looking
  -- silhouette at 24 px, rather than the former angular arrow/diamond.
  disc(.13,.19,.74,.74,ink);r(.13,.10,.74,.45,ink,0,.24)
  disc(.18,.225,.64,.64,deepBlue);r(.18,.15,.64,.40,deepBlue,0,.23)
  disc(.22,.255,.56,.56,ocean);r(.22,.19,.56,.35,aqua,0,.18,nil,true)
  r(.50,.19,.28,.35,ocean,0,.18)
  -- A round sea-glass pearl seal with a blue enamel glint: no
  -- directional arrow, droplet, or rectangular stripe.
  disc(.335,.32,.33,.33,deepBlue,fine)
  disc(.38,.365,.24,.24,aqua)
  disc(.421,.390,.13,.13,paleBlue)
  glint(.255,.225,.165,.065,-17,white)
 elseif key=="Cargo"or key=="Inventory"then
  r(.13,.29,.74,.55,burn,0,.12,heavy,true)
  r(.14,.20,.72,.27,gold,0,.14,heavy,true)
  bar(.19,.47,.62,.07,amber,0)
  r(.44,.25,.12,.53,parchment,0,.13,fine)
  r(.37,.48,.26,.19,goldLight,0,.20,fine)
  bar(.48,.53,.05,.085,amber,0)
  glint(.22,.27,.21,.055,0)
 elseif key=="Map"then
  r(.10,.22,.30,.60,cream,9,.10,heavy)
  r(.35,.17,.30,.62,goldLight,-5,.10,heavy)
  r(.62,.23,.27,.60,cream,8,.10,heavy)
  bar(.34,.32,.07,.34,parchment,9);bar(.64,.34,.065,.34,parchment,-8)
  bar(.17,.49,.25,.075,jade,-20);bar(.36,.43,.23,.075,jade,25)
  bar(.55,.46,.15,.075,jade,-24)
  smallDiamond(.68,.30,.17,.17,ruby,fine)
  disc(.64,.22,.25,.25,coral,heavy)
  disc(.72,.30,.08,.08,white)
 elseif key=="Quest"then
  r(.17,.14,.66,.75,violet,-5,.11,heavy,true)
  r(.23,.19,.54,.62,cream,-5,.08,fine)
  r(.31,.10,.38,.19,gold,0,.23,heavy)
  bar(.35,.35,.30,.065,parchment,0)
  bar(.35,.47,.28,.063,parchment,0)
  bar(.35,.58,.23,.062,parchment,0)
  bar(.62,.57,.16,.10,jade,43,1.0)
  bar(.67,.50,.22,.105,mint,-48,1.0)
  glint(.37,.14,.15,.05,0)
 elseif key=="Sonar"or key=="SonicDisruptor"then
  disc(.10,.10,.80,.80,deepBlue,heavy)
  disc(.15,.14,.70,.70,emerald,fine,true)
  disc(.24,.24,.51,.51,jade,1.3)
  disc(.29,.29,.42,.42,emerald)
  disc(.39,.39,.23,.23,mint)
  disc(.43,.43,.15,.15,emerald)
  bar(.49,.38,.30,.08,goldLight,-42,.8)
  disc(.46,.46,.11,.11,white)
  disc(.65,.58,.12,.12,aqua,fine)
 elseif key=="Grab"or key=="Claw"then
  r(.40,.57,.20,.31,deepBlue,0,.21,heavy)
  r(.21,.19,.19,.46,amber,-25,.29,heavy,true)
  r(.60,.19,.19,.46,amber,25,.29,heavy,true)
  r(.15,.18,.29,.22,orange,-9,.22,heavy)
  r(.57,.18,.29,.22,orange,9,.22,heavy)
  r(.30,.16,.12,.20,goldLight,28,.27,fine)
  r(.58,.16,.12,.20,goldLight,-28,.27,fine)
  disc(.33,.47,.34,.34,ocean,heavy)
  disc(.405,.545,.19,.19,aqua,fine)
  glint(.39,.53,.14,.055,-25,white)
 elseif key=="Net"then
  -- A capture hoop with genuine open-look dark mesh and diagonal crossings.
  r(.48,.53,.15,.36,amber,-35,.24,heavy)
  disc(.13,.10,.62,.62,aqua,heavy)
  disc(.21,.18,.46,.46,deepBlue,fine)
  bar(.26,.31,.34,.055,paleBlue,38)
  bar(.25,.43,.34,.055,paleBlue,38)
  bar(.24,.35,.36,.055,aqua,-38)
  bar(.31,.47,.24,.055,aqua,-38)
  glint(.24,.18,.22,.05,-23,white)
 elseif key=="Sub"then
  local paint=requested(primaryColor,palette,gold)
  local dark=paint:Lerp(midnight,.30)
  r(.10,.35,.24,.29,deepBlue,0,.26,heavy)
  r(.30,.21,.25,.22,slate,0,.23,heavy)
  r(.43,.68,.21,.13,dark,12,.19,fine)
  r(.18,.28,.71,.47,paint,0,.46,heavy,true)
  r(.52,.35,.28,.24,deepBlue,0,.30,fine)
  r(.55,.39,.22,.16,aqua,0,.33)
  glint(.58,.41,.12,.05,-12,paleBlue)
  bar(.27,.63,.42,.07,dark,0)
 elseif key=="Hangar"then
  r(.10,.20,.80,.70,deepBlue,0,.18,heavy)
  r(.19,.11,.62,.20,aqua,0,.12,heavy)
  r(.20,.35,.60,.53,midnight,0,.13,heavy)
  r(.25,.42,.50,.29,slate,0,.15)
  r(.29,.56,.42,.21,gold,0,.46,fine)
  r(.52,.60,.14,.11,aqua,0,.35)
  bar(.19,.29,.62,.065,paleBlue,0)
 elseif key=="Build"then
  -- Building bricks and chunky tool silhouette, not a real mechanical plan.
  r(.13,.47,.74,.37,burn,0,.10,heavy)
  r(.13,.47,.34,.18,orange,0,.11,fine);r(.49,.47,.36,.18,orange,0,.11,fine)
  r(.25,.64,.24,.16,cream,0,.10);r(.53,.64,.22,.16,cream,0,.10)
  r(.43,.20,.15,.43,jade,40,.25,heavy)
  r(.31,.13,.44,.20,aqua,40,.18,heavy,true)
  glint(.37,.18,.19,.055,40,paleBlue)
 elseif key=="Upgrade"or key=="Ability"or key=="ArcLance"then
  if key=="Upgrade"then
   r(.19,.43,.62,.41,deepBlue,0,.19,heavy)
   -- Joined arrow outline: a broad recognizable up arrow, not three
   -- disconnected stroked pieces.
   r(.39,.25,.22,.45,ink,0,.24)
   r(.255,.25,.34,.19,ink,-45,.22);r(.405,.25,.34,.19,ink,45,.22)
   r(.429,.27,.142,.40,mint,0,.25)
   r(.28,.27,.30,.125,mint,-45,.20);r(.42,.27,.30,.125,mint,45,.20)
   bar(.26,.74,.49,.065,aqua,0)
  else
   -- Abstract energetic lightning, not a model of any harmful mechanism.
   r(.385,.10,.26,.47,ink,30,.05)
   r(.25,.41,.50,.23,ink,-5,.08)
   r(.335,.46,.26,.46,ink,30,.05)
   r(.425,.13,.18,.41,gold,30,.05)
   r(.296,.443,.408,.163,gold,-5,.08)
   r(.375,.493,.18,.39,gold,30,.05)
   r(.445,.18,.105,.23,goldLight,30,.09)
  end
 elseif key=="Merchant"then
  r(.18,.28,.64,.58,ocean,0,.12,heavy,true)
  r(.33,.49,.28,.36,midnight,0,.08,fine)
  r(.17,.15,.66,.21,gold,0,.12,heavy)
  r(.12,.29,.76,.19,coral,0,.23,heavy)
  r(.24,.29,.12,.19,cream,0,.18);r(.50,.29,.12,.19,cream,0,.18)
  glint(.23,.20,.26,.05,0,white)
  disc(.62,.60,.22,.22,gold,heavy)
  smallDiamond(.675,.655,.11,.11,amber)
 elseif key=="Settings"then
  -- Four opposed teeth over one silhouette and a deep circular center.
  for i=0,3 do r(.11,.405,.78,.19,ink,i*45,.16)end
  disc(.17,.17,.66,.66,ink)
  for i=0,3 do r(.16,.43,.68,.14,violet,i*45,.16)end
  disc(.22,.22,.56,.56,lilac,nil,true)
  disc(.35,.35,.30,.30,ink)
  disc(.395,.395,.21,.21,ocean)
  glint(.28,.30,.18,.055,-24,lavender)
 elseif key=="Calendar"then
  r(.15,.19,.70,.66,ocean,0,.12,heavy)
  r(.20,.32,.60,.47,white,0,.08,fine)
  r(.15,.19,.70,.19,coral,0,.15,heavy)
  bar(.29,.09,.09,.23,goldLight,0,fine);bar(.63,.09,.09,.23,goldLight,0,fine)
  for j=0,2 do r(.27+j*.16,.43,.115,.10,slate,0,.14)end
  r(.27,.60,.115,.10,slate,0,.14);r(.43,.60,.115,.10,mint,0,.14,fine)
 elseif key=="Award"then
  r(.29,.51,.18,.35,coral,16,.10,heavy);r(.55,.51,.18,.35,ruby,-15,.10,heavy)
  disc(.16,.09,.68,.68,amber,heavy)
  disc(.22,.12,.56,.56,gold,heavy,true)
  disc(.30,.20,.40,.40,goldLight,fine)
  smallDiamond(.385,.285,.23,.23,amber)
  glint(.29,.18,.21,.055,-23,white)
 elseif key=="Rare"then
  local jewel=requested(primaryColor,palette,lilac)
  local dark=jewel:Lerp(midnight,.37);local light=jewel:Lerp(white,.32)
  smallDiamond(.235,.235,.53,.53,dark,heavy)
  smallDiamond(.28,.19,.44,.44,jewel,heavy)
  smallDiamond(.315,.215,.25,.25,light)
  smallDiamond(.46,.44,.23,.23,dark)
  glint(.69,.12,.09,.27,45,goldLight);glint(.61,.20,.25,.09,45,goldLight)
 elseif key=="Home"then
  r(.235,.12,.53,.53,ink,45,.08)
  r(.272,.157,.456,.456,orange,45,.08)
  r(.215,.38,.57,.49,jade,0,.12,heavy)
  r(.13,.37,.74,.11,burn,0,.18,heavy)
  r(.415,.565,.19,.30,midnight,0,.24,fine)
  r(.265,.48,.12,.15,aqua,0,.13,fine)
  r(.625,.48,.12,.15,aqua,0,.13,fine)
  glint(.32,.235,.19,.06,-34,cream)
 elseif key=="Supplies"then
  r(.36,.11,.28,.23,deepBlue,0,.40,heavy)
  r(.21,.23,.58,.62,jade,0,.25,heavy,true)
  r(.26,.29,.48,.24,mint,0,.24,fine)
  r(.34,.55,.32,.23,ocean,0,.20,heavy)
  bar(.29,.28,.075,.48,cream,0,fine);bar(.63,.28,.075,.48,cream,0,fine)
  r(.44,.58,.12,.075,goldLight,0,.13)
  glint(.35,.33,.20,.055,0)
 elseif key=="Manage"then
  r(.14,.14,.72,.72,deepBlue,0,.13,heavy)
  bar(.25,.32,.50,.09,silver,0)
  bar(.25,.50,.50,.09,silver,0)
  bar(.25,.68,.50,.09,silver,0)
  disc(.29,.27,.17,.18,aqua,fine);disc(.55,.45,.17,.18,gold,fine);disc(.38,.63,.17,.18,mint,fine)
 elseif key=="ReLevel"then
  disc(.10,.10,.80,.80,deepBlue,heavy)
  disc(.17,.17,.66,.66,aqua,heavy)
  disc(.25,.25,.50,.50,midnight)
  bar(.24,.47,.52,.075,paleBlue,0)
  bar(.38,.34,.24,.055,mint,0);bar(.38,.60,.24,.055,mint,0)
  disc(.445,.445,.11,.11,goldLight,fine)
 elseif key=="Up"or key=="Down"then
  local down=key=="Down";local cy=if down then .57 else .28
  r(.43,.19,.14,.64,aqua,0,.24,heavy)
  r(.22,cy,.34,.15,gold,if down then 42 else -42,.23,heavy)
  r(.44,cy,.34,.15,gold,if down then -42 else 42,.23,heavy)
  glint(.46,.46,.065,.20,0,paleBlue)
 elseif key=="RollLeft"or key=="RollRight"then
  disc(.13,.13,.74,.74,ocean,heavy)
  disc(.23,.23,.54,.54,midnight,fine)
  bar(.26,.46,.48,.085,aqua,if key=="RollLeft"then -22 else 22)
  r(if key=="RollLeft"then .12 else .63,.26,.25,.16,gold,if key=="RollLeft"then -33 else 33,.17,heavy)
  r(if key=="RollLeft"then .12 else .63,.40,.25,.16,gold,if key=="RollLeft"then 33 else -33,.17,heavy)
 elseif key=="More"then
  for j=0,2 do disc(.09+j*.30,.37,.21,.21,if j==1 then gold else aqua,heavy);glint(.125+j*.30,.40,.09,.045,-23)end
 elseif key=="Close"then
  r(.12,.12,.76,.76,ruby,0,.20,heavy,true)
  r(.21,.41,.58,.17,white,45,.29,1.4)
  r(.21,.41,.58,.17,white,-45,.29,1.4)
 elseif key=="BubbleRepeater"then
  disc(.12,.14,.58,.58,ocean,heavy)
  disc(.18,.20,.44,.44,aqua,fine,true);glint(.27,.24,.19,.075,-25,paleBlue)
  disc(.57,.14,.29,.29,mint,heavy)
  disc(.61,.58,.24,.24,aqua,heavy)
  disc(.27,.67,.17,.17,paleBlue,fine)
 elseif key=="TetherHarpoon"then
  -- A loose, colorful fictional tether loop, purely a HUD pictogram.
  disc(.12,.12,.76,.76,amber,heavy)
  disc(.20,.20,.60,.60,gold,heavy)
  disc(.30,.30,.40,.40,deepBlue,fine)
  disc(.37,.37,.26,.26,amber,fine)
  bar(.31,.55,.47,.12,cream,-33,heavy)
  smallDiamond(.64,.25,.20,.20,aqua,heavy)
 elseif key=="Weapon1"or key=="Weapon2"then
  r(.15,.22,.70,.56,ocean,0,.19,heavy)
  r(.23,.30,.54,.37,deepBlue,0,.13,fine)
  local d=if key=="Weapon1"then aqua else coral
  r(.40,.34,.20,.31,d,0,.13,fine)
  glint(.28,.32,.23,.06,0,paleBlue)
 end
 return true
end
return A
