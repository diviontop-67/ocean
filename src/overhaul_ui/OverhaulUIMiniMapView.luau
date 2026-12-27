--!nonstrict
-- Original compact local navigation instrument. No image asset, CanvasGroup,
-- RenderStepped loop, hidden entity feed, movement or networking.
local R=require(script.Parent.OverhaulUIMiniMapRules)
local T=require(script.Parent.OverhaulUITheme)
local P,C=T.Colors,Color3.fromRGB
local Mini={};Mini.__index=Mini
local color={
 Ink=C(4,12,26),Dial=C(9,29,54),Border=C(38,167,248),
 Freshwater=C(20,75,107),Saltwater=C(21,67,125),
 SunlitShelf=C(23,90,120),Rootmaze=C(23,83,110),DeepGrotto=C(31,49,83),SaltglassReach=C(25,83,137),
 Land=C(167,163,112),LandCore=C(78,140,114),Promenade=C(223,204,150),Harbor=C(194,170,117),Pontoon=C(133,174,184),
 Shore=C(133,210,189),WaterEdge=C(109,181,202),HabitatBoundary=C(95,175,190),Wall=C(166,208,230),Gate=P.Gold,
 Stormfront=C(101,201,255),Whirlpool=C(255,185,73),SiltBloom=C(158,235,115),
 Sonar=C(99,229,242),Creature=C(144,240,241),Research=P.Gold,Event=C(194,158,250),
 Survey=P.Gold,SurveyDone=P.Mint,Home=C(245,231,192),Dock=C(151,237,219)
}
local reliefColor={SunlitShelf=C(57,151,149),Rootmaze=C(58,125,125),DeepGrotto=C(69,91,140),SaltglassReach=C(54,135,179)}
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e12 end
local function set(o,key,value)if o[key]~=value then o[key]=value end end
local function frame(parent,name,z,clr,trans)
 return T.make("Frame",parent,{Name=name,ZIndex=z,BackgroundColor3=clr or color.Ink,BackgroundTransparency=trans or 0,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false})
end
local function circle(o)T.make("UICorner",o,{CornerRadius=UDim.new(.5,0)})end
local function edge(o,clr,width,alpha)T.edge(o,clr,width,alpha or 0)end
local function center(o,u,v)
 set(o,"AnchorPoint",Vector2.new(.5,.5));set(o,"Position",UDim2.fromScale(u,v))
end
local function square(o,n)set(o,"Size",UDim2.fromOffset(n,n))end
local function visible(o,yes)set(o,"Visible",yes==true)end
local function point(o,p)
 if p then center(o,p.U,p.V);visible(o,true)else visible(o,false)end
end
local function pool(parent,name,z,count)
 local p={Rows={},Count=0}
 for i=1,count do
  local f=frame(parent,name.."_"..i,z,color.Ink);f.Visible=false
  p.Rows[i]=f
 end
 return p
end
local function endPool(p,n)
 for i=n+1,p.Count do visible(p.Rows[i],false)end
 p.Count=n
end
local function clear(p)if p then endPool(p,0)end end
local function line(o,s,thickness,clr,alpha)
 local dx,dy=s.U2-s.U1,s.V2-s.V1
 center(o,(s.U1+s.U2)*.5,(s.V1+s.V2)*.5)
 set(o,"Size",UDim2.new(math.sqrt(dx*dx+dy*dy),0,0,thickness))
 set(o,"Rotation",math.deg(math.atan2(dy,dx)));set(o,"BackgroundColor3",clr);set(o,"BackgroundTransparency",alpha or 0)
 visible(o,true)
end
local function lines(p,rows,style)
 local n=math.min(#rows,#p.Rows)
 for i=1,n do local w,clr,a=style(rows[i]);line(p.Rows[i],rows[i],w,clr,a)end
 endPool(p,n)
end
local function marker(parent,name,z,clr,size,shape)
 local shell=frame(parent,name,z,color.Ink,1);square(shell,size);shell.Visible=false
 if shape=="Diamond"then
  local d=frame(shell,"Diamond",z+1,clr);center(d,.5,.5);d.Size=UDim2.fromScale(.70,.70);d.Rotation=45;edge(d,color.Ink,1.5)
 elseif shape=="Cross"then
  local disc=frame(shell,"Disc",z,color.Ink,.10);disc.Size=UDim2.fromScale(1,1);circle(disc);edge(disc,clr,1,.1)
  local a=frame(disc,"CrossHorizontal",z+1,clr);a.AnchorPoint=Vector2.new(.5,.5);a.Position=UDim2.fromScale(.5,.5);a.Size=UDim2.fromScale(.60,.18)
  local b=frame(disc,"CrossVertical",z+1,clr);b.AnchorPoint=Vector2.new(.5,.5);b.Position=UDim2.fromScale(.5,.5);b.Size=UDim2.fromScale(.18,.60)
 elseif shape=="Home"or shape=="Dock"then
  local disc=frame(shell,"Disc",z,color.Ink,.03);disc.Size=UDim2.fromScale(1,1);circle(disc);edge(disc,clr,1,.1)
  -- A deliberately simple 10–12px map glyph, not the full oversized
  -- high-detail HUD pictogram tree. The major shape remains readable.
  if shape=="Home"then
   local roof=frame(disc,"Roof",z+2,clr);center(roof,.5,.39);roof.Size=UDim2.fromScale(.43,.43);roof.Rotation=45
   local walls=frame(disc,"Walls",z+3,clr);walls.Position=UDim2.fromScale(.27,.45);walls.Size=UDim2.fromScale(.46,.34)
   local door=frame(walls,"Door",z+4,color.Ink);door.Position=UDim2.fromScale(.38,.40);door.Size=UDim2.fromScale(.24,.60)
  else
   local stem=frame(disc,"AnchorStem",z+2,clr);center(stem,.5,.40);stem.Size=UDim2.fromScale(.13,.49)
   local cross=frame(disc,"AnchorCrossbar",z+3,clr);center(cross,.5,.29);cross.Size=UDim2.fromScale(.41,.12)
   local left=frame(disc,"AnchorLeft",z+2,clr);center(left,.36,.62);left.Size=UDim2.fromScale(.13,.34);left.Rotation=-45
   local right=frame(disc,"AnchorRight",z+2,clr);center(right,.64,.62);right.Size=UDim2.fromScale(.13,.34);right.Rotation=45
  end
 else
  local d=frame(shell,"Dot",z+1,clr);center(d,.5,.5);d.Size=UDim2.fromScale(.72,.72);circle(d);edge(d,color.Ink,1)
 end
 return shell
end
local function arrow(parent,name,z,clr,size,withHalo)
 local root=frame(parent,name,z,color.Ink,1);root.Visible=false;square(root,size)
 if withHalo then
  local disc=frame(root,"Halo",z,color.Ink,.13);disc.Size=UDim2.fromScale(1,1);circle(disc);edge(disc,P.Cyan,1,.20)
 end
 local head=frame(root,"Heading",z+1,color.Ink,1);head.Size=UDim2.fromScale(1,1)
 local left=frame(head,"Left",z+2,clr);center(left,.365,.36);left.Size=UDim2.fromScale(.17,.55);left.Rotation=38;T.round(left,1)
 local right=frame(head,"Right",z+2,clr);center(right,.635,.36);right.Size=UDim2.fromScale(.17,.55);right.Rotation=-38;T.round(right,1)
 if withHalo then local stem=frame(head,"Stem",z+1,P.Cyan);center(stem,.5,.64);stem.Size=UDim2.fromScale(.15,.39);T.round(stem,1)end
 return root,head
end
local function connect(self,signal,fn)
 if signal then self.Connections[#self.Connections+1]=signal:Connect(fn)end
end
function Mini.new(parent,opts)
 opts=opts or {}
 local self=setmetatable({Opts=opts,Visible=true,Destroyed=false,HasState=false,Connections={},LastCenter=nil,LastRect=nil},Mini)
 local z=opts.ZIndex or (parent.ZIndex or 4)+1
 self.Object=frame(parent,"MapMini",z,color.Ink,.03*T.transparency());self.Object:SetAttribute("HUDTransparency",.03)
 self.Object.Size=UDim2.fromOffset(112,112);self.Object.Visible=false;circle(self.Object);edge(self.Object,color.Ink,3.4)
 local rim=frame(self.Object,"MarineDialRim",z+1,color.Dial,0)
 rim.Position=UDim2.fromOffset(3,3);rim.Size=UDim2.new(1,-6,1,-6);circle(rim);edge(rim,color.Border,2.2,.04)
 local content=frame(rim,"LocalChart",z+2,color.Dial,0)
 content.Position=UDim2.fromOffset(2,2);content.Size=UDim2.new(1,-4,1,-4);content.ClipsDescendants=true;circle(content)
 self.Content=content;self.ContentDiameter=102
 -- Pools are created once and reused. No instance creation/deletion as the
 -- player moves, sonar returns, a new waypoint is selected or an event ends.
 self.Spans=pool(content,"LocalBand",z+3,R.MaxSpans)
 self.Relief=pool(content,"HabitatRelief",z+4,R.MaxRelief)
 for _,o in ipairs(self.Relief.Rows)do
  circle(o);o.BackgroundTransparency=.31
  local inner=frame(o,"ContourHighlight",z+5,color.Freshwater,.44);inner.Position=UDim2.fromScale(.13,.14);inner.Size=UDim2.fromScale(.66,.68);circle(inner)
 end
 self.Coast=pool(content,"Coast",z+5,R.MaxCoast)
 self.EventLines=pool(content,"EventBoundary",z+6,R.MaxEvent)
 self.Pulse=pool(content,"SonarSweep",z+7,R.MaxPulse)
 self.RouteBack=pool(content,"RouteOutline",z+8,R.MaxRouteLines)
 self.RouteLines=pool(content,"RouteLeg",z+9,R.MaxRouteLines)
 self.Markers={
  Home=marker(content,"Home",z+9,color.Home,12,"Home"),
  Harbor=marker(content,"Harbor",z+9,color.Dock,12,"Dock"),
  Gate=marker(content,"Gate",z+9,P.Gold,10,"Diamond"),
  SaltwaterSurvey=marker(content,"SaltwaterSurvey",z+9,P.Gold,11,"Cross"),
  DeepGrottoSurvey=marker(content,"DeepGrottoSurvey",z+9,P.Gold,11,"Cross"),
 }
 for _,o in pairs(self.Markers)do o:SetAttribute("TT_PublicMapMarker",true)end
 self.EventMark=marker(content,"AcceptedEvent",z+10,P.Gold,11,"Dot")
 self.WaypointPin=marker(content,"Waypoint",z+11,P.Gold,12,"Diamond")
 self.Edge,self.EdgeHeading=arrow(content,"NextLegBearing",z+11,P.Gold,14,false)
 self.Dots=pool(content,"AnonymousSignal",z+12,R.MaxEchoes)
 for _,o in ipairs(self.Dots.Rows)do circle(o);edge(o,color.Ink,1,.10)end
 self.Own,self.OwnHeading=arrow(content,"You",z+14,P.White,17,true)
 local north=frame(rim,"NorthChip",z+16,color.Ink,.04);center(north,.5,.05);north.Size=UDim2.fromOffset(17,15);T.round(north,5)
 local l=T.label(north,"N",11,{Name="North",Bold=true,Color=P.White,X=Enum.TextXAlignment.Center,Z=z+17});l.TextStrokeTransparency=.02
 self.North=north
 self.Hit=T.make("TextButton",self.Object,{Name="ExpandMap",ZIndex=z+20,Size=UDim2.fromScale(1,1),Position=UDim2.fromScale(0,0),BackgroundTransparency=1,BorderSizePixel=0,Text="",AutoButtonColor=false,Active=false,Selectable=false,Interactable=false})
 circle(self.Hit)
 self.Geo=R.Geography(opts.WorldConfig)
 connect(self,self.Hit.InputBegan,function(input)
  if not self.Visible or not self.HasState or not input then return end
  if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then self.PointerStart=input.Position end
 end)
 connect(self,self.Hit.Activated,function(input)
  if not self.Visible or not self.HasState or self.Destroyed or self.Opening or type(self.Opts.OnExpand)~="function"then return end
  if input and (input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1)then
   local p,start=input.Position,self.PointerStart;self.PointerStart=nil
   if not p then return end
   if start and (Vector2.new(p.X,p.Y)-Vector2.new(start.X,start.Y)).Magnitude>15 then return end
   local size,absolute=self.Hit.AbsoluteSize,self.Hit.AbsolutePosition
   if not size or size.X<44 or size.Y<44 then return end
   -- InputObject.Position already uses same safe-inset coordinates.
   local u,v=(p.X-absolute.X)/size.X,(p.Y-absolute.Y)/size.Y
   if (u-.5)^2+(v-.5)^2>.25 then return end
  end
  self.Opening=true
  local ok,accepted=pcall(self.Opts.OnExpand)
  if not ok or accepted==false then self.Opening=false end
 end)
 return self
end
function Mini:_show()
 local yes=self.Visible and self.HasState and not self.Destroyed
 visible(self.Object,yes)
 -- A native GuiButton is not interactive if ANY GuiObject ancestor is
 -- Interactable=false. Decorations remain inert; only the actual root
 -- and its direct full-dial Hit are enabled for accepted visible nav.
 set(self.Object,"Interactable",yes);set(self.Hit,"Interactable",yes);set(self.Hit,"Active",yes);set(self.Hit,"Selectable",yes)
end
function Mini:SetRect(r)
 if self.Destroyed or not r or not finite(r.X)or not finite(r.Y)or not finite(r.W)or not finite(r.H)then return end
 local d=math.floor(math.min(r.W,r.H)+.5)
 if d<44 then self:SetVisible(false);return end
 local a={X=math.floor(r.X+(r.W-d)*.5+.5),Y=math.floor(r.Y+(r.H-d)*.5+.5),W=d,H=d}
 local old=self.LastRect
 if old and old.X==a.X and old.Y==a.Y and old.W==a.W and old.H==a.H then return end
 self.LastRect=a;T.place(self.Object,a)
 local size=d-10
 if self.ContentDiameter~=size then
  self.ContentDiameter=size;self.LastCenter=nil
 end
 -- Full marker including its outline always fits the conservative disk
 -- inset. Fixed pixel sizes, not independently scaled geometry.
 square(self.Own,if d>=118 then 19 else 17)
 square(self.WaypointPin,if d>=118 then 14 else 12)
end
function Mini:_clearDynamic()
 clear(self.EventLines);clear(self.Pulse);clear(self.RouteBack);clear(self.RouteLines);clear(self.Dots)
 visible(self.EventMark,false);visible(self.WaypointPin,false);visible(self.Edge,false);visible(self.Own,false)
 for _,o in pairs(self.Markers)do visible(o,false)end
 self.LastEventKey=nil
end
function Mini:SetVisible(yes)
 if self.Destroyed then return end
 local was=self.Visible;self.Visible=yes==true
 if not self.Visible then
  self.PointerStart=nil;self.Opening=false
  if was then self:_clearDynamic()end
 end
 self:_show()
end
function Mini:_terrain(centerPos)
 local rows=R.Spans(self.Geo,centerPos,R.Range)
 local base=R.BaseKind(self.Geo,centerPos,R.Range)
 set(self.Content,"BackgroundColor3",color[base]or color.Dial)
 local n=0;local d=self.ContentDiameter
 for _,row in ipairs(rows)do
  if row.Kind==base then continue end
  -- Integer shared edges remove hairline raster gaps between analytically
  -- adjacent bands. The analytic disc already has a >one-pixel rim inset.
  local x0=math.floor(row.X*d+.5);local x1=math.floor((row.X+row.W)*d+.5)
  local y0=math.floor(row.Y*d+.5);local y1=math.floor((row.Y+row.H)*d+.5)
  if x1>x0 and y1>y0 and n<#self.Spans.Rows then
   n+=1;local o=self.Spans.Rows[n]
   set(o,"Position",UDim2.fromOffset(x0,y0));set(o,"Size",UDim2.fromOffset(x1-x0,y1-y0))
   set(o,"BackgroundColor3",color[row.Kind]or color.Dial);visible(o,true)
  end
 end
 endPool(self.Spans,n)
 lines(self.Coast,R.Coast(self.Geo,centerPos,R.Range),function(s)
  return if s.Kind=="Gate"then 2 else 1,color[s.Kind]or color.Shore,.18
 end)
 local relief=R.Relief(self.Geo,centerPos,R.Range)
 n=math.min(#relief,#self.Relief.Rows)
 for i=1,n do
  local row,o=relief[i],self.Relief.Rows[i];local site=row.Site
  point(o,row)
  -- Generalized relief based on actual public scenery reach/orientation;
  -- illustrative terrain only, not a claimed obstacle, depth contour or signal.
  local width=math.clamp(math.floor((site.Radius+9)*self.ContentDiameter/R.Range+.5),5,15)
  local elongated=site.Kind=="Arch"or site.Kind=="Log"or site.Kind=="Root"
  set(o,"Size",UDim2.fromOffset(width,if elongated then math.max(4,math.floor(width*.60+.5))else math.max(4,math.floor(width*.80+.5))))
  set(o,"Rotation",site.Yaw or 0)
  set(o,"BackgroundTransparency",if site.Kind=="Glow"then .22 elseif elongated then .34 else .45)
  local clr=reliefColor[site.ZoneId]or color.Freshwater
  set(o,"BackgroundColor3",clr)
  set(o:FindFirstChild("ContourHighlight"),"BackgroundColor3",clr:Lerp(Color3.new(1,1,1),.14))
 end
 endPool(self.Relief,n)
end
local function sameCenter(a,b)return a and b and a.X==b.X and a.Z==b.Z end
function Mini:Update(nav,reduced)
 if self.Destroyed then return end
 if not self.Geo or not R.ValidNavigation(nav)then
  if self.HasState then self:_clearDynamic()end
  self.HasState=false;self.PointerStart=nil;self.Opening=false;self:_show();return
 end
 self.HasState=true;self:_show()
 if not self.Visible then return end
 local centerPos=R.Center(nav.Position)
 if not centerPos then return end
 if not sameCenter(centerPos,self.LastCenter)then self.LastCenter=centerPos;self:_terrain(centerPos)end
 local u,v=R.Project(centerPos,nav.Position,R.Range);point(self.Own,{U=u,V=v})
 local heading=R.Heading(nav)
 visible(self.OwnHeading,heading~=nil);if heading then set(self.OwnHeading,"Rotation",heading)end
 local seen={}
 for _,m in ipairs(R.Markers(self.Geo,nav,centerPos,R.Range))do
  local o=self.Markers[m.Id]
  if o then
   seen[m.Id]=true;point(o,m)
   if m.Kind=="Survey"or m.Kind=="SurveyDone"then
    local disc=o:FindFirstChild("Disc");local clr=color[m.Kind]
    set(disc:FindFirstChild("CrossHorizontal"),"BackgroundColor3",clr);set(disc:FindFirstChild("CrossVertical"),"BackgroundColor3",clr)
   end
  end
 end
 for id,o in pairs(self.Markers)do if not seen[id]then visible(o,false)end end
 local route=R.Route(nav,centerPos,R.Range)
 lines(self.RouteBack,route.Lines,function()return 4,color.Ink,.06 end)
 lines(self.RouteLines,route.Lines,function()return 2,P.Gold,0 end)
 point(self.WaypointPin,route.Pin);point(self.Edge,route.Edge)
 if route.Edge then set(self.EdgeHeading,"Rotation",route.Edge.Heading)end
 local event,box=R.EventDescriptor(self.Geo,nav)
 if event then
  local key=nav.WorldSessionId..":"..event.Id..":"..event.Phase..":"..event.Kind..":"..tostring(event.Center.X)..":"..tostring(event.Center.Z)..":"..tostring(event.Radius)..":"..tostring(centerPos.X)..":"..tostring(centerPos.Z)
  if key~=self.LastEventKey then
   local e=R.EventGeometry(event,box,centerPos,R.Range)
   self.LastEventKey=key
   lines(self.EventLines,e.Lines,function()return 1,color[e.Kind]or P.Gold,e.Phase=="Warning"and .13 or .02 end)
   point(self.EventMark,e.Mark);set(self.EventMark:FindFirstChild("Dot"),"BackgroundColor3",color[e.Kind]or P.Gold)
  end
 else self.LastEventKey=nil;clear(self.EventLines);visible(self.EventMark,false)end
 local sonar=R.Sonar(nav,centerPos,R.Range,reduced==true)
 lines(self.Pulse,sonar.Pulse,function()return 1,color.Sonar,.30 end)
 local n=math.min(#sonar.Dots,#self.Dots.Rows)
 for i=1,n do
  local p,o=sonar.Dots[i],self.Dots.Rows[i]
  point(o,p);square(o,p.Kind=="Creature"and 5 or 6)
  set(o,"BackgroundColor3",color[p.Kind]or color.Sonar)
  set(o,"BackgroundTransparency",1-p.Opacity)
 end
 endPool(self.Dots,n)
end
function Mini:Destroy()
 if self.Destroyed then return end
 self.Destroyed=true;self.Visible=false;self.HasState=false;self.PointerStart=nil;self.Opening=false
 for _,c in ipairs(self.Connections)do c:Disconnect()end
 self.Connections={};if self.Object then self.Object:Destroy()end
end
return Mini
