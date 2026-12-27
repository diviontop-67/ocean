--!nonstrict
-- Executes the actual new local minimap + theme with engine-shaped GUI events
-- and explicit absolute geometry; native Studio GUI raster/import not claimed.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox");local serde=require("@lune/serde");local process=require("@lune/process")
local V2,V3,UF,U2,Color=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3
local writes,created=0,0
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
 writes+=1
 if k=="Parent"then local old=self._props.Parent;if old then for i,o in ipairs(old._children)do if o==self then table.remove(old._children,i);break end end end;if v then v._children[#v._children+1]=self end end
 self._props[k]=v
end
local function instance(k)
 created+=1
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
local moduleNames={OverhaulUIMapRules="OverhaulUIMapRules",OverhaulUITheme="OverhaulUITheme",OverhaulUIIconArt="OverhaulUIIconArt",OverhaulUIMapView="OverhaulUIMapView",OverhaulUIMiniMapRules="OverhaulUIMiniMapRules",OverhaulUIMiniMapView="OverhaulUIMiniMapView"}
local mockInstances={new=instance};local cache={}
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=moduleNames},require=load,game=game,Instance=mockInstances,Enum=rb.Enum,Vector2=V2,Vector3=V3,CFrame=rb.CFrame,Color3=Color,UDim=UF,UDim2=U2,ColorSequence=rb.ColorSequence,NumberSequence=rb.NumberSequence,NumberSequenceKeypoint=rb.NumberSequenceKeypoint}
 local v=luau.load(fs.readFile("src/overhaul_ui/"..k..".luau"),{environment=env})();cache[k]=v;return v
end
local W=luau.load(fs.readFile("src/overhaul_world/WorldConfig.luau"),{environment={Vector3=V3}})()
local Sub=luau.load(fs.readFile("src/submarine/SubmarineConfig.luau"),{environment={Vector3=V3,CFrame=rb.CFrame}})()

local View=load("OverhaulUIMiniMapView");local Rules=load("OverhaulUIMiniMapRules")
local opens=0
local parent=instance("Frame");parent._fixed={X=4,Y=36,W=836,H=342}
local mini=View.new(parent,{WorldConfig=W,OnExpand=function()opens+=1;return true end})
local initial=#mini.Object:GetDescendants();local initialCreated=created
chk(initial<=340 and #mini.Spans.Rows==Rules.MaxSpans,"bounded fixed GUI pool "..tostring(initial))
local function effective(hit)
 if hit.Active~=true or hit.Selectable~=true then return false end
 local o=hit
 while o do if o:IsA("GuiObject")and(o.Interactable==false or o.Visible==false)then return false end;o=o.Parent end
 return true
end
local function activate(input)
 if effective(mini.Hit)then mini.Hit.Activated:Fire(input)end
end
chk(not mini.Object.Visible and not mini.Hit.Active and not effective(mini.Hit)and mini.Object.Interactable==false,"no actual nav, no effective map hit")
local now=1800000000
local state={WorldSessionId="World",OwnerUserId=67,Generation=2,VehicleId="Sub",ExpeditionId="Trip",FrameId="KRAKEN-04",Frame=Sub.getFrame("KRAKEN-04"),Phase="Flight",Position=V3.new(245,-12,95),LookVector=V3.new(1,0,0),Heading=90,Now=now}
mini:SetRect({X=706,Y=12,W=118,H=118});mini:Update(state)
chk(mini.Object.Visible and mini.Hit.Active and mini.Hit.Selectable and mini.Object.Interactable==true and mini.Hit.Interactable==true and effective(mini.Hit),"real native hierarchy eligible local map/expansion")
chk(mini.Own.Visible and mini.OwnHeading.Rotation==90 and mini.Spans.Count>0,"actual local map geometry+heading")
chk(#mini.Object:GetDescendants()==initial and created==initialCreated,"no new GUI nodes after creation")
local after= writes;mini:Update(state)
chk(writes==after,"identical local snapshot no property setter churn")
for _,dims in ipairs({{844,390,123},{720,320,98},{640,360,112}})do
 local w,h,d=table.unpack(dims)
 parent._fixed={X=4,Y=36,W=w-8,H=h-48}
 mini:SetRect({X=w-8-12-d,Y=12,W=d,H=d});mini:Update(state)
 local r=rect(mini.Object);local hit=rect(mini.Hit)
 chk(r.W==d and r.H==d and hit.W>=44 and hit.H>=44,"mobile actual map physical square + full hit surface")
 chk(r.X>=4 and r.X+r.W<=w-4 and r.Y>=36 and r.Y+r.H<=h-12,"within real safe landscape")
end
local r=rect(mini.Hit);local function touch(x,y)
 return{UserInputType=rb.Enum.UserInputType.Touch,Position=V3.new(r.X+r.W*x,r.Y+r.H*y,0)}
end
local corner=touch(.02,.02)
mini.Hit.InputBegan:Fire(corner);activate(corner);chk(opens==0,"square corner outside circle does not expand")
local tap=touch(.5,.5);local drag=touch(.85,.5)
mini.Hit.InputBegan:Fire(tap);activate(drag);chk(opens==0,"touch drag does not expand")
mini.Hit.InputBegan:Fire(tap);activate(tap);activate(tap);chk(opens==1,"one true tap opens chart, repeat latched")
mini:SetVisible(false);activate(tap);chk(opens==1 and not mini.Object.Visible and not mini.Hit.Active and not effective(mini.Hit)and mini.Object.Interactable==false and mini.Hit.Interactable==false,"modal hidden map cannot intercept")
mini:SetVisible(true);mini:Update(state);activate(nil);chk(opens==2,"gamepad selection actual Expand action")
mini:SetVisible(false);mini:SetVisible(true);mini:Update(state)
local wp=V3.new(300,-12,90);state.Waypoint={Position=wp,Next=wp,Path={wp}}
state.WorldEvent={WorldSessionId="World",EventId="event",Kind="Stormfront",Phase="Active",Center=V3.new(314,-16,116),Radius=88,WarningAt=now-30,StartsAt=now-5,EndsAt=now+70,RegionId="StormglassBasin"}
local at=now-1;local origin=state.Position
local function echo(kind,dx,dz)
 local p=origin+V3.new(dx,0,dz);return{Position=p,SignalKind=kind,ReturnAt=at+.95*(p-origin).Magnitude/120,ExpiresAt=at+6}
end
state.Sonar={At=at,Origin=origin,Range=120,EndsAt=at+6,Trip="Trip",VehicleId="Sub",Generation=2,Owner=67,WorldSessionId="World",Rows={echo("Creature",32,32),echo("Creature",-32,-32),echo("Creature",32,-32),echo("Research",0,-48),echo("Event",58,0)}}
mini:Update(state)
chk(mini.WaypointPin.Visible and mini.RouteLines.Count==1 and mini.EventLines.Count>0 and mini.Dots.Count==5,"actual accepted route/event/anonymous radar")
local oldWrites=writes;mini:Update(state)
chk(oldWrites==writes,"stable complete map including accepted event, route and sonar no setters")
state.Waypoint.Position=V3.new(550,-12,95);state.Waypoint.Next=state.Waypoint.Position;state.Waypoint.Path={state.Waypoint.Position}
mini:Update(state);chk(mini.Edge.Visible and not mini.WaypointPin.Visible and mini.RouteLines.Count==1,"true next-leg bearing at rim")
state.Waypoint.Suspended=true;mini:Update(state);chk(not mini.Edge.Visible and mini.RouteLines.Count==0,"tutorial no conflicting arrow")
state.Waypoint={Position=wp,Next=wp,Path={wp}}
state.Now=at+.01;mini:Update(state);chk(mini.Dots.Count==0 and mini.Pulse.Count>0,"unreturned echoes hidden, actual pulse only")
mini:Update(state,true);chk(mini.Pulse.Count==0 and mini.Dots.Count==0,"reduced motion no pulse")
state.Now=now;mini:Update(state);chk(mini.Dots.Count==5,"echo timing resumes real return")
state.Now=at+6;mini:Update(state);chk(mini.Dots.Count==0 and mini.Pulse.Count==0,"expired scan no stale dots")
state.Now=now;state.ExpeditionId="NewTrip";mini:Update(state);chk(mini.Dots.Count==0,"old expedition radar no dots")
state.ExpeditionId="Trip";mini:Update(state);chk(mini.Dots.Count==5)
state.Phase="Crash";mini:Update(state);chk(not mini.Object.Visible and not mini.Hit.Active and mini.Dots.Count==0 and mini.EventLines.Count==0,"invalid state immediately clears actual HUD")
state.Phase="Flight";mini:Update(state);chk(mini.Dots.Count==5 and mini.Object.Visible,"valid current trip restores")
state.Sonar=nil;state.WorldEvent=nil;state.Waypoint=nil
for i=1,40 do state.Position=V3.new(245+3*i,-12,95+2*i);state.Heading=i*7;mini:Update(state)end
chk(#mini.Object:GetDescendants()==initial and created==initialCreated,"stable fixed pool across moving actual source geography")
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

local preview={}
local function snap(name,d,p,heading,event,sonar,waypoint)
 parent._fixed={X=0,Y=0,W=d,H=d}
 mini:SetRect({X=0,Y=0,W=d,H=d});mini:SetVisible(true)
 state.Position=p;state.Heading=heading;state.WorldEvent=event;state.Sonar=sonar;state.Waypoint=waypoint;state.Now=now
 mini:Update(state)
 preview[name]=serial(mini.Object)
end
snap("Shelf_123",123,V3.new(245,-12,95),45,nil,nil,{Position=V3.new(315,-12,127),Next=V3.new(315,-12,127),Path={V3.new(315,-12,127)}})
snap("Harbor_98",98,V3.new(185,-10,36),120,nil,nil,nil)
snap("Gate_112",112,V3.new(235,-14,-132),0,nil,nil,{Position=V3.new(280,-18,-250),Next=V3.new(235,-14,-155),Path={V3.new(235,-14,-155),V3.new(280,-18,-250)},ViaGate=true})
local evt={WorldSessionId="World",EventId="world-whirl",Kind="Whirlpool",Phase="Active",Center=V3.new(346,-27,226),Radius=56,WarningAt=now-25,StartsAt=now-5,EndsAt=now+60,RegionId="StormglassBasin"}
snap("Whirlpool_123",123,V3.new(290,-20,182),110,evt,nil,nil)
local origin=V3.new(245,-12,95);local scan={At=now-1,EndsAt=now+5,Range=120,Origin=origin,WorldSessionId="World",VehicleId="Sub",Trip="Trip",Generation=2,Owner=67,Rows={}}
for i,p in ipairs({origin+V3.new(-48,0,0),origin+V3.new(0,0,-48),origin+V3.new(48,0,0),origin+V3.new(32,0,48),origin+V3.new(-32,0,48)})do scan.Rows[i]={Position=p,SignalKind=i==5 and "Research"or "Creature",ReturnAt=scan.At+.95*(p-origin).Magnitude/scan.Range,ExpiresAt=scan.EndsAt}end
snap("AcceptedRadar_98",98,origin,45,nil,scan,{Position=V3.new(400,-12,100),Next=V3.new(400,-12,100),Path={V3.new(400,-12,100)}})
local object=mini.Object;mini:Destroy();chk(object.Parent==nil and #mini.Connections==0,"all owned map GUI and links retired")
if process.args[1]then fs.writeFile(process.args[1],serde.encode("json",preview))end
print("V12 actual circular local minimap view: "..n.." checks; "..initial.." fixed descendants; unchanged-accepted and all interactive states validated")
