--!nonstrict
-- Original flight-HUD enamel pictograms. Separate from the approved collection,
-- Garage and menu icons. Native GUI layers only; no imported image IDs.
-- Large joined silhouettes, hue-matched soft bevels and readable
-- directional marks at the actual compact flight control glyph sizes.
local A={}
local C=Color3.fromRGB
local ink=C(4,14,40);local navy=C(13,43,94);local blue=C(19,118,220);local cyan=C(38,218,254);local ice=C(202,253,255)
local white=C(255,255,251);local gold=C(255,197,53);local amber=C(202,91,20);local lightGold=C(255,238,147)
local violet=C(126,76,232);local lilac=C(220,165,255);local purple=C(59,30,124);local rose=C(255,84,99);local red=C(168,29,54)
local jade=C(25,162,167)
-- Flight art keeps approved silhouettes with a thin tinted contour.
-- Restrained native borders improve contrast; never a heavy black rim.
local blueEdge=C(37,143,207)
local goldEdge=C(220,133,37)
local edgeByKey={BubbleRepeater=C(36,166,231),Sonar=blueEdge,SonicDisruptor=C(151,87,214),Grab=goldEdge,Claw=goldEdge,
 Net=C(45,147,198),TetherHarpoon=goldEdge,ArcLance=blueEdge,Ability=goldEdge,Aim=blueEdge,Up=C(25,161,211),Down=C(25,161,211),
 RollLeft=blueEdge,RollRight=blueEdge,ReLevel=blueEdge,Close=C(222,64,93),MoveStick=blueEdge,LookStick=C(111,195,224),
 AttackFist=C(218,105,43),Dock=C(190,133,61),Health=C(213,72,101),Hull=C(213,72,101),Shield=C(40,128,214),Cargo=C(183,103,40),Inventory=C(183,103,40),
 Map=C(183,123,49),Quest=C(139,100,208),Index=C(80,130,201),More=C(72,154,211),Fish=C(43,149,185)}
local function enamelEdge(c,fallback)
 -- Preserve each face's color through a thin, low-contrast bevel; use the
 -- semantic fallback for near-black or white faces instead of a black rim.
 local hi=math.max(c.R,c.G,c.B);local lo=math.min(c.R,c.G,c.B)
 if hi<.26 or hi-lo<.07 then return fallback end
 return c:Lerp(fallback,.25)
end
-- Existing approved status/navigation icon geometry remains byte-identical
-- at its source. Only this actual HUD instance gets colored edge treatment.
-- ResetAction replaces this local instance with exact approved original art.
function A.SoftenOriginal(parent,key,accent)
 if not parent or parent:GetAttribute("TT_IllustratedIcon")~=true then return false end
 local fallback=accent or edgeByKey[key]or blueEdge
 if parent:GetAttribute("TT_HudSoftOriginal")==key then return true end
 for _,node in ipairs(parent:GetChildren())do
  if node:IsA("Frame")then
   local base=node:GetAttribute("TT_IconBase")
   if typeof(base)=="Color3"then
    if node:GetAttribute("TT_IconInk")==true and (node.Size.X.Scale>.08 or node.Size.Y.Scale>.08)then
     base=fallback:Lerp(ink,.32);node.BackgroundColor3=base;node:SetAttribute("TT_IconBase",base);node:SetAttribute("TT_IconInk",nil)
    end
    local stroke=node:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Color=enamelEdge(base,fallback):Lerp(ink,.40);stroke.Thickness=.9;stroke.Transparency=.12 end
   end
  end
 end
 parent:SetAttribute("TT_HudSoftOriginal",key);parent:SetAttribute("TT_IconEnabled",nil)
 return true
end
A.Keys=table.freeze({AttackFist=true,Dock=true,BubbleRepeater=true,Sonar=true,SonicDisruptor=true,Grab=true,Claw=true,Net=true,TetherHarpoon=true,ArcLance=true,Ability=true,Aim=true,Up=true,Down=true,RollLeft=true,RollRight=true,ReLevel=true,Close=true,MoveStick=true,LookStick=true})
local function make(class,parent,props)
 local n=Instance.new(class);for k,v in pairs(props)do n[k]=v end;n.Parent=parent;return n
end
function A.Draw(parent,key)
 if not parent or not A.Keys[key]then return false end
 if parent:GetAttribute("TT_HudIconArtKey")==key then return true end
 local layer=0
 local outline=(edgeByKey[key]or blueEdge):Lerp(ink,.32)
 local function r(x,y,w,h,c,rotate,radius,stroke,top,bottom)
  layer+=1
  if c==ink then c=outline end
  local node=make("Frame",parent,{Name="HudArt_"..layer,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(x+w*.5,y+h*.5),
   Size=UDim2.fromScale(w,h),Rotation=rotate or 0,BackgroundTransparency=0,BorderSizePixel=0,BackgroundColor3=c,
   Active=false,Selectable=false,Interactable=false,ZIndex=parent.ZIndex+1})
  node:SetAttribute("TT_IconBase",c)
  if radius and radius>0 then make("UICorner",node,{CornerRadius=UDim.new(radius,0)})end
  if stroke then make("UIStroke",node,{Color=enamelEdge(bottom or c,outline):Lerp(ink,.40),Thickness=.9,Transparency=.12,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})end
  if top and bottom then make("UIGradient",node,{Color=ColorSequence.new(top,bottom),Rotation=100})end
  return node
 end
 local function disk(x,y,d,c,stroke,top,bottom)return r(x,y,d,d,c,0,.5,stroke,top,bottom)end
 local function line(x1,y1,x2,y2,width,c)
  local dx,dy=x2-x1,y2-y1;local len=math.sqrt(dx*dx+dy*dy)
  if len<.001 then return end
  -- Rounded ends overlap at the real control vertices, never a disconnected bar.
  r((x1+x2)*.5-(len+width)*.5,(y1+y2)*.5-width*.5,len+width,width,c,math.deg(math.atan2(dy,dx)),.5)
 end
 local function path(points,width,c,mirror)
  for j=2,#points do local a,b=points[j-1],points[j];line(if mirror then 1-a[1]else a[1],a[2],if mirror then 1-b[1]else b[1],b[2],width,c)end
 end
 local function edgePath(points,width,tone,mirror)
  path(points,width,enamelEdge(tone,outline):Lerp(ink,.30),mirror);path(points,width*.81,tone,mirror)
 end
 local function arc(cx,cy,rad,start,finish,segments,width,tone)
  local pts={}
  for i=0,segments do local a=math.rad(start+(finish-start)*i/segments);pts[#pts+1]={cx+rad*math.cos(a),cy+rad*math.sin(a)}end
  edgePath(pts,width,tone)
 end
 -- Joined polygon silhouettes represented as merged horizontal native bands.
 -- Quantized finer in X than Y, no bitmaps/font glyph or detached rectangles.
 local function polygon(points,c,mirrorY,mirrorX)
  local N,M=32,128;local prior=nil
  local function emit(b)
   if b then
    local x=b[1]/M;local y=b[3]/N;local w=(b[2]-b[1])/M;local h=b[4]/N
    if w>0 then r(x,y,w,h+.0006,c,0,0)end
   end
  end
  local pts={}
  for _,p in ipairs(points)do pts[#pts+1]={if mirrorX then 1-p[1]else p[1],if mirrorY then 1-p[2]else p[2]}end
  for row=0,N-1 do
   local y=(row+.5)/N;local cross={}
   for i=1,#pts do local a,b=pts[i],pts[i%#pts+1];if (a[2]<=y and b[2]>y)or(b[2]<=y and a[2]>y)then cross[#cross+1]=a[1]+(b[1]-a[1])*(y-a[2])/(b[2]-a[2])end end
   table.sort(cross)
   if #cross==2 then
    local first=math.clamp(math.floor(cross[1]*M+.5),0,M);local last=math.clamp(math.floor(cross[2]*M+.5),0,M)
    if prior and prior[1]==first and prior[2]==last and prior[3]+prior[4]==row then prior[4]+=1 else emit(prior);prior={first,last,row,1}end
   else
    emit(prior);prior=nil
    for i=1,#cross-1,2 do local l=math.clamp(math.floor(cross[i]*M+.5),0,M);local rr=math.clamp(math.floor(cross[i+1]*M+.5),0,M);emit({l,rr,row,1})end
   end
  end
  emit(prior)
 end
 local function orb(x,y,d,light,dark)
  disk(x,y,d,white,2.0,light,dark)
  -- Bright diagonal glass sheen and separate tiny specular dot.
  r(x+d*.20,y+d*.20,d*.30,d*.10,ice,-35,.5)
  disk(x+d*.16,y+d*.36,d*.10,white)
 end
 local function bolt(useCyan)
  polygon({{.61,.045},{.12,.57},{.42,.57},{.32,.94},{.89,.36},{.62,.36},{.72,.045}},ink)
  local tone=if useCyan then cyan else gold
  polygon({{.62,.13},{.23,.53},{.49,.53},{.41,.80},{.77,.40},{.56,.40},{.65,.13}},tone)
  -- An integrated light-facing facet, not a separate silhouette.
  polygon({{.61,.18},{.29,.51},{.47,.51},{.64,.36},{.57,.36}},if useCyan then ice else lightGold)
 end
 if key=="Dock"then
  -- Honest source-native fallback for the new private HD Dock illustration:
  -- an elevated, angled wood wharf, pilings and side-profile research sub
  -- in visible blue water. No house/anchor ambiguity or fake route arrow.
  r(.07,.43,.86,.45,blue,0,.31,true,C(85,217,250),C(38,94,184))
  line(.15,.77,.29,.77,.045,ice);line(.68,.82,.83,.82,.045,ice)
  r(.12,.18,.58,.28,amber,-18,.12,true,lightGold,amber)
  r(.28,.31,.42,.16,gold,32,.12,true,lightGold,amber)
  for _,q in ipairs({{.17,.34},{.39,.48}})do
   r(q[1],q[2],.09,.24,amber,0,.18,true,gold,amber)
   r(q[1],q[2]-.01,.09,.05,lightGold,0,.5)
  end
  for _,q in ipairs({{.27,.18},{.38,.15},{.49,.12}})do line(q[1],q[2],q[1]+.08,q[2]+.12,.018,amber)end
  line(.57,.29,.67,.49,.025,lightGold)
  r(.39,.57,.13,.19,blue,-10,.13,true)
  r(.54,.44,.20,.18,gold,-10,.24,true,lightGold,amber)
  r(.44,.52,.48,.27,gold,-10,.50,true,lightGold,amber)
  disk(.72,.57,.14,blue,true,ice,blue);disk(.58,.59,.10,blue,true,ice,blue)
  line(.51,.58,.62,.56,.027,white)
 elseif key=="AttackFist"then
  -- Original clenched-fist emblem, purely a generic arcade action cue.
  -- Four connected rounded upper knuckles, wrapping thumb and wrist.
  local skin=C(255,181,78);local shade=C(222,110,45);local pale=C(255,230,153);local bright=C(255,200,97)
  r(.35,.67,.34,.20,shade,0,.18,nil,skin,shade)
  r(.32,.76,.40,.17,C(32,126,205),0,.24,.9,C(91,204,253),C(26,98,173))
  r(.21,.30,.57,.49,shade,0,.29,.9,bright,shade)
  -- The successive heights and joined palm define the hand, not five
  -- floating bars. Colored seams preserve crisp knuckle separation.
  for _,q in ipairs({{.16,.23,.19,.39},{.31,.13,.19,.44},{.46,.11,.19,.46},{.61,.18,.18,.43}})do
   r(q[1],q[2],q[3],q[4],shade,0,.35,.9,skin,shade)
   r(q[1]+.025,q[2]+.025,q[3]-.05,q[4]*.54,bright,0,.37,nil,pale,skin)
  end
  -- Wrap the folded thumb diagonally over the curled base of the fingers.
  r(.12,.44,.54,.25,shade,24,.40,.9,bright,shade)
  r(.153,.455,.44,.158,skin,24,.45,nil,pale,skin)
  r(.25,.66,.27,.075,C(233,139,56),-5,.48)
  r(.39,.80,.20,.040,C(181,241,255),0,.50)
 elseif key=="BubbleRepeater"then
  orb(.10,.10,.72,C(61,230,255),C(12,92,229))
  disk(.16,.16,.60,C(255,255,255),nil,C(91,235,255),C(18,141,243))
  r(.23,.24,.24,.075,white,-37,.5);disk(.20,.37,.08,ice)
  orb(.61,.56,.28,C(115,254,244),C(12,139,218))
  disk(.69,.11,.16,C(96,218,255),1.6);disk(.731,.143,.054,white)
 elseif key=="Sonar"then
  -- Open, unmistakable pulse arcs around a bright receiver, colored bevel first.
  local arcs={{.33,137,223,4,.115},{.21,147,213,3,.112},{.33,-43,43,4,.115},{.21,-33,33,3,.112}}
  for i,a in ipairs(arcs)do arc(.5,.5,a[1],a[2],a[3],a[4],a[5],if i%2==0 then ice else cyan)end
  disk(.393,.393,.214,ice,1.9);disk(.463,.445,.064,white)
 elseif key=="SonicDisruptor"then
  -- Purple closed shockwave, unlike the open cyan sonar receiver.
  disk(.085,.085,.83,white,2.1,lilac,violet)
  disk(.192,.192,.616,purple)
  disk(.261,.261,.478,white,nil,C(197,116,255),violet)
  disk(.35,.35,.30,purple)
  disk(.408,.408,.184,white,1.4,C(244,225,255),lilac)
  r(.18,.17,.21,.06,white,-32,.5)
 elseif key=="Grab"or key=="Claw"then
  -- Large joint and broad connected articulated claw fingers.
  line(.5,.62,.5,.86,.24,ink);line(.5,.62,.5,.86,.16,blue)
  local jaw={{.43,.63},{.27,.48},{.17,.29},{.25,.15},{.34,.27}}
  edgePath(jaw,.18,gold);edgePath(jaw,.18,gold,true)
  edgePath({{.5,.60},{.5,.34},{.5,.14}},.145,lightGold)
  disk(.33,.47,.34,white,2,lightGold,amber);disk(.397,.537,.206,navy);disk(.43,.57,.14,cyan)
  line(.22,.24,.255,.18,.052,lightGold);line(.78,.24,.745,.18,.052,lightGold)
 elseif key=="Net"then
  -- Open mouth above a visibly deep, tapered hanging mesh bag. Unlike
  -- a flat racket, the gathered bottom and side cords read as containment.
  edgePath({{.75,.26},{.84,.41},{.89,.58}},.16,gold)
  polygon({{.13,.27},{.74,.27},{.67,.62},{.52,.86},{.36,.88},{.20,.66}},ink)
  polygon({{.19,.31},{.68,.31},{.61,.60},{.48,.81},{.40,.82},{.26,.63}},C(25,109,164))
  polygon({{.25,.34},{.62,.34},{.56,.58},{.45,.76},{.32,.57}},navy)
  -- Mesh crosses are clipped analytically to the bag outline.
  for _,z in ipairs({{.23,.43,.64,.43},{.27,.55,.60,.55},{.33,.67,.53,.67},{.31,.32,.44,.78},{.56,.32,.45,.78},{.22,.40,.53,.65},{.65,.40,.34,.65}})do
   line(z[1],z[2],z[3],z[4],.035,ice)
  end
  r(.08,.11,.72,.30,white,0,.50,2.1,ice,blue)
  r(.17,.18,.54,.15,navy,0,.50,1.25)
  r(.20,.145,.24,.045,white,0,.5)
  line(.35,.81,.54,.79,.065,cyan)
 elseif key=="TetherHarpoon"then
  -- Soft fictional containment tether coil, no weapon construction.
  disk(.11,.11,.78,white,2.1,lightGold,amber)
  disk(.205,.205,.59,navy);disk(.267,.267,.466,gold)
  disk(.346,.346,.308,navy)
  edgePath({{.33,.64},{.47,.72},{.64,.65},{.72,.47}},.12,lightGold)
  disk(.61,.12,.20,white,1.8,ice,cyan);disk(.674,.184,.072,white)
 elseif key=="ArcLance"then
  edgePath({{.17,.23},{.105,.39}},.086,ice);edgePath({{.89,.60},{.82,.76}},.086,cyan);bolt(true)
 elseif key=="Ability"then bolt(false)
 elseif key=="Aim"then
  -- Acquisition reticle, neutral pale ring and bold four center-facing ticks.
  for _,start in ipairs({15,105,195,285})do arc(.5,.5,.30,start,start+60,4,.105,ice)end
  for _,z in ipairs({{.5,.09,.5,.28},{.5,.72,.5,.91},{.09,.5,.28,.5},{.72,.5,.91,.5}})do line(z[1],z[2],z[3],z[4],.14,ink);line(z[1],z[2],z[3],z[4],.085,cyan)end
  disk(.415,.415,.17,white,1.7)
 elseif key=="LookStick"then
  -- A dedicated eye for looking, not the separate acquisition reticle.
  polygon({{.055,.5},{.17,.31},{.32,.21},{.50,.17},{.68,.21},{.83,.31},{.945,.5},{.83,.69},{.68,.79},{.50,.83},{.32,.79},{.17,.69}},ink)
  polygon({{.13,.5},{.23,.34},{.36,.25},{.50,.23},{.64,.25},{.77,.34},{.87,.5},{.77,.66},{.64,.75},{.50,.77},{.36,.75},{.23,.66}},ice)
  disk(.315,.315,.37,white,1.8,cyan,blue);disk(.408,.408,.184,navy);disk(.421,.389,.077,white)
 elseif key=="Up"or key=="Down"then
  local flip=key=="Down"
  polygon({{.50,.06},{.92,.50},{.71,.50},{.71,.88},{.29,.88},{.29,.50},{.08,.50}},ink,flip)
  polygon({{.50,.15},{.80,.46},{.64,.46},{.64,.81},{.36,.81},{.36,.46},{.20,.46}},cyan,flip)
  polygon({{.50,.19},{.29,.42},{.44,.42},{.44,.75},{.50,.70}},ice,flip)
 elseif key=="RollLeft"or key=="RollRight"then
  local mirror=key=="RollLeft"
  local curve={{.24,.70},{.15,.53},{.20,.34},{.36,.18},{.56,.17},{.73,.29},{.81,.46},{.78,.58}}
  edgePath(curve,.18,cyan,mirror)
  polygon({{.56,.49},{.94,.49},{.77,.84}},ink,false,mirror)
  polygon({{.65,.54},{.86,.54},{.77,.72}},ice,false,mirror)
  line(if mirror then .68 else .32,.51,if mirror then .39 else .61,.51,.088,ink)
  line(if mirror then .68 else .32,.51,if mirror then .39 else .61,.51,.05,white)
 elseif key=="ReLevel"then
  disk(.09,.09,.82,white,2.2,C(43,190,255),C(15,79,167))
  disk(.19,.19,.62,navy);arc(.5,.5,.26,205,335,5,.083,cyan)
  edgePath({{.21,.51},{.79,.51}},.16,ice)
  line(.50,.21,.50,.33,.062,white)
  disk(.44,.44,.12,gold,1.2)
 elseif key=="Close"then
  line(.22,.22,.78,.78,.23,ink);line(.78,.22,.22,.78,.23,ink)
  line(.22,.22,.78,.78,.14,rose);line(.78,.22,.22,.78,.14,rose)
  line(.23,.22,.38,.37,.045,white);line(.77,.22,.62,.37,.045,white)
 elseif key=="MoveStick"then
  -- Four readable directional arrowheads around a physical thumb grip.
  local directions={
   {{.40,.25},{.50,.12},{.60,.25}},
   {{.75,.40},{.88,.50},{.75,.60}},
   {{.40,.75},{.50,.88},{.60,.75}},
   {{.25,.40},{.12,.50},{.25,.60}},
  }
  for _,chevron in ipairs(directions)do edgePath(chevron,.105,ice)end
  disk(.31,.31,.38,white,1.8,ice,blue);disk(.39,.39,.22,navy);disk(.43,.43,.14,cyan)
 end
 parent:SetAttribute("TT_HudIconArtKey",key)
 return true
end
return A
