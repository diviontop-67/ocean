--!nonstrict
-- Original code-native nautical chart. Stable pooled GUI tree, actual world
-- geometry, no image IDs, no remote events, no global input listener.
local Rules=require(script.Parent.OverhaulUIMapRules)
local T=require(script.Parent.OverhaulUITheme)
local P=T.Colors;local C=Color3.fromRGB
local View={};View.__index=View
-- Contour bands distinguish authored scenery density, actual floor depth
-- tints distinguish habitats. Layer tones intentionally stay subordinate
-- to bright white/amber navigation markers.
local zoneArt={
 SunlitShelf={Fill=C(24,125,132),Bands={C(29,145,149),C(45,170,161),C(80,198,177)},Rim=C(145,240,217)},
 Rootmaze={Fill=C(22,91,94),Bands={C(31,109,104),C(48,139,120),C(81,170,137)},Rim=C(164,225,157)},
 DeepGrotto={Fill=C(31,45,83),Bands={C(48,61,111),C(62,76,139),C(83,101,163)},Rim=C(186,190,250)},
 SaltglassReach={Fill=C(28,92,146),Bands={C(36,119,175),C(53,151,197),C(78,179,215)},Rim=C(168,223,248)}
}
local color={
 Background=C(7,25,42),Fresh=C(16,79,104),Salt=C(24,70,127),Grid=C(133,207,220),
 Zone=C(49,146,161),Land=C(212,183,124),LandCore=C(115,170,133),Shore=C(11,62,75),Plot=C(99,138,118),
 Promenade=C(245,223,171),Harbor=C(200,173,120),Pontoon=C(143,169,174),
 Text=C(255,255,255),Mute=C(191,229,232),Pin=C(255,212,76),Own=C(255,230,126),
 EventStorm=C(117,200,255),EventWhirl=C(255,183,70),EventSilt=C(138,241,117),Outline=C(5,14,24)
}
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e12 end
local function pos(v)
 local ok,x,y,z=pcall(function()return v.X,v.Y,v.Z end)
 if ok and finite(x)and finite(y)and finite(z)then return x,y,z end
 return nil
end
local function frame(parent,name,clr,z,trans)
 return T.make("Frame",parent,{Name=name,BackgroundColor3=clr,BackgroundTransparency=trans or 0,BorderSizePixel=0,ZIndex=z,Active=false,Selectable=false})
end
local function place(o,x,y,w,h)
 o.Position=UDim2.fromScale(x,y);o.Size=UDim2.fromScale(w,h)
end
local function label(parent,name,text,size,clr,z,bold)
 local o=T.label(parent,text,size,{Name=name,Bold=bold==true,Color=clr,X=Enum.TextXAlignment.Center,Z=z})
 o.Active=false;o.Selectable=false;o.TextStrokeColor3=color.Outline;o.TextStrokeTransparency=bold and .06 or .48;return o
end
-- Only the trusted shared, authored world module has a fixed public geometry
-- contract. Keep one full and one compact projection per exact module identity
-- and source version. Injected/config-preview tables are deliberately uncached.
local geometryCache=setmetatable({},{__mode="k"})
local function resolveConfig(opts)
 local ok,m=pcall(function()
  local rs=game:GetService("ReplicatedStorage");local f=rs:FindFirstChild("OverhaulWorldShared")
  local src=f and f:FindFirstChild("WorldConfig");return src and require(src)
 end)
 local canonical=if ok and type(m)=="table"then m else nil
 if type(opts.WorldConfig)=="table"then return opts.WorldConfig,opts.WorldConfig==canonical end
 return canonical,canonical~=nil
end
local function chartGeography(config,compact,canonical)
 if not config then return nil end
 if not canonical or not finite(config.Version)then return Rules.Geography(config,compact)end
 local cache=geometryCache[config]
 if not cache or cache.Version~=config.Version then cache={Version=config.Version};geometryCache[config]=cache end
 local key=if compact then "Compact"else "Full"
 local geo=cache[key]
 if not geo then geo=Rules.Geography(config,compact);cache[key]=geo end
 return geo
end
local function pointInChart(u,v)return finite(u)and finite(v)and u>=0 and u<=1 and v>=0 and v<=1 end
local function setVisible(gui,value)
 if gui.Visible~=value then gui.Visible=value end
end
local function setPosition(gui,u,v)
 if pointInChart(u,v) then gui.Position=UDim2.fromScale(u,v);setVisible(gui,true);return true end
 setVisible(gui,false);return false
end
local function connect(self,signal,callback)
 if not signal then return end
 local ok,connection=pcall(function()return signal:Connect(callback)end)
 if ok and connection then self.Connections[#self.Connections+1]=connection end
end
local function pathLine(self,gui,a,b,thickness)
 local ax,ay=Rules.Project(self.Bounds,a);local bx,by=Rules.Project(self.Bounds,b)
 if not pointInChart(ax,ay)or not pointInChart(bx,by)then setVisible(gui,false);return end
 local dx,dy=(bx-ax)*self.Bounds.W,(by-ay)*self.Bounds.H
 local length=math.sqrt(dx*dx+dy*dy)
 if length<.05 then setVisible(gui,false);return end
 gui.AnchorPoint=Vector2.new(.5,.5)
 gui.Position=UDim2.fromScale((ax+bx)*.5,(ay+by)*.5);gui.Size=UDim2.new(length/self.Bounds.W,0,0,thickness or (self.Compact and 1 or 2))
 gui.Rotation=math.deg(math.atan2(dy,dx));setVisible(gui,true)
end
local function marker(parent,name,clr,size,z,shape)
 local root=frame(parent,name,clr,z,1);root.AnchorPoint=Vector2.new(.5,.5);root.Size=UDim2.fromOffset(size,size)
 if shape=="Pin"then
  local halo=frame(root,"PinHalo",color.Outline,z,.06);halo.Position=UDim2.fromScale(.07,.03);halo.Size=UDim2.fromScale(.86,.86);T.round(halo,99)
  local tip=frame(root,"PinTip",clr,z+2,0);tip.AnchorPoint=Vector2.new(.5,.5);tip.Position=UDim2.fromScale(.5,.64);tip.Size=UDim2.fromScale(.46,.46);tip.Rotation=45;T.edge(tip,color.Outline,1,0)
  local cap=frame(root,"PinHead",clr,z+3,0);cap.AnchorPoint=Vector2.new(.5,.5);cap.Position=UDim2.fromScale(.5,.38);cap.Size=UDim2.fromScale(.65,.65);T.round(cap,99);T.edge(cap,color.Outline,1,0)
  local hole=frame(cap,"PinCenter",color.Outline,z+4,0);hole.Position=UDim2.fromScale(.35,.35);hole.Size=UDim2.fromScale(.30,.30);T.round(hole,99)
 elseif shape=="Arch" or shape=="Gate"or shape=="Dock"then
  local disc=frame(root,"IllustratedMarkerDisc",color.Outline,z,0);disc.Position=UDim2.fromScale(.04,.04);disc.Size=UDim2.fromScale(.92,.92);T.round(disc,99);T.edge(disc,clr,1,.2)
  if shape=="Dock"then
   local stem=frame(root,"AnchorStem",clr,z+2,0);stem.Position=UDim2.fromScale(.43,.22);stem.Size=UDim2.fromScale(.14,.55);T.round(stem,1)
   local cross=frame(root,"AnchorCrossbar",clr,z+2,0);cross.Position=UDim2.fromScale(.24,.34);cross.Size=UDim2.fromScale(.52,.12);T.round(cross,1)
   local arc=frame(root,"AnchorFlukes",clr,z+2,1);arc.Position=UDim2.fromScale(.19,.43);arc.Size=UDim2.fromScale(.62,.35);T.round(arc,99);T.edge(arc,clr,2,0)
  else
   local arch=frame(root,"ArchedOpening",clr,z+1,0);arch.Position=UDim2.fromScale(.19,.17);arch.Size=UDim2.fromScale(.62,.62);T.round(arch,shape=="Gate"and 3 or 8)
   local opening=frame(root,"OpenChannel",color.Outline,z+2,0);opening.Position=UDim2.fromScale(.34,.35);opening.Size=UDim2.fromScale(.32,.49);T.round(opening,shape=="Gate"and 2 or 5)
  end
 elseif shape=="Diamond"then
  local d=frame(root,"Diamond",clr,z+1,0);d.AnchorPoint=Vector2.new(.5,.5);d.Position=UDim2.fromScale(.5,.5);d.Size=UDim2.fromScale(.62,.62);d.Rotation=45
  T.edge(d,color.Background,1,0)
 elseif shape=="Cross"then
  local halo=frame(root,"SurveyDisc",color.Outline,z,0);halo.Position=UDim2.fromScale(.04,.04);halo.Size=UDim2.fromScale(.92,.92);T.round(halo,99)
  local a=frame(root,"CrossH",clr,z+1,0);a.Position=UDim2.fromScale(.15,.39);a.Size=UDim2.fromScale(.70,.22)
  local b=frame(root,"CrossV",clr,z+1,0);b.Position=UDim2.fromScale(.39,.15);b.Size=UDim2.fromScale(.22,.70)
  T.round(a,1);T.round(b,1)
 elseif shape=="Home" then
  local h=frame(root,"HomeRoof",P.Gold,z+2,0);h.AnchorPoint=Vector2.new(.5,.5);h.Position=UDim2.fromScale(.5,.33);h.Size=UDim2.fromScale(.58,.58);h.Rotation=45;T.edge(h,color.Outline,1,0)
  local base=frame(root,"HomeWalls",P.White,z+3,0);base.Position=UDim2.fromScale(.23,.49);base.Size=UDim2.fromScale(.54,.38);T.edge(base,color.Outline,1,0)
  local door=frame(root,"HomeDoor",P.Cyan,z+4,0);door.Position=UDim2.fromScale(.45,.66);door.Size=UDim2.fromScale(.16,.22)
 else
  local d=frame(root,"Dot",clr,z+1,0);d.AnchorPoint=Vector2.new(.5,.5);d.Position=UDim2.fromScale(.5,.5);d.Size=UDim2.fromScale(.56,.56);T.round(d,99);T.edge(d,color.Background,1,0)
 end
 return root
end
local function ownArrow(parent,size,z)
 local root=frame(parent,"You",color.Background,z,1);root.AnchorPoint=Vector2.new(.5,.5);root.Size=UDim2.fromOffset(size,size)
 local ring=frame(root,"ReadabilityHalo",color.Background,z,0.26);ring.Position=UDim2.fromScale(.06,.06);ring.Size=UDim2.fromScale(.88,.88);T.round(ring,99);T.edge(ring,P.Cyan,1,.25)
 local a=frame(root,"DirectionalPoint",P.White,z+1,1);a.Position=UDim2.fromScale(.08,.08);a.Size=UDim2.fromScale(.84,.84)
 local left=frame(a,"ChevronLeft",P.White,z+2,0);left.AnchorPoint=Vector2.new(.5,.5);left.Position=UDim2.fromScale(.36,.35);left.Size=UDim2.fromScale(.15,.56);left.Rotation=37;T.round(left,1)
 local right=frame(a,"ChevronRight",P.White,z+2,0);right.AnchorPoint=Vector2.new(.5,.5);right.Position=UDim2.fromScale(.64,.35);right.Size=UDim2.fromScale(.15,.56);right.Rotation=-37;T.round(right,1)
 local stem=frame(a,"Shaft",P.Cyan,z+2,0);stem.AnchorPoint=Vector2.new(.5,.5);stem.Position=UDim2.fromScale(.5,.64);stem.Size=UDim2.fromScale(.16,.47);T.round(stem,1)
 return root,a
end
local function compass(parent,z,compact)
 local size=compact and 27 or 46
 local box=frame(parent,"CompassRose",color.Outline,z,.06);box.Position=UDim2.fromOffset(6,6);box.Size=UDim2.fromOffset(size,size)
 T.round(box,99);T.edge(box,color.Pin,compact and 1 or 2,.08)
 local inner=frame(box,"CompassDial",C(24,68,79),z+1,0);inner.Position=UDim2.fromScale(.12,.12);inner.Size=UDim2.fromScale(.76,.76);T.round(inner,99);T.edge(inner,C(136,210,210),1,.28)
 for i=0,3 do
  local angle=math.pi*.5*i
  local line=frame(inner,"CompassArm",i==0 and color.Pin or color.Mute,z+2,.02)
  line.AnchorPoint=Vector2.new(.5,.5);line.Position=UDim2.fromScale(.5+math.sin(angle)*.25,.5-math.cos(angle)*.25);line.Size=UDim2.new(0,compact and 1 or 2,.5,0);line.Rotation=i*90
 end
 local rose=frame(inner,"BrassRose",color.Pin,z+3,0);rose.AnchorPoint=Vector2.new(.5,.5);rose.Position=UDim2.fromScale(.5,.5);rose.Size=UDim2.fromScale(.24,.24);rose.Rotation=45;T.edge(rose,color.Outline,1,0)
 local north=label(box,"North","N",compact and 9 or 12,P.White,z+4,true);north.Position=UDim2.fromScale(.30,0);north.Size=UDim2.fromScale(.4,.23)
 if not compact then
  for _,d in ipairs({{"E",.78,.39},{"S",.31,.78},{"W",.00,.39}})do local t=label(box,"Cardinal",d[1],8,color.Mute,z+4,true);t.Position=UDim2.fromScale(d[2],d[3]);t.Size=UDim2.fromScale(.22,.2)end
 end
 return box
end
local function mapText(gui,text,clr,size,z,ox,oy,w)
 local l=label(gui,"Name",text,size,clr,z,true)
 l.AnchorPoint=Vector2.new(.5,0);l.Position=UDim2.new(.5,ox or 0,1,oy or 0);l.Size=UDim2.fromOffset(w or 110,14)
 return l
end
function View.new(parent,opts)
 opts=opts or {};local self=setmetatable({Opts=opts,Compact=opts.Compact==true or opts.Mode=="Mini",Connections={},Visible=true,State={},Cursor=nil,Dynamic={},Destroyed=false},View)
 local canonical;self.Config,canonical=resolveConfig(opts)
 self.Object=T.panel(parent,self.Compact and "MapMini"or "NavigationChart","dark")
 self.Object.Size=UDim2.fromScale(1,1);self.Object.ZIndex=opts.ZIndex or (parent.ZIndex or 4)+1
 self.BaseZ=self.Object.ZIndex;self.Object.ClipsDescendants=true
 for _,n in ipairs(self.Object:GetDescendants())do if n:IsA("GuiObject")then n.ZIndex+=self.BaseZ-2 end end
 self.Geo=chartGeography(self.Config,self.Compact,canonical)
 if not self.Geo then self.Unavailable=label(self.Object,"Unavailable","CHART UNAVAILABLE",16,P.HudText,self.BaseZ+2,true);return self end
 self.Bounds=self.Geo.Bounds
 self.Host=frame(self.Object,"ChartHost",color.Background,self.BaseZ+1,1);self.Host.ClipsDescendants=true
 self.Canvas=frame(self.Host,"ActualWorldMap",color.Background,self.BaseZ+2,0)
 self.Canvas.AnchorPoint=Vector2.new(.5,.5);self.Canvas.Position=UDim2.fromScale(.5,.5);self.Canvas.Size=UDim2.fromScale(1,1);self.Canvas.ClipsDescendants=true
 T.make("UIAspectRatioConstraint",self.Canvas,{AspectRatio=self.Bounds.W/self.Bounds.H,AspectType=Enum.AspectType.FitWithinMaxSize,DominantAxis=Enum.DominantAxis.Width})
 T.round(self.Canvas,self.Compact and 7 or 12);T.edge(self.Canvas,color.Outline,self.Compact and 2 or 3,.03)
 self:_buildStatic()
 self:_buildDynamic()
 if not self.Compact then self:_buildControls()end
 self:_buildInput();self:_layout(true)
 return self
end
function View:_buildStatic()
 local root=self.Canvas;local z=self.BaseZ+6;local terrainZ=self.BaseZ+3
 self.RegionGui={};self.EventGui={};self.ZoneLabels={};self.LandmarkLabels={};self.AccessCaptions={};self.TinyDetail={};self.WaterParts={}
 for _,r in ipairs(self.Geo.Regions)do
  local f=frame(root,r.Id,color.Background,z+1,1)
  place(f,r.X,r.Y,r.W,r.H)
  self.RegionGui[r.Id]={Object=f,Data=r}
  local ring=frame(root,"EventCoverage_"..r.Id,color.EventStorm,z+7,.91);ring.AnchorPoint=Vector2.new(.5,.5);T.round(ring,99)
  local corner=ring:FindFirstChildOfClass("UICorner");corner.CornerRadius=UDim.new(.5,0)
  local stroke=T.edge(ring,color.EventStorm,2,.28);ring.Visible=false
  self.EventGui[r.Id]={Circle=ring,Stroke=stroke}
 end
 local paint=self.Geo.RadialPaint
 if paint then
  -- Exact native circular geometry inside the actual south half-disc clip.
  -- The parent is only a clipping rectangle, not a water-coloured box.
  for i,row in ipairs(paint.Rects)do
   local art=row.ZoneId and zoneArt[row.ZoneId];local fill=art and art.Fill or (if row.Kind=="Saltwater"then color.Salt else color.Fresh)
   local f=frame(root,"CanonicalWaterRect_"..i,fill,terrainZ+(if row.ZoneId then 1 else 0),0)
   place(f,row.X,row.Y,row.W,row.H)
  end
  local c=paint.Clip;self.RadialClip=frame(root,"CanonicalSouthHalfDiscClip",color.Background,terrainZ,1);place(self.RadialClip,c.X,c.Y,c.W,c.H);self.RadialClip.ClipsDescendants=true
  for i,row in ipairs(paint.Discs)do
   local art=row.ZoneId and zoneArt[row.ZoneId];local fill=art and art.Fill or color.Fresh
   local disc=frame(self.RadialClip,"CanonicalDisc_"..row.Kind,fill,terrainZ+i-1,0)
   disc.AnchorPoint=Vector2.new(.5,.5);disc.Position=UDim2.fromScale(.5,0);disc.Size=UDim2.fromScale(row.Radius*2/c.WorldW,row.Radius*2/c.WorldH)
   local corner=T.round(disc,99);corner.CornerRadius=UDim.new(.5,0)
  end
 else
  for i,row in ipairs(self.Geo.WaterBands)do
   local art=row.ZoneId and zoneArt[row.ZoneId]
   local fill=art and art.Fill or (if row.Kind=="Saltwater"then color.Salt else color.Fresh)
   local f=frame(root,"WaterFootprint_"..i,fill,terrainZ+(row.Layer or 1),0)
   place(f,row.X,row.Y,row.W,row.H);self.WaterParts[#self.WaterParts+1]={Object=f,Data=row}
  end
 end
 for _,edge in ipairs(self.Geo.BoundaryLines or {})do
  local isGate=edge.Kind=="Gate";local isWall=edge.Kind=="Wall"
  if not isGate and (not self.Compact or edge.Kind~="HabitatBoundary")then local f=frame(root,edge.Kind,isWall and C(150,191,208)or color.Grid,z+3,if isWall then .22 else .48)
   pathLine(self,f,edge.A,edge.B,if self.Compact then 1 else (if isWall then 2 else 1))end
 end
 if not self.Compact then
  -- Major chart grid on 200 real studs; minor fiducial marks only at water
  -- intersections. Decorative drafting texture, not invented bathymetry.
  for x=math.ceil(self.Bounds.MinX/200)*200,self.Bounds.MaxX,200 do
   local f=frame(root,"Longitude",color.Grid,z+2,.85);f.Position=UDim2.fromScale((x-self.Bounds.MinX)/self.Bounds.W,0);f.Size=UDim2.new(0,1,1,0)
  end
  for zz=math.ceil(self.Bounds.MinZ/200)*200,self.Bounds.MaxZ,200 do
   local f=frame(root,"Latitude",color.Grid,z+2,.85);f.Position=UDim2.fromScale(0,(zz-self.Bounds.MinZ)/self.Bounds.H);f.Size=UDim2.new(1,0,0,1)
  end
  for x=math.ceil(self.Bounds.MinX/100)*100,self.Bounds.MaxX,100 do
   for zz=math.ceil(self.Bounds.MinZ/100)*100,self.Bounds.MaxZ,100 do
    if ((x+zz)/100)%2~=0 then
     local p=Vector3.new(x,0,zz)
     if self.Config.RegionFootprintAt(p)and not Rules.IsLand(self.Config,p)then
      local u,v=Rules.Project(self.Bounds,p);local tick=frame(root,"DraftingFiducial",color.Grid,z+2,.63)
      tick.AnchorPoint=Vector2.new(.5,.5);tick.Position=UDim2.fromScale(u,v);tick.Size=UDim2.fromOffset(2,2)
     end
    end
   end
  end
 end
 -- Exact authored stepped floor footprints receive a low-key tint only.
 -- Organic, layered generalized scenery contours are separate. Their
 -- shapes follow actual habitat sites, never hidden capture targets.
 local atlas={}
 for _,row in ipairs(self.Geo.Atlas or {})do atlas[row.Id]=row end
 for _,zone in ipairs(self.Geo.Zones)do
  local art=zoneArt[zone.Id]or {Fill=color.Zone,Bands={color.Zone},Rim=color.Grid}
  local data=atlas[zone.Id]
  if data and not self.Compact then
   -- Layered round footprints centered on actual scenery locations:
   -- smooth top-down relief rather than blocky rectangular region fills.
   for i,site in ipairs(data.Sites)do
    if i>(if self.Compact then 4 else 12)then break end
    local u,v=Rules.Project(self.Bounds,site.Position)
    local baseRadius=site.Radius+5
    local wide=if site.Kind=="Arch"or site.Kind=="Log" then 1.25 else 1
    local aspect=if site.Kind=="Arch"or site.Kind=="Log"or site.Kind=="Root" then .65 else .88
    while baseRadius>2 and not self.Config.ZoneContainsDisk(zone.Id,site.Position,baseRadius*math.max(wide,aspect))do baseRadius*=.7 end
    if baseRadius<=2 then continue end
    local shade=frame(root,"ReliefFootprint_"..site.Id,art.Bands[1],z+4,.23)
    shade.AnchorPoint=Vector2.new(.5,.5);shade.Position=UDim2.fromScale(u,v)
    shade.Size=UDim2.fromScale(baseRadius*2*wide/self.Bounds.W,baseRadius*2*aspect/self.Bounds.H);shade.Rotation=-site.Yaw
    local corner=T.round(shade,1);corner.CornerRadius=UDim.new(.5,0)
    if not self.Compact and i<=6 then
     local relief=frame(shade,"ReliefHighlight",art.Bands[2],z+5,.20);place(relief,.12,.12,.76,.76)
     local rc=T.round(relief,1);rc.CornerRadius=UDim.new(.5,0)

    end
   end
   for layer,row in ipairs(data.Layers)do
    for i,line in ipairs(row.Lines or {})do
     if i>16 then break end
     local f=frame(root,"TerrainContour_"..zone.Id.."_"..layer.."_"..i,art.Rim,z+5,.44)
     pathLine(self,f,line.A,line.B,1)
    end
   end
   -- Real terrain-site symbols, generalized to small marks at recorded
   -- centers. Visual orientation is illustrative, not collision extent.
   if not self.Compact then
    for i,site in ipairs(data.Sites)do
     if i>6 then break end
     local u,v=Rules.Project(self.Bounds,site.Position)
     local size=math.clamp(math.floor(site.Radius*.30+.5),3,8)
     local symbol=frame(root,"TerrainGlyph_"..site.Id,art.Rim,z+6,1);self.TinyDetail[#self.TinyDetail+1]=symbol
     symbol.AnchorPoint=Vector2.new(.5,.5);symbol.Position=UDim2.fromScale(u,v);symbol.Size=UDim2.fromOffset(size*2,size*2)
     symbol.Rotation=site.Yaw
     local fill=frame(symbol,"Relief",art.Rim,z+6,.28)
     if site.Kind=="Rock"or site.Kind=="Glow"then
      place(fill,.12,.25,.76,.5);fill.Rotation=25;
     elseif site.Kind=="Log"or site.Kind=="Arch"then
      place(fill,.05,.36,.9,.23);
     else
      -- Forked frond silhouette from the real terrain category.
      place(fill,.14,.13,.18,.71);fill.Rotation=-26
      local d=frame(symbol,"Frond",art.Rim,z+6,.27);place(d,.53,.13,.18,.71);d.Rotation=26
     end
    end
   end
  end
  if not self.Compact then
   -- Names sit above the scenery, not inside a box. Use real floor
   -- depth, short fallback on a narrow phone, and no pseudo soundings.
   local name=label(root,"ZoneName_"..zone.Id,string.upper(zone.Name),11,color.Text,z+7,true)
   name.AnchorPoint=Vector2.new(.5,.5);name.Size=UDim2.new(math.min(zone.W+0.025,.30),0,0,16)
   local labelU,labelV=Rules.Project(self.Bounds,zone.ReferencePosition)
   local radial=self.Config.Radial
   local source=self.Config.GetZone(zone.Id)
   if radial and source and finite(source.InnerRadius)and finite(source.OuterRadius)then
    local r=(source.InnerRadius+source.OuterRadius)*.5;local a=math.rad(108);local p=Vector3.new(radial.Center.X+r*math.cos(a),0,radial.Center.Z+r*math.sin(a))
    if self.Config.ZoneFootprintAt(p)==source then labelU,labelV=Rules.Project(self.Bounds,p)end
   end
   labelU,labelV=labelU or zone.X+zone.W*.5,labelV or zone.Y+zone.H*.5
   zone.LabelU,zone.LabelV=labelU,labelV
   name.Position=UDim2.fromScale(labelU,labelV)
   name.TextScaled=true;T.make("UITextSizeConstraint",name,{MinTextSize=8,MaxTextSize=13})
   local depth=label(root,"FloorDepth_"..zone.Id,tostring(-zone.FloorY).." studs",9,art.Rim,z+7,true)
   depth.AnchorPoint=Vector2.new(.5,.5);depth.Size=UDim2.fromOffset(85,12);depth.Position=if zone.Id=="SaltglassReach" then UDim2.fromScale(zone.X+zone.W*.74,zone.Y+zone.H*.24) else UDim2.new(labelU,0,labelV,14)
   self.ZoneLabels[zone.Id]={Label=name,Depth=depth,Data=zone,Full=if zone.Id=="SaltglassReach"then"SALTGLASS REACH"else string.upper(zone.Name),Short=({SunlitShelf="SHELF",Rootmaze="ROOTMAZE",DeepGrotto="GROTTO",SaltglassReach="SALTGLASS"})[zone.Id]or zone.Name}
  end
 end
 if not self.Compact then
  for _,region in ipairs(self.Geo.Regions)do
   local f=label(root,"Access_"..region.Id,"",11,P.Gold,z+8,true)
   local u=region.X+region.W*.50;local v=region.Y+region.H*.18
   if region.WaterType=="Freshwater"and self.Config.Radial then
    local rr=self.Config.Radial;local p=Vector3.new(rr.Center.X-rr.OuterRadius*.55,0,rr.Center.Z+rr.OuterRadius*.28)
    if self.Config.RegionFootprintAt(p) and not Rules.IsLand(self.Config,p)then u,v=Rules.Project(self.Bounds,p)end
   end
   f.AnchorPoint=Vector2.new(.5,.5);f.Position=UDim2.fromScale(u,v);f.Size=UDim2.new(math.min(region.W*.90,.50),0,0,16);f.Visible=false
   f.TextScaled=true;T.make("UITextSizeConstraint",f,{MinTextSize=8,MaxTextSize=11});self.AccessCaptions[region.Id]={Label=f,Region=region}
   if region.WaterType=="Saltwater"then self.SaltLeader=frame(root,"SaltglassCalloutLeader",color.Mute,z+8,.20);self.SaltLeader.Visible=false end
  end
 end
 -- The real superellipse shoreline is surrounded by clearly decorative
 -- drafting offsets. These are coast-relative chart ornament (not extra
 -- land or fabricated measured depth contours); native land validation
 -- remains identical. Render only in real charted water.
 for _,factor in ipairs(self.Compact and {1.07}or{1.075})do
  local shore=Rules.Shore(self.Config,self.Compact and 16 or 24,factor)
  for i,a in ipairs(shore)do
   local b=shore[i%#shore+1]
   if self.Config.RegionFootprintAt(a)and self.Config.RegionFootprintAt(b)then
    local edge=frame(root,"CoastalDraftingContour",C(102,198,186),z+3,factor>1.1 and .74 or .42);pathLine(self,edge,a,b,1)
   end
  end
 end
 -- Low-frequency cartographic water hachures, not extra landmarks.
 -- Draw a small number only in actual open water, outside island.
 if not self.Compact then
  for row=0,3 do
   for col=0,6 do
    local x=-117+col*106+(row%2)*45;local zz=-68+row*126
    local p=Vector3.new(x,0,zz)
    local noHabitat=self.Config.ZoneFootprintAt(p)==nil
    if noHabitat and self.Config.RegionFootprintAt(p)and not Rules.IsLand(self.Config,p)then
     local u,v=Rules.Project(self.Bounds,p)
     local f=frame(root,"WaterHachure",C(110,191,204),z+3,.69);self.TinyDetail[#self.TinyDetail+1]=f;f.AnchorPoint=Vector2.new(.5,.5);f.Position=UDim2.fromScale(u,v);f.Size=UDim2.fromOffset(12,1);f.Rotation=-16
     local g=frame(root,"WaterHachure",C(110,191,204),z+3,.83);self.TinyDetail[#self.TinyDetail+1]=g;g.AnchorPoint=Vector2.new(.5,.5);g.Position=UDim2.new(u,4,v,5);g.Size=UDim2.fromOffset(8,1);g.Rotation=-16
    end
   end
  end
 end
 -- Build the actual original irregular island with narrow horizontal bands,
 -- preserving coastline. Filled bands overlap by 1 px only to seal raster seams.
 local collision=self.Config.IslandCollisionFootprint
 if collision then local p=frame(root,"ActualIslandCollisionLand",color.Land,z+7,0);place(p,(collision.MinX-self.Bounds.MinX)/self.Bounds.W,(collision.MinZ-self.Bounds.MinZ)/self.Bounds.H,(collision.MaxX-collision.MinX)/self.Bounds.W,(collision.MaxZ-collision.MinZ)/self.Bounds.H)end
 for i,b in ipairs(self.Geo.Land)do
  local p=frame(root,"IslandBand_"..i,color.Land,z+7,0)
  p.Position=UDim2.fromScale(b.X,b.Y);p.Size=UDim2.new(b.W,0,b.H,1)
 end
 for i,b in ipairs(self.Geo.LandCore or {})do
  local p=frame(root,"IslandTopBand_"..i,color.LandCore,z+7,0)
  p.Position=UDim2.fromScale(b.X,b.Y);p.Size=UDim2.new(b.W,0,b.H,1)
 end
 for i,a in ipairs(self.Geo.Shore)do
  local b=self.Geo.Shore[i%#self.Geo.Shore+1];local f=frame(root,"ShoreEdge_"..i,color.Shore,z+8,.08);pathLine(self,f,a,b,self.Compact and 1 or 2)
 end
 for _,structure in ipairs(self.Geo.Infrastructure or {})do
  local isProm=structure.Id=="Promenade"
  local clr=if isProm then color.Promenade elseif structure.Id:find("Pontoon",1,true)then color.Pontoon else color.Harbor
  local f=frame(root,"Actual_"..structure.Id,clr,z+8,0);place(f,structure.X,structure.Y,structure.W,structure.H)
  if not self.Compact then T.round(f,2);T.edge(f,color.Shore,1,.25)end
 end
 self.PlotMarks={}
 if not self.Compact then
  local psize=self.Config.PlotSize
  for _,p in ipairs(self.Geo.Plots)do
   local u,v=Rules.Project(self.Bounds,p.Position)
   local f=frame(root,"Plot_"..p.Id,color.Plot,z+8,.45);f.AnchorPoint=Vector2.new(.5,.5);f.Position=UDim2.fromScale(u,v)
   f.Size=UDim2.fromScale(psize.X/self.Bounds.W,psize.Z/self.Bounds.H);T.round(f,2)
   self.PlotMarks[p.Id]={Part=f,Stroke=T.edge(f,color.Outline,1,.30)}
  end
 end
 -- Exact permanent StarterHall footprints. Roof/ridge symbols indicate
 -- buildings, not guessed owner-specific purchases or future expansion.
 for _,building in ipairs(self.Geo.Buildings or {})do
  local u,v=Rules.Project(self.Bounds,building.Position)
  local roof=frame(root,"StarterHall_"..building.Id,C(224,229,193),z+9,.03)
  roof.AnchorPoint=Vector2.new(.5,.5);roof.Position=UDim2.fromScale(u,v);roof.Size=UDim2.fromScale(building.Size.X/self.Bounds.W,building.Size.Z/self.Bounds.H);roof.Rotation=building.Yaw
  T.edge(roof,C(45,93,92),1,.1)
  if not self.Compact then
   local slope=frame(roof,"RoofSlope",C(115,160,150),z+9,0);place(slope,.06,.07,.88,.42)
   local ridge=frame(roof,"Ridge",C(44,95,95),z+10,.1);place(ridge,.06,.47,.88,.06)
  end
 end
 if not self.Compact then
  for _,service in ipairs(self.Geo.Services or {})do
   local f=marker(root,"Service_"..service.Id,service.Id=="Research"and P.Cyan or color.Pin,11,z+10,"Cross")
   local u,v=Rules.Project(self.Bounds,service.Position);setPosition(f,u,v)
  end
 end
 for _,m in ipairs(self.Geo.Landmarks)do
  local clr=if m.Kind=="Gate"then color.Pin elseif m.Kind=="Home"then color.Outline elseif m.Kind=="Dock"then P.Mint else P.Cyan
  local symbol=if self.Compact then (if m.Kind=="Gate"then"Diamond"elseif m.Kind=="Home"then"Home"else"Dot")elseif m.Kind=="Gate"then "Gate"elseif m.Kind=="Home"then"Home"elseif m.Kind=="Dock"then"Dock"else"Arch"
  local n=marker(root,"Mark_"..m.Id,clr,self.Compact and 13 or 20,z+10,symbol)
  local u,v=Rules.Project(self.Bounds,m.Position);setPosition(n,u,v)
  if not self.Compact then
   -- Public labels are deliberately sparse; home/dock share one geographical
   -- cluster so the home label is enough, gate remains explicit.
   if m.Id~="Harbor"then
    local l=mapText(n,m.Name,color.Text,10,z+11,-2,1,110)
    if m.Kind=="Home"then l.TextStrokeTransparency=.15 end
    self.LandmarkLabels[m.Id]={Text=l,Full=m.Name,Marker=n,Kind=m.Kind}
   end
  end
 end
 if not self.Compact then
  local basin=label(root,"BasinTitle","STORMGLASS BASIN",12,C(144,212,216),z+4,true)
  basin.AnchorPoint=Vector2.new(.5,.5);basin.Position=UDim2.fromScale(.33,.22);basin.Size=UDim2.new(.35,0,0,20);basin.TextStrokeTransparency=.72;basin.TextScaled=true
  T.make("UITextSizeConstraint",basin,{MinTextSize=8,MaxTextSize=13});self.BasinTitle=basin
 end
 local gate=self.Geo.Gate
 if gate and finite(gate.MinX)and finite(gate.MaxX)then
  local a=Vector3.new(gate.MinX,0,gate.BoundaryZ);local b=Vector3.new(gate.MaxX,0,gate.BoundaryZ)
  local f=frame(root,"ActualGateOpening",P.Gold,z+6,.1);pathLine(self,f,a,b)
  local u,v=Rules.Project(self.Bounds,gate.Center);local l=label(root,"GateBadge",self.Compact and ""or "PASSAGE",9,P.Gold,z+7,true)
  l.AnchorPoint=Vector2.new(.5,1);l.Position=UDim2.new(u,0,v,-10);l.Size=UDim2.fromOffset(56,10);self.GateCaption=l
 end
 -- Compass/scale use true world units. On the compact chart only the north
 -- pointer remains, leaving the small navigational area legible.
 self.Compass=compass(root,z+9,self.Compact)
 if not self.Compact then
  local scale=frame(root,"HundredStudScale",color.Mute,z+9,0);scale.AnchorPoint=Vector2.new(1,1);scale.Position=UDim2.new(1,-9,1,-11);scale.Size=UDim2.new(100/self.Bounds.W,0,0,2)
  for _,u in ipairs({0,.5,1})do local tick=frame(scale,"ScaleTick",color.Mute,z+9,0);tick.AnchorPoint=Vector2.new(.5,1);tick.Position=UDim2.fromScale(u,1);tick.Size=UDim2.fromOffset(1,5)end
  local t=label(root,"ScaleLabel","100 studs",11,color.Text,z+9,false);t.AnchorPoint=Vector2.new(1,1);t.Position=UDim2.new(1,-9,1,-14);t.Size=UDim2.fromOffset(72,14);t.TextXAlignment=Enum.TextXAlignment.Right
  local legend=label(root,"MapCaption","RELIEF SYMBOLS  /  DEPTHS IN STUDS",10,color.Mute,z+9,true)
  legend.AnchorPoint=Vector2.new(0,1);legend.Position=UDim2.new(0,9,1,-7);legend.Size=UDim2.new(.65,0,0,13);legend.TextXAlignment=Enum.TextXAlignment.Left;self.MapCaption=legend
  self.EventBadge=frame(root,"LiveEventBadge",color.Background,z+10,.12);self.EventBadge.Position=UDim2.fromOffset(7,55);self.EventBadge.Size=UDim2.fromOffset(112,28);T.round(self.EventBadge,5);T.edge(self.EventBadge,color.Grid,1,.5);self.EventBadge.Visible=false
  self.EventBadgeText=label(self.EventBadge,"CurrentEvent","",9,color.Text,z+11,true);self.EventBadgeText.Size=UDim2.new(1,-6,1,-4);self.EventBadgeText.Position=UDim2.fromOffset(3,2);self.EventBadgeText.TextWrapped=true;self.EventBadgeText.TextScaled=true
  T.make("UITextSizeConstraint",self.EventBadgeText,{MinTextSize=7,MaxTextSize=10})
 end
end
function View:_buildDynamic()
 local root=self.Canvas;local z=self.BaseZ+6
 self.SurveyGui={}
 for _,row in ipairs({{Id="SaltwaterSurvey",Position=self.Config.SaltSurveyPoint},{Id="DeepGrottoSurvey",Position=self.Config.DeepSurveyPoint}})do
  if pos(row.Position)then
   local mark=marker(root,"Survey_"..row.Id,P.Gold,self.Compact and 10 or 17,z+9,"Cross")
   local u,v=Rules.Project(self.Bounds,row.Position);setPosition(mark,u,v);mark.Visible=false
   local name=if self.Compact then nil else mapText(mark,"SURVEY",P.Gold,10,z+10,0,-1,100)
   self.SurveyGui[row.Id]={Object=mark,Text=name}
  end
 end
 self.Paths={};self.PathBack={}
 for i=1,(if self.Compact then 4 else Rules.MaxRouteLegs)do
  local back=frame(root,"RouteOutline_"..i,color.Outline,z+12,0);back.Visible=false;self.PathBack[i]=back
  local f=frame(root,"RouteLeg_"..i,color.Pin,z+13,0);f.Visible=false;self.Paths[i]=f
 end
 self.WaypointMark=marker(root,"Waypoint",color.Pin,self.Compact and 18 or 25,z+14,"Pin");self.WaypointMark.Visible=false
 self.OwnArrow,self.ArrowDirection=ownArrow(root,self.Compact and 19 or 28,z+15);self.OwnArrow.Visible=false
 if not self.Compact then
  self.CursorMark=frame(root,"GamepadCursor",P.Cyan,z+13,1);self.CursorMark.AnchorPoint=Vector2.new(.5,.5);self.CursorMark.Size=UDim2.fromOffset(24,24);T.edge(self.CursorMark,P.Cyan,1.5,.15);T.round(self.CursorMark,99);self.CursorMark.Visible=false
  local h=frame(self.CursorMark,"Horizontal",P.Cyan,z+14,0);h.Position=UDim2.fromScale(.31,.47);h.Size=UDim2.fromScale(.38,.06)
  local v=frame(self.CursorMark,"Vertical",P.Cyan,z+14,0);v.Position=UDim2.fromScale(.47,.31);v.Size=UDim2.fromScale(.06,.38)
 end
end
function View:_buildControls()
 local z=self.BaseZ+3
 self.Control=frame(self.Object,"MapHintStrip",C(10,35,51),z,.13)
 T.round(self.Control,8);T.edge(self.Control,color.Outline,2,.05)
 self.Status=label(self.Control,"Status","Click water  •  Double-click pin to clear",12,color.Text,z+1,true)
 self.Status.Size=UDim2.new(1,-14,1,0);self.Status.Position=UDim2.fromOffset(7,0);self.Status.TextWrapped=false
 self.Status.TextTruncate=Enum.TextTruncate.AtEnd;self.Status.TextXAlignment=Enum.TextXAlignment.Center;self.Status.TextScaled=true
 T.make("UITextSizeConstraint",self.Status,{MinTextSize=9,MaxTextSize=13})
end
function View:_buildInput()
 local z=self.BaseZ+23
 self.Hit=T.make("TextButton",self.Canvas,{Name=self.Compact and "ExpandMap"or "WaypointCanvas",Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0,Text="",AutoButtonColor=false,ZIndex=z,Selectable=true,Active=true})
 if self.Compact then
  connect(self,self.Hit.Activated,function() if self.Visible and type(self.Opts.OnExpand)=="function"then self.Opts.OnExpand()end end)
  return
 end
 connect(self,self.Hit.InputBegan,function(input)
  if not self.Visible then return end
  if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
   self.PointerStart=input.Position
  end
 end)
 connect(self,self.Hit.Activated,function(input)
  if not self.Visible then return end
  if input and (input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1)then
   local point=input.Position;local start=self.PointerStart;self.PointerStart=nil
   if start and point and (Vector2.new(start.X,start.Y)-Vector2.new(point.X,point.Y)).Magnitude>15 then self.LastTap=nil;return end
   self:SelectScreenPoint(point,"Gui",input.UserInputType==Enum.UserInputType.Touch and "Touch"or "Pointer")
  else self:ConfirmCursor()end
 end)
 connect(self,self.Hit.SelectionGained,function()self:_ensureCursor();self:_drawCursor()end)
 connect(self,self.Hit.SelectionLost,function()if self.CursorMark then self.CursorMark.Visible=false end end)
end
-- Use rounded shared endpoints, not separately rounded positions and
-- lengths. This seals horizontal one-pixel seams without widening any
-- conservative canonical strip or changing its pointer transform.
function View:_layoutWater(w,h)
 for _,part in ipairs(self.WaterParts or {})do
  local a=part.Data;local x0=math.floor(a.X*w+.5);local x1=math.floor((a.X+a.W)*w+.5)
  local y0=math.floor(a.Y*h+.5);local y1=math.floor((a.Y+a.H)*h+.5)
  local o=part.Object;o.Position=UDim2.fromOffset(x0,y0);o.Size=UDim2.fromOffset(math.max(0,x1-x0),math.max(0,y1-y0));o.Visible=x1>x0 and y1>y0
 end
end
function View:_layout(force)
 if not self.Host then return end
 local ok,size=pcall(function()return self.Object.AbsoluteSize end);local w,h
 if ok and size then w,h=size.X,size.Y end
 if self.LayoutRect and finite(self.LayoutRect.W)and finite(self.LayoutRect.H)then w,h=self.LayoutRect.W,self.LayoutRect.H end
 if not finite(w)or not finite(h)or w<20 or h<20 then w,h=self.Compact and 210 or 640,self.Compact and 196 or 430 end
 if not force and self.LastW==w and self.LastH==h then return end;self.LastW=w;self.LastH=h
 if self.Compact then self.Host.Position=UDim2.fromOffset(5,5);self.Host.Size=UDim2.new(1,-10,1,-10);local f=Rules.Fit(self.Bounds,math.max(1,w-10),math.max(1,h-10));if f then self:_layoutWater(f.W,f.H)end;return end
 local strip=if h<250 then 22 else 26
 self.Host.Position=UDim2.fromOffset(5,5);self.Host.Size=UDim2.new(1,-10,1,-strip-15)
 self.Control.Position=UDim2.new(0,5,1,-strip-5);self.Control.Size=UDim2.new(1,-10,0,strip)
 self.Status.TextSize=w<350 and 11 or 13
 local fit=Rules.Fit(self.Bounds,math.max(1,w-10),math.max(1,h-strip-15))
 local chartW=fit and fit.W or w-10
 local chartH=fit and fit.H or math.max(1,h-strip-15)
 self:_layoutWater(chartW,chartH)
 self.NarrowMap=chartW<430;self.TinyChart=chartW<280;self.SaltOutside=chartW<600
 if self.Compass then local compassSize=if self.TinyChart then 27 else 46;self.Compass.Size=UDim2.fromOffset(compassSize,compassSize)
  self.Compass.Position=if self.NarrowMap then UDim2.new(0,6,1,-compassSize-6)else UDim2.fromOffset(6,6)end
 if self.EventBadge then
  self.EventBadge.Position=UDim2.fromOffset(7,self.TinyChart and 35 or 55)
  self.EventBadge.Size=UDim2.fromOffset(self.TinyChart and 74 or 112,self.TinyChart and 15 or 28)
  self.EventBadgeText.TextSize=self.TinyChart and 8 or 9;self.EventBadgeText.TextWrapped=not self.TinyChart
 end
 for id,row in pairs(self.ZoneLabels)do
  row.Label.Text=if self.TinyChart and id=="Rootmaze"then "ROOT"else self.NarrowMap and row.Short or row.Full
  -- TextScaled must fit the actual short landscape width at its minimum
  -- readable size. Labels may generalize/shift slightly; markers stay exact.
  local minWidth=if self.TinyChart then ({SunlitShelf=39,Rootmaze=34,DeepGrotto=43,SaltglassReach=55})[id]or 40
   elseif self.NarrowMap then ({SunlitShelf=42,Rootmaze=56,DeepGrotto=43,SaltglassReach=58})[id]or 50 else 62
  local width=math.floor(math.max(minWidth,math.min(row.Data.W+.025,.30)*chartW)+.5)
  local half=(width*.5+2)/chartW
  row.Label.Size=UDim2.fromOffset(width,16)
  row.Label.Position=UDim2.fromScale(math.clamp(row.Data.LabelU or row.Data.X+row.Data.W*.5,half,math.max(half,1-half)),row.Data.LabelV or row.Data.Y+.014)
  if row.Depth then row.Depth.Visible=not self.NarrowMap end
 end
 -- Keep the real Saltglass title and its certificate restriction on
 -- separate pixel-spaced rows. Scale-only anchors used to overlap at
 -- every short landscape size; these text offsets never alter geography.
 local salt=self.ZoneLabels.SaltglassReach
 local access=self.AccessCaptions.SaltglassReach
 if salt and access then
  local namePos=salt.Label.Position
  local region=access.Region
  local rowH=if self.NarrowMap then 10 else 12
  local titleW=salt.Label.Size.X.Offset
  local captionW=math.max(1,math.floor(region.W*chartW-4))
  if self.SaltOutside then
   -- The true narrower cove may contain a survey marker only a few
   -- pixels from its top. Put its label in the empty north-west void
   -- with a short leader to the exact cove edge, never over a marker.
   titleW=math.min(math.max(55,titleW),math.floor(region.X*chartW)-6)
   titleW=math.max(40,titleW)
   captionW=titleW
   local u=(region.X*chartW-titleW*.5-5)/chartW
   salt.Label.Size=UDim2.fromOffset(titleW,rowH)
   salt.Label.Position=UDim2.new(u,0,region.Y,1+rowH/2)
   access.Label.Position=UDim2.new(u,0,region.Y,2+rowH*1.5)
   if self.SaltLeader then
    self.SaltLeader.Position=UDim2.new(region.X,-4,region.Y,1+math.floor(rowH/2))
    self.SaltLeader.Size=UDim2.fromOffset(9,1);self.SaltLeader.Visible=true
   end
  else
   salt.Label.Size=UDim2.fromOffset(titleW,rowH)
   salt.Label.Position=UDim2.new(namePos.X.Scale,0,region.Y,1+rowH/2)
   access.Label.Position=UDim2.fromScale(namePos.X.Scale,region.Y+region.H*.50)
   if self.SaltLeader then self.SaltLeader.Visible=false end
  end
  access.Label.Size=UDim2.fromOffset(captionW,rowH)
  self.SaltCaptionText=if not self.NarrowMap then "SALT CERT REQUIRED"
   elseif captionW>=64 then "SALT LOCKED" else "LOCKED"
  if salt.Depth then
   -- On wide charts the mid-cove caption fits between the real reef
   -- landmark and the surveyed site. Keep depth in the open southeast
   -- margin, away from the gate and the other public labels.
   salt.Depth.Size=UDim2.fromOffset(54,10)
   salt.Depth.Position=if self.SaltOutside then UDim2.new(salt.Label.Position.X.Scale,0,region.Y,3+rowH*2+5)else UDim2.fromScale(region.X+region.W*.77,region.Y+region.H*.93)
  end
 end
 if self.OwnArrow then self.OwnArrow.Size=UDim2.fromOffset(self.TinyChart and 20 or 28,self.TinyChart and 20 or 28)end
 if self.WaypointMark then self.WaypointMark.Size=UDim2.fromOffset(self.TinyChart and 18 or 25,self.TinyChart and 18 or 25)end
 if self.CursorMark then self.CursorMark.Size=UDim2.fromOffset(self.TinyChart and 19 or 24,self.TinyChart and 19 or 24)end
 for _,m in pairs(self.SurveyGui or {})do m.Object.Size=UDim2.fromOffset(self.TinyChart and 11 or 17,self.TinyChart and 11 or 17)end
 for id,row in pairs(self.LandmarkLabels)do
  row.Marker.Visible=not self.NarrowMap or row.Kind~="Landmark"
  row.Marker.Size=UDim2.fromOffset(self.TinyChart and 14 or 20,self.TinyChart and 14 or 20)
  row.Text.Visible=not self.NarrowMap or id=="Home"or id=="Gate"
  row.Text.Text=if self.TinyChart and id=="Home"then "ISLAND" elseif self.NarrowMap and id=="Home"then "STORMGLASS"elseif self.NarrowMap and id=="Gate"then "GATE"else row.Full
  row.Text.Size=UDim2.fromOffset(self.TinyChart and id=="Home"and 52 or 110,14)
 end
 if self.MapCaption then self.MapCaption.Visible=not self.NarrowMap end
 if self.BasinTitle then self.BasinTitle.Visible=not self.TinyChart end
 for _,detail in ipairs(self.TinyDetail or {})do detail.Visible=not self.TinyChart end
 if self.GateCaption then self.GateCaption.Visible=not self.NarrowMap end
end
function View:SetRect(rect)
 if self.Object and rect and finite(rect.W)and finite(rect.H)and rect.W>0 and rect.H>0 then
  local r={X=math.floor((finite(rect.X)and rect.X or 0)+.5),Y=math.floor((finite(rect.Y)and rect.Y or 0)+.5),W=math.max(1,math.floor(rect.W+.5)),H=math.max(1,math.floor(rect.H+.5))}
  self.LayoutRect=r;T.place(self.Object,r);self:_layout(true)
 end
end
function View:SetVisible(visible)
 self.Visible=visible==true
 if self.Object then setVisible(self.Object,self.Visible)end
 if not self.Visible then self.LastTap=nil;self.PointerStart=nil;if self.CursorMark then setVisible(self.CursorMark,false)end end
end
local reasons={Land="Choose open water, not land.",OutsideWater="That is outside charted water.",OutsideRegion="That is outside charted water.",NoNavigableRoute="Choose another open-water route.",OutsideMap="Choose a point inside the chart.",NavigationUnavailable="Navigation is unavailable right now.",FreshwaterCertificationRequired="This frame cannot enter freshwater.",SaltwaterCertificationRequired="This frame cannot enter saltwater.",DepthRatingExceeded="This frame cannot reach that depth.",DeepPressureRequired="This area requires deep-pressure certification.",SeabedClearance="Choose deeper open water.",SurfaceClearance="Choose submerged water.",UseWaterGate="Mark the open Saltglass gate channel."}
function View:_notify(text)
 self.Feedback=text;self.FeedbackUntil=finite(self.State.Now)and self.State.Now+1.8 or nil
 if self.Status then self.Status.Text=text end
end
function View:_ensureCursor()
 if self.Cursor then return end
 local state=self.State;local u,v=Rules.Project(self.Bounds,state.Position)
 if not pointInChart(u,v)then u,v=.58,.52 end
 self.Cursor={U=math.clamp(u,.012,.988),V=math.clamp(v,.012,.988)}
end
function View:_drawCursor()
 if self.CursorMark and self.Cursor then setPosition(self.CursorMark,self.Cursor.U,self.Cursor.V)end
end
function View:MoveCursor(dx,dy)
 if not self.Visible or self.Compact or self.Destroyed or not self.Bounds or not finite(dx)or not finite(dy)then return false end
 self:_ensureCursor();local function step(v)return math.abs(v)>.2 and math.sign(v)*.035 or v end
 self.Cursor.U=math.clamp(self.Cursor.U+step(dx),0,1);self.Cursor.V=math.clamp(self.Cursor.V+step(dy),0,1);self:_drawCursor();return true
end
local function samePoint(a,b)
 if not pos(a)or not pos(b)then return false end
 return math.abs(a.X-b.X)<1 and math.abs(a.Z-b.Z)<1
end
function View:_tapClock()
 if type(self.Opts.Clock)=="function"then local ok,now=pcall(self.Opts.Clock);if ok and finite(now)then return now end end
 return os.clock()
end
function View:_canvasRect()
 if type(self.Opts.CanvasRectProvider)=="function"then return self.Opts.CanvasRectProvider(self.Canvas)end
 local ok,a,b=pcall(function()return self.Canvas.AbsolutePosition,self.Canvas.AbsoluteSize end)
 if ok then return a,b end
 return nil,nil
end
function View:_sameTap(last,target,u,v,gesture,now)
 if not last or not finite(now-last.At)or now<last.At or now-last.At>(gesture=="Touch"and .45 or .38) then return false end
 if last.Session~=self.State.WorldSessionId or last.Vehicle~=self.State.VehicleId or last.Generation~=self.State.Generation or last.Frame~=self.State.FrameId or last.Expedition~=self.State.ExpeditionId or last.Phase~=self.State.Phase or last.Gesture~=gesture then return false end
 local _,size=self:_canvasRect()
 if not size or not finite(size.X)or not finite(size.Y)or size.X<=0 or size.Y<=0 then return false end
 local dx,dy=(u-last.U)*size.X,(v-last.V)*size.Y
 if dx*dx+dy*dy>(gesture=="Touch"and 16^2 or 12^2)then return false end
 -- The first tap was accepted by the actual local route owner. Accept its
 -- current position or the previously observed position while the next
 -- immutable navigation snapshot is in flight; never clear unrelated routes.
 local current=self:GetWaypoint()
 if current and not samePoint(current,last.Target)and not samePoint(current,last.Before)then return false end
 return target~=nil
end
function View:SelectUV(u,v,gesture)
 if self.Compact or not self.Visible or self.Destroyed or not self.Config then return false end
 local target,reason=Rules.WaypointAt(self.Config,self.State,u,v)
 if not target then self.LastTap=nil;self:_notify(reasons[reason]or "Choose accessible open water.");return false,reason end
 local pointer=gesture=="Pointer"or gesture=="Touch"
 local now=pointer and self:_tapClock()or nil
 if pointer and self:_sameTap(self.LastTap,target,u,v,gesture,now)then
  self.LastTap=nil
  return self:ClearWaypoint(),"Cleared"
 end
 self.LastTap=nil
 if type(self.Opts.OnWaypoint)~="function"then return false,"NavigationUnavailable"end
 local before=self:GetWaypoint()
 local ok,accepted,message=pcall(self.Opts.OnWaypoint,target,"WAYPOINT")
 if not ok or accepted~=true then self:_notify(reasons[message]or "Waypoint unavailable. Try a different point.");return false,message end
 if pointer then self.LastTap={At=now,U=u,V=v,Target=target,Before=before,Observed=samePoint(self:GetWaypoint(),target),Session=self.State.WorldSessionId,Vehicle=self.State.VehicleId,Generation=self.State.Generation,Frame=self.State.FrameId,Expedition=self.State.ExpeditionId,Phase=self.State.Phase,Gesture=gesture}end
 self.Feedback=nil;self.Cursor={U=u,V=v}
 -- Keep an already-visible gamepad cursor synchronized without exposing it
 -- on a pointer-only chart (focus ownership stays with the existing input).
 if self.CursorMark and self.CursorMark.Visible then self:_drawCursor()end
 self:_notify("Waypoint marked  •  Steer manually")
 return true,target
end
function View:SelectScreenPoint(point,space,gesture)
 if not self.Canvas or not point then return false end
 -- InputObject.Position and GuiBase2d.AbsolutePosition already share the
 -- CoreUISafeInsets coordinate frame. Only raw GetMouseLocation/window
 -- pixels need a single explicit inset subtraction.
 local inset=Vector2.zero
 if space=="RawScreen"then
  if type(self.Opts.InsetProvider)=="function"then inset=self.Opts.InsetProvider()
  else local ok,value=pcall(function()return game:GetService("GuiService"):GetGuiInset()end);if ok and value then inset=value end end
 end
 local position,size=self:_canvasRect()
 local u,v=Rules.PointerUV(point,position,size,inset)
 if not u then self.LastTap=nil;return false,"OutsideMap"end
 return self:SelectUV(u,v,gesture or "Pointer")
end
function View:ConfirmCursor()
 if not self.Bounds or self.Compact then return false end;self:_ensureCursor();return self:SelectUV(self.Cursor.U,self.Cursor.V,"Gamepad")
end
function View:GetWaypoint()
 local waypoint=self.State and self.State.Waypoint
 if pos(waypoint)then return waypoint end
 if type(waypoint)=="table"and pos(waypoint.Position)then return waypoint.Position end
 return nil
end
function View:ClearWaypoint()
 if self.Compact or not self.Visible or type(self.Opts.OnClear)~="function"then return false end
 self.LastTap=nil
 local ok,accepted=pcall(self.Opts.OnClear)
 if ok and accepted~=false then self:_notify("Waypoint cleared.");return true end
 return false
end
function View:Update(state)
 if self.Destroyed then return end
 if type(state)~="table"then state={}end
 local previous=self.State;self.State=state
 if previous.WorldSessionId~=state.WorldSessionId or previous.VehicleId~=state.VehicleId or previous.Generation~=state.Generation or previous.ExpeditionId~=state.ExpeditionId or previous.FrameId~=state.FrameId or previous.Phase~=state.Phase then
  self.Cursor=nil;self.Feedback=nil;self.FeedbackUntil=nil;self.LastTap=nil;self.PointerStart=nil
  if self.CursorMark then self.CursorMark.Visible=false end
 end
 if self.FeedbackUntil and finite(state.Now)and state.Now>=self.FeedbackUntil then self.Feedback=nil;self.FeedbackUntil=nil end
 if self.LastTap then
  local current=self:GetWaypoint()
  if samePoint(current,self.LastTap.Target)then self.LastTap.Observed=true
  elseif self.LastTap.Observed or (current and not samePoint(current,self.LastTap.Before))then self.LastTap=nil end
 end
 if not self.Bounds or not self.Visible then return end
 self:_layout(false)
 for _,row in pairs(self.AccessCaptions or {})do
  local allowed=Rules.RegionAccess(self.Config,state,row.Region)
  setVisible(row.Label,allowed==false)
  row.Label.Text=if row.Region.WaterType=="Saltwater" then (self.SaltCaptionText or "SALT CERT REQUIRED") else "FRESH CERT REQUIRED"
 end
 local deep=self.ZoneLabels and self.ZoneLabels.DeepGrotto
 if deep and deep.Depth and finite(deep.Data.DeepPressureBelowY) then
  local frame=state.Frame
  local full=if type(frame)=="table"then frame.DeepPressure==true else type(state.FrameId)=="string"and state.FrameId:match("^KRAKEN")~=nil
  deep.Depth.Text=if full or not state.FrameId then tostring(-deep.Data.FloorY).." studs" else "DEEP CERT BELOW "..tostring(-deep.Data.DeepPressureBelowY)
  deep.Depth.Size=UDim2.fromOffset(full and 85 or 104,12)
 end
 local actor=state.Position;local au,av=Rules.Project(self.Bounds,actor)
 local heading=finite(state.Heading)and state.Heading%360 or Rules.Heading(state.LookVector or state.Forward)
 if setPosition(self.OwnArrow,au,av)then setVisible(self.ArrowDirection,heading~=nil);if heading then self.ArrowDirection.Rotation=heading end end
 for id,mark in pairs(self.PlotMarks)do
  local own=state.OwnPlotId==id;mark.Part.BackgroundTransparency=own and .67 or .90;mark.Stroke.Color=own and color.Pin or color.Outline;mark.Stroke.Transparency=own and .02 or .36
 end
 -- Keep accepted, still-present markers visible rather than invalidating
 -- their rendered descendants for every identical state update.
 local presented={}
 for _,site in ipairs(Rules.Surveys(self.Config,state.SurveySites))do
  local mark=self.SurveyGui[site.Id]
  if mark then presented[site.Id]=true;setVisible(mark.Object,true);if mark.Text then setVisible(mark.Text,not self.NarrowMap);mark.Text.Text=site.Completed and "SURVEY COMPLETE"or "SURVEY";mark.Text.TextColor3=site.Completed and P.Mint or P.Gold end end
 end
 for id,mark in pairs(self.SurveyGui)do if not presented[id]then setVisible(mark.Object,false)end end
 local current=Rules.Event(self.Config,state);local activeCircle=nil
 if self.EventBadge then
  setVisible(self.EventBadge,current~=nil)
  if current then local names=if self.TinyChart then {Stormfront="STORM",Whirlpool="WHIRL",SiltBloom="SILT"}else {Stormfront="STORMFRONT",Whirlpool="WHIRLPOOL",SiltBloom="SILT BLOOM"}
   self.EventBadgeText.Text=names[current.Kind]..(self.TinyChart and " "or "  /  ")..(self.TinyChart and current.Phase=="Warning"and "WARN"or string.upper(current.Phase))end
 end
 if current then
  local r=self.Config.RegionAt(current.Center);local entry=r and self.RegionGui[r.Id];local e=r and self.EventGui[r.Id]
  if entry and e then
   local u,v=Rules.Project(self.Bounds,current.Center)
   e.Circle.Position=UDim2.fromScale(u,v);e.Circle.Size=UDim2.fromScale(current.Radius*2/self.Bounds.W,current.Radius*2/self.Bounds.H)
   local clr=if current.Kind=="Stormfront"then color.EventStorm elseif current.Kind=="Whirlpool"then color.EventWhirl else color.EventSilt
   e.Circle.BackgroundColor3=clr;e.Stroke.Color=clr;e.Circle.BackgroundTransparency=current.Phase=="Warning"and .92 or .83;activeCircle=e.Circle;setVisible(activeCircle,true)

  end
 end
 for _,e in pairs(self.EventGui)do if e.Circle~=activeCircle then setVisible(e.Circle,false)end end
 local wp=self:GetWaypoint();local wu,wv=Rules.Project(self.Bounds,wp)
 setPosition(self.WaypointMark,wu,wv)
 local visibleLegs=0
 local waypointData=state.Waypoint
 local pending=state.Phase=="Docked"or type(waypointData)=="table"and waypointData.Pending==true
 local suspended=type(waypointData)=="table"and waypointData.Suspended==true
 local unavailable=type(waypointData)=="table"and waypointData.Unavailable==true
 if wp and pos(actor)and not pending and not suspended then
  local nodes=Rules.AcceptedRouteNodes(state)
  visibleLegs=math.max(0,math.min(#nodes-1,#self.Paths))
  for i=1,visibleLegs do
   pathLine(self,self.PathBack[i],nodes[i],nodes[i+1],self.Compact and 4 or 5)
   pathLine(self,self.Paths[i],nodes[i],nodes[i+1],self.Compact and 2 or 3)
  end
 end
 for i=visibleLegs+1,#self.Paths do setVisible(self.Paths[i],false);setVisible(self.PathBack[i],false)end
 if self.Status then
  if self.Feedback then self.Status.Text=self.Feedback
  elseif wp and pending then self.Status.Text=if self.TinyChart then "Ready for next launch" else "Waypoint marked  •  Ready for next launch"
  elseif wp and unavailable then self.Status.Text=if self.TinyChart then "Route unavailable"else "Waypoint marked  •  Move to clear water"
  elseif wp and suspended then self.Status.Text=if self.TinyChart then "Tutorial guidance active" else "Waypoint marked  •  Tutorial guidance active"
  elseif wp and pos(actor)then
   local distance=type(waypointData)=="table"and waypointData.RouteDistance or Rules.Distance(actor,wp)
   local bearing=type(waypointData)=="table"and waypointData.Bearing or Rules.Bearing(actor,wp)
   local gate=type(waypointData)=="table"and waypointData.ViaGate==true
   local dist=finite(distance)and string.format("%.0f studs",distance)or "—"
   if self.TinyChart then self.Status.Text=dist.."  •  "..(gate and "Via gate"or "Waypoint")
   else self.Status.Text=string.format("%s  •  %s  •  %s",dist,finite(bearing)and string.format("%03d°",math.floor(bearing+.5)%360)or "—",gate and "Via gate"or "Waypoint")end
  else
   self.Status.Text=if self.Opts.Input=="Gamepad"then "A: Mark water  •  X: Clear"
    elseif self.TinyChart then (if self.Opts.Input=="Touch"then "Tap · Double-tap to clear" else "Mark · Double-click clear")
    elseif self.Opts.Input=="Touch"then "Tap water  •  Double-tap pin to clear"else "Click water  •  Double-click pin to clear"
  end
 end
 if self.CursorMark and self.CursorMark.Visible and self.Cursor then self:_drawCursor()end
end
function View:Destroy()
 if self.Destroyed then return end
 self.Destroyed=true;self.Visible=false
 for _,c in ipairs(self.Connections)do pcall(function()c:Disconnect()end)end;self.Connections={}
 if self.Object then self.Object:Destroy();self.Object=nil end
end
return View
