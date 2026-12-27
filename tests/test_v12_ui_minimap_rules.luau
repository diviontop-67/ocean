--!nonstrict
local R=require("../src/overhaul_ui/OverhaulUIMiniMapRules")
local W=require("../src/overhaul_world/WorldConfig")
local rb=require("@lune/roblox");local V=rb.Vector3
local n=0;local function check(x,msg)n+=1;assert(x,msg or tostring(n))end
local function near(a,b,t)return math.abs(a-b)<(t or 1e-6)end
local geo=R.Geography(W);check(geo and R.Geography(W)==geo,"cached actual static source geometry")
check(#geo.Landmarks==3 and #geo.Lines>100,"public harbor, home, gate, actual coast and boundary only")
for _,site in ipairs(geo.Sites)do
 check(site.Id~="ResearchMarker"and site.Id~="MiremawAnchor","no hidden creature/target geography")
end
local range=R.Range
check(R.BaseKind(geo,V.new(355,-10,150),range)=="Freshwater","entire local disk within actual fresh region")
check(R.BaseKind(geo,V.new(235,-14,-145),range)==nil,"mixed gate rectangle must not falsely paint whole dial")
local center=R.Center(V.new(245.2,-12,96.1))
check(center.X==246 and center.Z==96,"bounded two stud cache center")
local u,v=R.Project(center,V.new(246,-11,96),range);check(near(u,.5)and near(v,.5))
u,v=R.Project(center,V.new(246+range,30,96),range);check(near(u,1)and near(v,.5))
check(not R.InDisc(0,0)and R.InDisc(.5,.5)and not R.InDisc(0,.5),"disk, not rectangular clip")
-- Exhaustive circle intersections: every produced endpoint is genuinely
-- inside the padded disk, and segments outside a common half plane are absent.
for a=0,35 do for i=1,14 do
 local ray=math.rad(a*10);local x,z=math.cos(ray),math.sin(ray)
 local A=V.new(center.X+x*(i-7)*60,0,center.Z+z*(i-7)*60)
 local B=V.new(center.X-x*340,0,center.Z-z*340)
 local seg=R.ClipSegment(center,A,B,range)
 if seg then check(R.InDisc(seg.U1,seg.V1)and R.InDisc(seg.U2,seg.V2),"all route endpoints safely in disk")end
end end
local chord=R.ClipSegment(center,V.new(-1000,0,center.Z),V.new(1000,0,center.Z),range)
check(chord and chord.U1>.025 and chord.U2<.975 and near(chord.V1,.5),"crossing segment analytically clipped")
check(not R.ClipSegment(center,V.new(0,0,1000),V.new(1000,0,1000),range),"outside segment no paint")
local tangent=R.ClipSegment(center,V.new(center.X-1000,0,center.Z+range*2*R.Disc),V.new(center.X+1000,0,center.Z+range*2*R.Disc),range)
check(tangent==nil,"outward tangent does not create edge leak")
local edge=R.Edge(center,V.new(center.X+500,0,center.Z),range,.08)
check(edge and edge.Heading==90 and near(edge.V,.5)and R.InDisc(edge.U,edge.V,.08),"true offscreen bearing only")
local maxSpans=0;local tested=0
-- Full finite original world, including perimeter/shore and both salinities.
for x=-580,580,40 do for z=-365,580,40 do
 local c=R.Center(V.new(x,-10,z));local spans=R.Spans(geo,c,range)
 maxSpans=math.max(maxSpans,#spans);tested+=1
 check(#spans<=R.MaxSpans,"fixed pooled span budget")
 for _,s in ipairs(spans)do
  check(s.W>0 and s.H>0 and R.InDisc(s.X,s.Y)and R.InDisc(s.X+s.W,s.Y)and R.InDisc(s.X,s.Y+s.H)and R.InDisc(s.X+s.W,s.Y+s.H),"all span corners inside actual disk")
  local worldX=c.X+(s.X+s.W*.5-.5)*range*2
  local worldZ=c.Z+(s.Y+s.H*.5-.5)*range*2
  if s.Kind=="Freshwater"or s.Kind=="Saltwater"then
   local reg=W.RegionFootprintAt(V.new(worldX,0,worldZ));check(reg and reg.WaterType==s.Kind,"exact actual water-region colour")
  elseif s.Kind=="Land"or s.Kind=="LandCore"then
   check(require("../src/overhaul_ui/OverhaulUIMapRules").IsLand(W,V.new(worldX,0,worldZ)),"actual shoreline fill")
  elseif W.ZoneAt and (s.Kind=="SunlitShelf"or s.Kind=="Rootmaze"or s.Kind=="DeepGrotto"or s.Kind=="SaltglassReach")then
   local zone=W.ZoneFootprintAt(worldX,worldZ)
   check(zone and zone.Id==s.Kind,"truthful actual habitat footprint")
  end
 end
 local coast=R.Coast(geo,c,range);check(#coast<=R.MaxCoast,"bounded true coast and arc pool");for _,l in ipairs(coast)do check(R.InDisc(l.U1,l.V1)and R.InDisc(l.U2,l.V2),"real coastline/wall clipped")end
 check(#R.Relief(geo,c,range)<=R.MaxRelief,"bounded authentic relief")
end end
check(maxSpans>20,"actual detailed local terrain bands not a blank chart")
for _,p in ipairs({V.new(0,-14,230),V.new(-200,-14,80),V.new(200,-14,80),V.new(0,-35,340),V.new(-330,-35,100),V.new(0,-83,500),V.new(235,-14,-145),V.new(285,-24,-260)})do
 check(#R.Spans(geo,R.Center(p),range)>0,"actual water never blank in pooled minimap")
end
check(R.BaseKind(geo,V.new(525,-10,300),range)==nil,"outer curved void not filled by broad region box")
local now=1800000000
local state={WorldSessionId="World",OwnerUserId=67,Generation=2,VehicleId="Sub",ExpeditionId="Trip",FrameId="KRAKEN-04",Phase="Flight",Position=V.new(245,-12,95),LookVector=V.new(1,0,0),Now=now}
center=R.Center(state.Position)
check(R.ValidNavigation(state)and R.Heading(state)==90,"real raw-time current accepted navigation/heading")
local bad=table.clone(state);bad.Phase="Crash";check(not R.ValidNavigation(bad))
state.Waypoint={Position=V.new(400,-12,95),Next=V.new(400,-12,95),Path={V.new(400,-12,95)},Pending=false}
local route=R.Route(state,center,range)
check(route.Edge and route.Pin==nil and #route.Lines==1,"actual accepted route, offscreen next-leg arrow")
state.Waypoint.Suspended=true;route=R.Route(state,center,range);check(not route.Edge and #route.Lines==0,"tutorial supersedes local route")
state.Waypoint={Position=V.new(300,-12,90),Next=V.new(300,-12,90),Path={V.new(300,-12,90)}}
route=R.Route(state,center,range);check(route.Pin and #route.Lines==1,"local actual yellow pin and path")
state.Waypoint.Pending=true;route=R.Route(state,center,range);check(route.Pin and #route.Lines==0,"pending route never directional")
state.SurveySites={{Id="DeepGrottoSurvey",Position=W.DeepSurveyPoint,Available=true},{Id="SaltwaterSurvey",Position=W.MiremawAnchor,Available=true}}
for _,p in ipairs(R.Markers(geo,state,center,range))do check(p.Id~="SaltwaterSurvey","wrong coordinate cannot appear")end
state.WorldEvent={WorldSessionId="World",EventId="event",Kind="Stormfront",Phase="Warning",Center=V.new(314,-16,116),Radius=88,WarningAt=now-3,StartsAt=now+10,EndsAt=now+80,RegionId="StormglassBasin",WaterType="Freshwater"}
local event=R.Event(geo,state,center,range)
check(event and event.Phase=="Warning"and #event.Lines>0 and #event.Lines<=R.MaxEvent,"exact accepted event radius")
for _,l in ipairs(event.Lines)do check(R.InDisc(l.U1,l.V1)and R.InDisc(l.U2,l.V2),"event outline in local disk")end
state.WorldEvent.WorldSessionId="Old";check(not R.Event(geo,state,center,range),"stale world refuses event")
state.WorldEvent.WorldSessionId="World";state.WorldEvent.Phase="Ended";check(not R.Event(geo,state,center,range),"expired event no marker")
local at=now-1;local origin=V.new(245,-12,95)
local scan={At=at,Origin=origin,Range=120,EndsAt=at+6,Trip="Trip",VehicleId="Sub",Generation=2,Owner=67,WorldSessionId="World",Rows={}}
local function echo(kind,p)
 local dist=(p-origin).Magnitude
 return {Position=p,SignalKind=kind,ReturnAt=at+.95*dist/120,ExpiresAt=at+6}
end
for i=1,3 do scan.Rows[i]=echo("Research",origin+V.new(8*i,0,0))end
for i=1,5 do scan.Rows[#scan.Rows+1]=echo("Creature",origin+V.new(0,0,8*i))end
scan.Rows[9]=echo("Creature",origin+V.new(0,0,56))
state.Sonar=scan
local radar=R.Sonar(state,center,range,false);check(#radar.Dots==7,"same max8 input and max2 actual specials, no invented dots")
local before=table.clone(state);before.Now=at+.01;radar=R.Sonar(before,center,range,false);check(#radar.Dots==0 and #radar.Pulse>0,"pulse before actual returns")
check(#R.Sonar(before,center,range,true).Pulse==0,"comfort suppresses pulse motion not accepted dots")
local expired=table.clone(state);expired.Now=at+6;check(#R.Sonar(expired,center,range,false).Dots==0,"exact expiry")
for _,pair in ipairs({{"Trip","OldTrip"},{"VehicleId","Other"},{"Generation",3},{"Owner",5},{"WorldSessionId","OtherWorld"}})do
 local row=table.clone(scan);row[pair[1]]=pair[2];state.Sonar=row
 check(#R.Sonar(state,center,range,false).Dots==0,"wrong identity fails closed")
end
local malformed=table.clone(scan);malformed.Rows={table.clone(scan.Rows[1]),table.clone(scan.Rows[4])}
malformed.Rows[1].SpeciesId="MIREMAW";malformed.Rows[2].ReturnAt-=1
state.Sonar=malformed;check(#R.Sonar(state,center,range,false).Dots==0,"raw species and fabricated return time rejected")
print("V12 actual local minimap geometry/accepted radar: "..n.." checks, "..tested.." source map centers; maximum "..maxSpans.." span slots")
