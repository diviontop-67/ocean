--!nonstrict
-- Executes actual production map view + theme with engine-shaped GUI events
-- and explicit absolute geometry; native Studio GUI raster/import not claimed.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox");local serde=require("@lune/serde");local process=require("@lune/process")
local V2,V3,UF,U2,Color=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3
local n=0;local function chk(x,msg)n+=1;assert(x,msg or tostring(n))end
local function signal()
 local s={F={}}
 function s:Connect(f)self.F[#self.F+1]=f;return {Disconnect=function()for i,v in ipairs(s.F)do if v==f then table.remove(s.F,i);break end end end}end
 function s:Fire(...)for _,f in ipairs(table.clone(self.F))do f(...)end end
 return s
end
local isGui={Frame=true,TextLabel=true,TextButton=true}
local sigs={InputBegan=true,InputEnded=true,Activated=true,SelectionGained=true,SelectionLost=true}
local methods,mt={},{}
function methods:IsA(k)return self.ClassName==k or k=="GuiObject"and isGui[self.ClassName]==true or k=="GuiButton"and self.ClassName=="TextButton"end
function methods:GetChildren()return table.clone(self._children)end
function methods:GetDescendants()local out={};local function rec(o)for _,c in ipairs(o._children)do out[#out+1]=c;rec(c)end end;rec(self);return out end
function methods:FindFirstChild(name)for _,c in ipairs(self._children)do if c.Name==name then return c end end end
function methods:FindFirstChildOfClass(name)for _,c in ipairs(self._children)do if c.ClassName==name then return c end end end
function methods:SetAttribute(k,v)self._attrs[k]=v end
function methods:GetAttribute(k)return self._attrs[k]end
function methods:Destroy()for _,c in ipairs(table.clone(self._children))do c:Destroy()end;self.Parent=nil;self._destroyed=true end
local function rect(o)
 if o._fixed then return o._fixed end
 local parent=o.Parent
 if not parent then return {X=0,Y=0,W=0,H=0}end
 local p=rect(parent);local s=o.Size;local t=o.Position;local a=o.AnchorPoint
 local w=p.W*s.X.Scale+s.X.Offset;local h=p.H*s.Y.Scale+s.Y.Offset
 local constraint=o:FindFirstChildOfClass("UIAspectRatioConstraint")
 if constraint and constraint.AspectRatio and w>0 and h>0 then local ratio=constraint.AspectRatio;w=math.min(w,h*ratio);h=w/ratio end
 return {X=p.X+p.W*t.X.Scale+t.X.Offset-w*a.X,Y=p.Y+p.H*t.Y.Scale+t.Y.Offset-h*a.Y,W=w,H=h}
end
mt.__index=function(self,k)
 if methods[k]then return methods[k]end
 if k=="AbsoluteSize"then local r=rect(self);return V2.new(r.W,r.H)end
 if k=="AbsolutePosition"then local r=rect(self);return V2.new(r.X,r.Y)end
 if sigs[k]then self._signals[k]=self._signals[k]or signal();return self._signals[k]end
 return self._props[k]
end
mt.__newindex=function(self,k,v)
 if k=="Parent"then local old=self._props.Parent;if old then for i,o in ipairs(old._children)do if o==self then table.remove(old._children,i);break end end end;if v then v._children[#v._children+1]=self end end
 self._props[k]=v
end
local function instance(k)
 return setmetatable({_children={},_attrs={},_signals={},_props={ClassName=k,Name=k,Visible=true,Active=false,Selectable=false,Size=U2.fromOffset(100,100),Position=U2.new(),AnchorPoint=V2.zero,Rotation=0,BackgroundColor3=Color.new(1,1,1),BackgroundTransparency=0,ZIndex=1}},mt)
end
local Layout=require("../src/overhaul_ui/OverhaulUILayout")
local function actualBody(w,h)
 local l=Layout.modal(w,h,{Left=4,Right=4,Top=36,Bottom=12},"Map",{MapAspect=815/765})
 return {X=0,Y=0,W=l.Body.W,H=l.Body.H}
end
local viewport=instance("Frame");viewport._fixed=actualBody(1366,768)
local mockGui={PreferredTransparency=1,SelectedObject=nil}
function mockGui:GetGuiInset()return V2.new(11,47),V2.new(4,12)end
local services={GuiService=mockGui,Players={LocalPlayer=nil},TweenService={Create=function()return {Play=function()end,Cancel=function()end}end}}
local game={GetService=function(_,k)return assert(services[k],k)end}
local moduleNames={OverhaulUIMapRules="OverhaulUIMapRules",OverhaulUITheme="OverhaulUITheme",OverhaulUIIconArt="OverhaulUIIconArt",OverhaulUIMapView="OverhaulUIMapView"}
local mockInstances={new=instance};local cache={}
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=moduleNames},require=load,game=game,Instance=mockInstances,Enum=rb.Enum,Vector2=V2,Vector3=V3,CFrame=rb.CFrame,Color3=Color,UDim=UF,UDim2=U2,ColorSequence=rb.ColorSequence,NumberSequence=rb.NumberSequence,NumberSequenceKeypoint=rb.NumberSequenceKeypoint}
 local v=luau.load(fs.readFile("src/overhaul_ui/"..k..".luau"),{environment=env})();cache[k]=v;return v
end
local W=luau.load(fs.readFile("src/overhaul_world/WorldConfig.luau"),{environment={Vector3=V3}})()
local Sub=luau.load(fs.readFile("src/submarine/SubmarineConfig.luau"),{environment={Vector3=V3,CFrame=rb.CFrame}})()
-- Simulate the real shared static WorldConfig module without copying or
-- publishing native assets. Ad-hoc preview configs must not share its cache.
cache.WorldConfig=W
services.ReplicatedStorage={FindFirstChild=function(_,key)if key=="OverhaulWorldShared"then return {FindFirstChild=function(_,name)return if name=="WorldConfig"then "WorldConfig"else nil end}end end}
local View=load("OverhaulUIMapView");local M=load("OverhaulUIMapRules");local count,clear,expanded=0,0,0;local selected;local clock=0
local opts={WorldConfig=W,Clock=function()return clock end,OnWaypoint=function(p)count+=1;selected=p;return true end,OnClear=function()clear+=1;return true end,OnExpand=function()expanded+=1 end}
local chart=View.new(viewport,opts)
local initialNodes=#chart.Object:GetDescendants()
chk(initialNodes<=1120,"full chart static bounded UI budget "..tostring(initialNodes))
local clip=assert(chart.RadialClip);chk(clip.ClipsDescendants and clip.BackgroundTransparency==1,"canonical half-disc clip has no fictitious water box")
local expected=chart.Geo.RadialPaint
for i,row in ipairs(expected.Discs)do local disc=assert(clip:FindFirstChild("CanonicalDisc_"..row.Kind));local corner=assert(disc:FindFirstChildOfClass("UICorner"));chk(corner.CornerRadius.Scale==.5 and disc.AnchorPoint==V2.new(.5,.5)and disc.Position.Y.Scale==0 and math.abs(disc.Size.X.Scale-row.Radius*2/expected.Clip.WorldW)<1e-6 and math.abs(disc.Size.Y.Scale-row.Radius*2/expected.Clip.WorldH)<1e-6,"exact mathematical native arc and south clipping")end
local state={Position=V3.new(245,-11,95),LookVector=V3.new(1,0,-1),Frame=Sub.getFrame("KRAKEN-04"),FrameId="KRAKEN-04",Phase="Flight",WorldSessionId="real-session",Now=100,OwnPlotId="Plot02",SurveySites={{Id="SaltwaterSurvey",Position=W.SaltSurveyPoint,Available=true}}}
chart:Update(state)
chk(chart.OwnArrow.Visible and chart.ArrowDirection.Rotation==45,"actual local heading arrow")
chk(chart.SurveyGui.SaltwaterSurvey.Object.Visible and not chart.SurveyGui.DeepGrottoSurvey.Object.Visible,"available survey only")
chk(not chart.AccessCaptions.StormglassBasin.Label.Visible and not chart.AccessCaptions.SaltglassReach.Label.Visible,"dual-certified frame no invented access denial")
local lockState=table.clone(state);lockState.Frame=Sub.getFrame("GUPPY-01");lockState.FrameId="GUPPY-01";chart:Update(lockState)
chk(chart.AccessCaptions.SaltglassReach.Label.Visible and not chart.AccessCaptions.StormglassBasin.Label.Visible,"actual salt certificate label only")
lockState.Frame=Sub.getFrame("MANTA-02");lockState.FrameId="MANTA-02";chart:Update(lockState)
chk(chart.AccessCaptions.StormglassBasin.Label.Visible and not chart.AccessCaptions.SaltglassReach.Label.Visible,"actual fresh certificate label only")
chart:Update(state)
local a=rect(chart.Canvas);chk(math.abs(a.W/a.H-chart.Bounds.W/chart.Bounds.H)<1e-4,"actual aspect constraint and letterbox")
local target=V3.new(280,-10,100);local u,v=M.Project(chart.Bounds,target)
local event={UserInputType=rb.Enum.UserInputType.MouseButton1,Position=V3.new(a.X+a.W*u,a.Y+a.H*v,0)}
chart.Hit.InputBegan:Fire(event);chart.Hit.Activated:Fire(event)
chk(count==1 and math.abs(selected.X-280)<.01 and math.abs(selected.Z-100)<.01,"actual GUI InputObject pointer no redundant nonzero inset")
clock=clock+1;local raw=V3.new(event.Position.X+11,event.Position.Y+47,0);chk(chart:SelectScreenPoint(raw,"RawScreen"),"explicit raw screen conversion once")
chk(count==2 and math.abs(selected.X-280)<.01 and math.abs(selected.Z-100)<.01,"raw screen exact inverse")
local function clickWorld(world)
 local x,y=M.Project(chart.Bounds,world);return chart:SelectUV(x,y)
end
chk(not clickWorld(V3.new(0,0,0))and count==2,"land click no local route callback")
chk(not chart:SelectUV(-.1,.4)and count==2,"outside canvas no callback")
local touch={UserInputType=rb.Enum.UserInputType.Touch,Position=V3.new(a.X+a.W*u,a.Y+a.H*v,0)}
clock=clock+1;chart.Hit.InputBegan:Fire(touch);chart.Hit.Activated:Fire(touch);chk(count==3,"touch tap same exact guarded click")
local drag={UserInputType=rb.Enum.UserInputType.Touch,Position=touch.Position+V3.new(20,20,0)}
chart.Hit.InputBegan:Fire(touch);chart.Hit.Activated:Fire(drag);chk(count==3,"touch drag never places waypoint")
chart.Cursor=nil;chart.Hit.SelectionGained:Fire();chk(chart.CursorMark.Visible and chart:MoveCursor(0,.02),"focusable gamepad cursor")
chk(chart:ConfirmCursor()and count==4,"gamepad cursor guarded confirmation")
-- Actual source callback semantics: click once sets/moves; only a second
-- valid near same pin with bounded timing clears. Distinct, drag, invalid,
-- slow and gamepad confirmations must never be mistaken for double click.
local function mouseClick(ev,t)
 clock=t;chart.Hit.InputBegan:Fire(ev);chart.Hit.Activated:Fire(ev)
end
local function tap(ev,t)
 clock=t;chart.Hit.InputBegan:Fire(ev);chart.Hit.Activated:Fire(ev)
end
mouseClick(event,5);chk(count==5 and clear==0,"first click sets only")
mouseClick(event,5.20);chk(count==5 and clear==1,"second valid near click clears, not set twice")
mouseClick(event,6);local target2=V3.new(300,-12,125);local u2,v2=M.Project(chart.Bounds,target2)
local other={UserInputType=rb.Enum.UserInputType.MouseButton1,Position=V3.new(a.X+a.W*u2,a.Y+a.H*v2,0)}
mouseClick(other,6.2);chk(count==7 and clear==1,"different point in double window moves waypoint")
mouseClick(other,6.35);chk(clear==2 and count==7,"double on new accepted target clears")
tap(touch,7);tap(touch,7.42);chk(clear==3 and count==8,"touch second valid nearby within touch window clears")
tap(touch,8);tap(touch,8.50);chk(clear==3 and count==10,"touch outside timing moves/sets, never clear")
clock=9;chart.Hit.InputBegan:Fire(touch);chart.Hit.Activated:Fire(drag)
tap(touch,9.15);chk(clear==3 and count==11,"drag resets previous gesture")
clock=9.2;chk(not chart:SelectUV(M.Project(chart.Bounds,V3.zero)),"invalid land rejected")
tap(touch,9.3);chk(clear==3 and count==12,"land rejection invalidates double tap")
clock=10;chart:ConfirmCursor();chart:ConfirmCursor();chk(clear==3 and count==14,"gamepad A confirms without double-gesture clear")
chk(chart:ClearWaypoint()and clear==4,"explicit accessible clear, no visible clear control")
local near={UserInputType=rb.Enum.UserInputType.MouseButton1,Position=event.Position+V3.new(8,5,0)}
mouseClick(event,11);mouseClick(near,11.24);chk(clear==5 and count==15,"near pin within actual pixel threshold clears")
mouseClick(event,12);state.ExpeditionId="new-expedition";chart:Update(state);mouseClick(event,12.16)
chk(clear==5 and count==17,"expedition rollover cancels prior double-click gesture")
mouseClick(event,13);state.Waypoint={Position=V3.new(312,-12,140)};chart:Update(state);mouseClick(event,13.2)
chk(clear==5 and count==19,"unrelated accepted waypoint cannot be cleared by stale gesture")
mouseClick(event,14);state.Waypoint={Position=selected};chart:Update(state);state.Waypoint=nil;chart:Update(state);mouseClick(event,14.2)
chk(clear==5 and count==21,"observed external clear cancels old gesture; next click places")
chk(chart.ClearButton==nil and not chart.Object:FindFirstChild("NavigationDetails"),"no bulky visible clear/side panel")
local path={V3.new(235,-14,-136),V3.new(235,-14,-155),V3.new(285,-18,-260)}
state.Waypoint={Position=path[3],Next=path[1],Path=path,ViaGate=true,RouteDistance=430,Bearing=357}
state.WorldEvent={WorldSessionId=state.WorldSessionId,Kind="Stormfront",Phase="Active",EventId="actual-event",RegionId="StormglassBasin",Center=V3.new(314,-16,116),Radius=88,StartsAt=90,EndsAt=165}
state.Now=104;chart:Update(state)
chk(chart.WaypointMark.Visible and chart.Paths[1].Visible and chart.Paths[2].Visible and chart.Paths[3].Visible,"all three accepted actual route stages")
chk(chart.EventGui.StormglassBasin.Circle.Visible and not chart.EventGui.SaltglassReach.Circle.Visible,"actual matching region event only")
chk(chart.Status.Text:find("430 studs",1,true)and chart.Status.Text:find("Via gate",1,true),"actual total and next guidance readout")
chk(chart.Control.AbsoluteSize.Y<=28,"single nonintrusive strip only")
chk(chart:ClearWaypoint()and clear==6,"local clear callback")
state.Waypoint.Pending=true;state.Phase="Docked";state.DockPosition=V3.new(185,-10,-48);state.Now=107;state.Position=V3.new(10,6,30);chart:Update(state)
chk(chart.WaypointMark.Visible and not chart.Paths[1].Visible and chart.Status.Text:find("next launch"),"docked pin not fake route across land")
state.Phase="Flight";state.Waypoint.Pending=false;state.Waypoint.Suspended=true;state.Now=109;chart:Update(state)
chk(chart.WaypointMark.Visible and not chart.Paths[1].Visible and chart.Status.Text:find("Tutorial"),"tutorial suspended route")
state.Waypoint.Unavailable=true;chart:Update(state);chk(chart.WaypointMark.Visible and not chart.Paths[1].Visible and (chart.Status.Text:find("unavailable")or chart.Status.Text:find("clear water")),"temporarily uncertifiable route retains pin without fake route or tutorial claim");state.Waypoint.Unavailable=nil;chart:Update(state)
state.Waypoint.Suspended=false;state.Position=V3.new(245,-11,95);state.Now=110
for i=1,30 do state.Position=V3.new(245+i*.1,-11,95);chart:Update(state);chk(#chart.Object:GetDescendants()==initialNodes,"stable GUI tree no rebuild on motion")end
local function serialValue(v)
 local t=typeof(v);if t=="Color3"then return {v.R,v.G,v.B} elseif t=="UDim"then return {v.Scale,v.Offset} elseif t=="ColorSequence"then local q={};for _,k in ipairs(v.Keypoints)do q[#q+1]={k.Time,{k.Value.R,k.Value.G,k.Value.B}}end;return q end
 if type(v)=="boolean"or type(v)=="string"or type(v)=="number"then return v end
 if t=="EnumItem"then return v.Name end
 return nil
end
local function serial(o)
 local r=rect(o);local out={ClassName=o.ClassName,Name=o.Name,Rect=r,Children={}}
 for _,k in ipairs({"Visible","BackgroundColor3","BackgroundTransparency","ZIndex","Rotation","Text","TextColor3","TextStrokeColor3","TextStrokeTransparency","TextSize","TextWrapped","TextScaled","MinTextSize","MaxTextSize","TextXAlignment","TextYAlignment","Font","Color","Thickness","Transparency","CornerRadius","ClipsDescendants"})do local x=serialValue(o[k]);if x~=nil then out[k]=x end end
 for _,c in ipairs(o:GetChildren())do out.Children[#out.Children+1]=serial(c)end;return out
end
local preview={Desktop=serial(chart.Object)}
local cleanState=table.clone(state);cleanState.WorldEvent=nil;cleanState.Waypoint=nil;chart:Update(cleanState);preview.Clean=serial(chart.Object);chart:Update(state)
viewport._fixed=actualBody(390,844);chart:Update(state)
chk(chart.Control.AbsoluteSize.Y<=28 and chart.Host.AbsoluteSize.Y>=viewport._fixed.H-45,"mobile full map body no sidebar")
local ca=rect(chart.Canvas);chk(math.abs(ca.W/ca.H-chart.Bounds.W/chart.Bounds.H)<1e-5,"small chart aspect no stretch")
chk(chart.ClearButton==nil and chart.Control.AbsoluteSize.Y<=28,"mobile no bulky side controls")
chart:SetRect(viewport._fixed);chart:Update(state)
chk(chart.LayoutRect.W==viewport._fixed.W and chart.Control.AbsoluteSize.Y<=28,"explicit actual modal body layout on resize")
preview.Mobile=serial(chart.Object)
chart:SetRect({X=0,Y=0,W=632,H=312});chart:Update(state);chk(chart.LayoutRect.W==632 and chart.Control.AbsoluteSize.Y<=28,"actual short-landscape632×312 integer native offsets")
chart:SetRect({X=0,Y=0,W=640,H=360});chart:Update(state);chk(chart.Host.AbsoluteSize.Y>300,"640×360 full map area")
chart:SetRect(actualBody(844,390));chart:Update(state);preview.Landscape=serial(chart.Object)
chk(chart.TinyChart and not chart.TinyDetail[1].Visible,"844 landscape hides only fine decorative glyphs")
chart:SetRect(actualBody(720,320));chart:Update(state)
chk(chart.TinyChart and chart.Host.AbsoluteSize.Y>150 and chart.WaypointMark.Visible and chart.OwnArrow.Visible and chart.Status.Text:find("430 studs") and not chart.Status.Text:find("357"),"720x320 compact chart remains navigable and exact")
preview.TinyLandscape=serial(chart.Object)
-- The public Saltglass title and genuine certificate restriction are
-- separate readable rows, including the actual short landscape chart.
-- Regression: they formerly shared a single line at every viewport.
local savedRect=actualBody(720,320)
local function saltLabels(w,h)
 viewport._fixed=actualBody(w,h);chart:SetRect(viewport._fixed)
 local locked=table.clone(state);locked.Frame=Sub.getFrame("GUPPY-01");locked.FrameId="GUPPY-01";locked.Waypoint=nil;locked.WorldEvent=nil;chart:Update(locked)
 local name=chart.ZoneLabels.SaltglassReach.Label
 local restriction=chart.AccessCaptions.SaltglassReach.Label
 local depth=chart.ZoneLabels.SaltglassReach.Depth
 local nameRect,lockRect=rect(name),rect(restriction)
 chk(name.Visible and name.Text:find("SALTGLASS",1,true)~=nil and restriction.Visible,"actual Saltglass title and locked caption")
 chk(nameRect.Y+nameRect.H+1<=lockRect.Y,"separate title and certificate rows at "..w.."x"..h)
 chk(Layout.inside(nameRect,rect(chart.Canvas)) and Layout.inside(lockRect,rect(chart.Canvas)),"both salt labels within chart")
 chk(not depth.Visible or lockRect.Y+lockRect.H+1<=rect(depth).Y,"visible floor depth does not cover restriction")
 chk(restriction.Text=="LOCKED" or restriction.Text=="SALT LOCKED" or restriction.Text=="SALT CERT REQUIRED","readable truthful certificate copy")
 local saltRegion=chart.RegionGui.SaltglassReach.Object
 if chart.SaltOutside then
  local edge=rect(saltRegion).X;local lead=rect(chart.SaltLeader)
  chk(chart.SaltLeader.Visible and nameRect.X+nameRect.W<=edge and lockRect.X+lockRect.W<=edge and lead.X<=edge and lead.X+lead.W>=edge,"narrow actual cove callout in empty north-west with exact edge leader")
 else chk(Layout.inside(lockRect,rect(saltRegion))and not chart.SaltLeader.Visible,"wide certificate caption remains in actual cove")end
 local reef=chart.LandmarkLabels.ReefArch
 local survey=chart.SurveyGui.SaltwaterSurvey
 for _,mark in ipairs({reef.Marker,reef.Text,survey.Object,survey.Text})do
  if mark.Visible and mark.Parent.Visible then
   chk(not Layout.overlap(nameRect,rect(mark)) and not Layout.overlap(lockRect,rect(mark)),"salt labels do not obscure actual public landmarks/surveys "..w.."x"..h.." "..mark.Name.." name="..nameRect.Y.." lock="..lockRect.Y.." mark="..rect(mark).Y.." h="..rect(mark).H)
   chk(not depth.Visible or not Layout.overlap(rect(depth),rect(mark)),"salt depth does not obscure actual public landmarks/surveys")
  end
 end
 local saved=serial(chart.Object)
 locked.Frame=Sub.getFrame("KRAKEN-04");locked.FrameId="KRAKEN-04";chart:Update(locked)
 chk(not restriction.Visible and name.Visible and name.Text:find("SALTGLASS",1,true)~=nil,"dual-certified frame clears only lock caption")
 return saved
end
preview.LockedDesktop=saltLabels(1366,768)
preview.LockedLandscape844=saltLabels(844,390)
preview.LockedLandscape720=saltLabels(720,320)
preview.LockedLandscape640=saltLabels(640,360)
preview.LockedPortrait390=saltLabels(390,844)
-- Tablet / shorter desktop windows sweep near the wide-detail breakpoint.
for h=550,650,10 do saltLabels(1024,h)end
saltLabels(768,1024)
viewport._fixed=savedRect;chart:SetRect(savedRect);chart:Update(state)

local minRect=rect(chart.Canvas);local tinyTarget=V3.new(280,-11,100);local tu,tv=M.Project(chart.Bounds,tinyTarget)
local beforeTiny=count
clock=clock+2;local tinyTouch={UserInputType=rb.Enum.UserInputType.Touch,Position=V3.new(minRect.X+minRect.W*tu,minRect.Y+minRect.H*tv,0)}
chart.Hit.InputBegan:Fire(tinyTouch);chart.Hit.Activated:Fire(tinyTouch)
chk(count==beforeTiny+1 and math.abs(selected.X-280)<.01 and math.abs(selected.Z-100)<.01,"720x320 touch exact inverse projection")

-- Keep a visible gamepad cursor synchronized with an accepted map point
-- even if the input mode changes between DPad focus and pointer selection.
chart.Hit.SelectionGained:Fire();chk(chart:MoveCursor(-1,0)and chart.CursorMark.Visible)
local cursorTarget=V3.new(280,-11,100);local cu,cv=M.Project(chart.Bounds,cursorTarget)
chk(chart:SelectUV(cu,cv,"Gamepad")and chart.CursorMark.Position==U2.fromScale(cu,cv),"visible map cursor redraws immediately on accepted selection")
chart.Hit.SelectionLost:Fire();chk(not chart.CursorMark.Visible)
chk(chart:SelectUV(cu,cv,"Touch")and not chart.CursorMark.Visible,"pointer-only selection does not expose gamepad cursor")

local miniParent=instance("Frame");miniParent._fixed={X=0,Y=0,W=196,H=186}
local mini=View.new(miniParent,{Mode="Mini",WorldConfig=W,OnExpand=opts.OnExpand});mini:Update(state)
chk(mini.Compact and #mini.Object:GetDescendants()<=310 and #mini.Object:GetDescendants()<initialNodes and mini.Control==nil,"compact chart lower draw instance budget "..tostring(#mini.Object:GetDescendants()))
mini.Hit.Activated:Fire(event);chk(expanded==1,"compact expansion not a waypoint")
preview.Mini=serial(mini.Object)
state.Now=166;state.WorldSessionId="new";state.Waypoint=nil;state.SurveySites={};chart:Update(state)
chk(not chart.EventGui.StormglassBasin.Circle.Visible and not chart.SurveyGui.SaltwaterSurvey.Object.Visible and not chart.WaypointMark.Visible,"old session visuals clear")
chart:SetVisible(false);chk(not chart:SelectUV(u,v),"hidden chart not interactive")
local obj=chart.Object;local geo=chart.Geo
chart:Destroy();mini:Destroy();chk(obj.Parent==nil and #chart.Connections==0 and #mini.Connections==0,"owned chart teardown")
local reopened=View.new(viewport,opts);chk(reopened.Geo==geo,"canonical repeated chart open reuses exact geography")
local compact=View.new(miniParent,{Mode="Mini",WorldConfig=W});chk(compact.Geo==mini.Geo and compact.Geo~=geo,"separate reusable compact geography")
local injected=table.clone(W);local previewOnly=View.new(viewport,{WorldConfig=injected})
chk(previewOnly.Geo~=geo,"mutable preview config is not the canonical cache")
local priorVersion=W.Version;W.Version+=1;local revised=View.new(viewport,opts)
chk(revised.Geo~=geo,"authored version change invalidates both cached modes")
W.Version=priorVersion
for _,v in ipairs({reopened,compact,previewOnly,revised})do v:Destroy()end
if process.args[1]then fs.writeFile(process.args[1],serde.encode("json",preview))end
print("V12 actual source map view: "..n.." checks passed; desktop "..initialNodes.." descendants; compact "..#preview.Mini.Children.." root children")
