--!nonstrict
-- Local north-up chart projection only. No movement, discovery, creature,
-- reward, or capture authority. All geography is the currently authored map.
local Chart=if script then require(script.Parent.OverhaulUIMapRules)else require("./OverhaulUIMapRules")
local M={}
M.Range=150 -- stable across all devices/scans; max accepted sonar range
M.Disc=.474
M.BandCount=20
M.MaxSpans=112 -- fixed native pool for actual annular terrain
M.MaxCoast=35
M.MaxRouteLines=4
M.MaxEvent=24
M.MaxPulse=16
M.MaxRelief=12
M.MaxLandmarks=5
M.MaxEchoes=8
local cache=setmetatable({}, {__mode="k"})
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e12 end
local function key(v)return type(v)=="string"and #v>0 and #v<=192 end
local function pos(v)
 local ok,x,y,z=pcall(function()return v.X,v.Y,v.Z end)
 if ok and finite(x)and finite(y)and finite(z)then return x,y,z end
 return nil
end
local function point(x,z,y)return {X=x,Y=y or 0,Z=z}end
local function rect(id,x0,x1,z0,z1,priority,kind)
 return {Id=id,MinX=x0,MaxX=x1,MinZ=z0,MaxZ=z1,Priority=priority,Kind=kind}
end
function M.Geography(config)
 if type(config)~="table"then return nil end
 if cache[config]and cache[config].SourceVersion==config.Version then return cache[config]end
 local source=Chart.Geography(config,true)
 if not source then return nil end
 local out={Config=config,SourceVersion=config.Version,Bounds=source.Bounds,Regions={},Rects={},Polygons={},Sites={},Landmarks=source.Landmarks,Lines={}}
 for _,r in ipairs(source.Regions)do
  out.Regions[r.Id]=rect(r.Id,r.MinX,r.MaxX,r.MinZ,r.MaxZ,1,r.WaterType)
 end
 -- Region/zone broad boxes are NOT paint. Canonical footprint intervals
 -- are sampled for each true local-disc strip below.
 out.Cuts={}
 local function cut(n)if finite(n)then out.Cuts[#out.Cuts+1]=n end end
 for _,r in ipairs(source.Regions)do cut(r.MinZ);cut(r.MaxZ)end
 for _,zone in ipairs(config.Zones or {})do cut(zone.MinZ);cut(zone.MaxZ);cut(zone.InnerRadius);cut(zone.OuterRadius)end
 cut(0)
 -- Outer coastline and inner terrestrial shade derive from the same true
 -- authored shoreline used by the full chart; not guessed land/reefs.
 local shore=Chart.Shore(config,64)
 local function polygon(points,kind,priority)
  local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
  for _,p in ipairs(points)do minX=math.min(minX,p.X);maxX=math.max(maxX,p.X);minZ=math.min(minZ,p.Z);maxZ=math.max(maxZ,p.Z)end
  return {Points=points,Kind=kind,Priority=priority,MinX=minX,MaxX=maxX,MinZ=minZ,MaxZ=maxZ}
 end
 out.Polygons={polygon(shore,"Land",3),polygon(Chart.Shore(config,64,.94),"LandCore",4)}
 local land=config.IslandCollisionFootprint
 if land then out.Rects[#out.Rects+1]=rect("IslandCollision",land.MinX,land.MaxX,land.MinZ,land.MaxZ,3,"Land")end
 for _,s in ipairs(source.Infrastructure or {})do
  local b=source.Bounds
  local x=b.MinX+s.X*b.W;local z=b.MinZ+s.Y*b.H
  local kind=if s.Id=="Promenade"then "Promenade"elseif s.Id:find("Pontoon",1,true)then "Pontoon"else "Harbor"
  out.Rects[#out.Rects+1]=rect(s.Id,x,x+s.W*b.W,z,z+s.H*b.H,5,kind)
 end
 -- Small coastline ink strokes use real shoreline vertices, generalized
 -- in pairs for this tiny display. The fill itself uses all 64 edges.
 for i=1,#shore,2 do
  out.Lines[#out.Lines+1]={A=shore[i],B=shore[(i+1)%#shore+1],Kind="Shore"}
 end
 for _,edge in ipairs(source.BoundaryLines or {})do out.Lines[#out.Lines+1]=edge end
 for _,zone in ipairs(source.Atlas or {})do
  for _,site in ipairs(zone.Sites or {})do
   out.Sites[#out.Sites+1]={Id=site.Id,Position=site.Position,ZoneId=zone.Id,Kind=site.Kind,Radius=site.Radius,Yaw=site.Yaw}
  end
 end
 cache[config]=out;return out
end
-- A two-stud quantized chart origin eliminates subpixel redraw churn. The
-- actual player and all signals project against that same origin.
function M.Center(position)
 local x,_,z=pos(position)
 if not x then return nil end
 return point(math.floor(x/2+.5)*2,math.floor(z/2+.5)*2)
end
function M.ValidNavigation(state)
 return type(state)=="table" and key(state.WorldSessionId) and key(state.VehicleId) and key(state.FrameId)
  and finite(state.Generation)and state.Generation>=1 and state.Generation%1==0
  and (state.Phase=="Flight"or state.Phase=="Capture"or state.Phase=="Docked")
  and (state.Phase=="Docked"or key(state.ExpeditionId))
  and finite(state.Now)and pos(state.Position)~=nil
end
function M.Project(center,position,range)
 local x,_,z=pos(position);local cx,_,cz=pos(center)
 if not x or not cx then return nil end
 range=range or M.Range
 if not finite(range)or range<=0 then return nil end
 return .5+(x-cx)/(range*2),.5+(z-cz)/(range*2)
end
function M.InDisc(u,v,margin)
 local r=M.Disc-(margin or 0)
 return finite(u)and finite(v)and r>=0 and (u-.5)^2+(v-.5)^2<=r*r+1e-9
end
function M.Edge(center,target,range,margin)
 local u,v=M.Project(center,target,range)
 if not u or M.InDisc(u,v,margin)then return nil end
 local x,y=u-.5,v-.5;local len=math.sqrt(x*x+y*y)
 if len<=1e-8 then return nil end
 local r=M.Disc-(margin or 0)
 if r<=0 then return nil end
 return {U=.5+x/len*r,V=.5+y/len*r,Heading=(math.deg(math.atan2(x,-y))+360)%360}
end
-- Liang-Barsky region clipping before the exact disk segment intersection.
-- It never draws a storm/event arc across uncharted water at a boundary.
local function clipRect(a,b,box)
 if not box then return a,b end
 local x,_,z=pos(a);local x2,_,z2=pos(b)
 if not x or not x2 then return nil end
 local dx,dz=x2-x,z2-z;local start,finish=0,1
 for _,v in ipairs({{-dx,x-box.MinX},{dx,box.MaxX-x},{-dz,z-box.MinZ},{dz,box.MaxZ-z}})do
  local p,q=v[1],v[2]
  if math.abs(p)<1e-9 then if q<0 then return nil end
  else
   local t=q/p
   if p<0 then start=math.max(start,t)else finish=math.min(finish,t)end
   if start>finish then return nil end
  end
 end
 return point(x+dx*start,z+dz*start),point(x+dx*finish,z+dz*finish)
end
function M.ClipSegment(center,a,b,range,box,margin)
 a,b=clipRect(a,b,box)
 if not a or not b then return nil end
 local au,av=M.Project(center,a,range);local bu,bv=M.Project(center,b,range)
 if not au or not bu then return nil end
 local ax,ay=au-.5,av-.5;local dx,dy=bu-au,bv-av
 local A=dx*dx+dy*dy;local r=M.Disc-(margin or .006)
 if A<1e-10 or r<=0 then return nil end
 local B=2*(ax*dx+ay*dy);local C=ax*ax+ay*ay-r*r
 local discriminant=B*B-4*A*C
 if discriminant<0 then return nil end
 local q=math.sqrt(math.max(0,discriminant))
 local t0=math.max(0,(-B-q)/(2*A));local t1=math.min(1,(-B+q)/(2*A))
 if t1-t0<1e-6 then return nil end
 return {U1=au+dx*t0,V1=av+dy*t0,U2=au+dx*t1,V2=av+dy*t1}
end
local function scan(poly,z)
 local xs={};local n=#poly
 for i=1,n do local a,b=poly[i],poly[i%n+1]
  if (a.Z>z)~=(b.Z>z) then
   xs[#xs+1]=a.X+(b.X-a.X)*(z-a.Z)/(b.Z-a.Z)
  end
 end
 table.sort(xs)
 local intervals={};for i=1,#xs-1,2 do
  if xs[i+1]>xs[i]then intervals[#intervals+1]={xs[i],xs[i+1]}end
 end
 return intervals
end
local function intersect(a,b)
 local r={}
 for _,x in ipairs(a)do for _,y in ipairs(b)do
  local lo,hi=math.max(x[1],y[1]),math.min(x[2],y[2])
  if hi-lo>1e-5 then r[#r+1]={lo,hi}end
 end end
 return r
end
-- Fill a band only inside the source polygon over its complete vertical
-- extent. Include every vertex break; no rectangular land leaks over sea.
local function bandPolygon(poly,z0,z1)
 local eps=math.min(.0001,(z1-z0)*.20)
 local samples={z0+eps,z1-eps}
 for _,p in ipairs(poly)do
  if p.Z>z0+eps and p.Z<z1-eps then
   samples[#samples+1]=p.Z-eps;samples[#samples+1]=p.Z+eps
  end
 end
 local spans=scan(poly,samples[1])
 for i=2,#samples do
  if #spans==0 then break end
  spans=intersect(spans,scan(poly,samples[i]))
 end
 return spans
end
-- Band intersections depend on exact world Z endpoints, not dial X.
-- Reuse bounded numeric rows when the quantized center moves east/west.
-- Authored version and geography identity own the cache. Unversioned or
-- manually assembled geography stays uncached; never cache live markers.
local bandMemo=setmetatable({},{__mode="k"})
local MEMO_CAP=96
local function bandInputs(geo,z0,z1)
 if cache[geo.Config]~=geo or not finite(geo.SourceVersion)or geo.SourceVersion~=geo.Config.Version then
  return {Footprints=geo.Config.FootprintIntervals(z0,z1),Polygons={}}
 end
 local memo=bandMemo[geo]
 if not memo then memo={Rows={},FIFO={},Next=1};bandMemo[geo]=memo end
 local row=memo.Rows[z0];local hit=row and row[z1]
 if hit then return hit end
 local slot=memo.Next;local old=memo.FIFO[slot]
 if old then
  local prior=memo.Rows[old.Z0];prior[old.Z1]=nil
  if next(prior)==nil then memo.Rows[old.Z0]=nil end
 end
 local data={Footprints=geo.Config.FootprintIntervals(z0,z1),Polygons={}}
 row=memo.Rows[z0];if not row then row={};memo.Rows[z0]=row end
 row[z1]=data;memo.FIFO[slot]={Z0=z0,Z1=z1};memo.Next=slot%MEMO_CAP+1
 return data
end
-- If the entire display disk is inside one real water rectangle, the
-- circular native dial can use that region color directly. This removes
-- banded round-edge steps and avoids painting redundant water frames.
function M.BaseKind(geo,center,range)
 range=range or M.Range
 if not geo or not pos(center)or not finite(range)or range<=0 then return nil end
 -- A homogeneous base may cover the entire local dial ONLY when the
 -- complete actual disk is certified within this water, not an AABB.
 for id,box in pairs(geo.Regions)do
  if geo.Config.RegionContainsDisk(id,center,range)then return box.Kind end
 end
 return nil
end
function M.Spans(geo,center,range,rows)
 if not geo then return {}end
 local cx,_,cz=pos(center);range=range or M.Range
 if not cx or not finite(range)or range<=0 then return {}end
 rows=math.clamp(math.floor(tonumber(rows)or M.BandCount),8,M.BandCount)
 local r=M.Disc;local zmin,zmax=cz-r*range*2,cz+r*range*2
 local cuts={}
 for i=0,rows do cuts[#cuts+1]=zmin+(zmax-zmin)*i/rows end
 -- Split at actual region/biome/harbor Z boundaries; no midpoint painting
 -- a rectangular band across the real fresh/salt or habitat edge.
 for _,box in ipairs(geo.Rects)do
  if box.MaxX>=cx-range and box.MinX<=cx+range then
   if box.MinZ>zmin and box.MinZ<zmax then cuts[#cuts+1]=box.MinZ end
   if box.MaxZ>zmin and box.MaxZ<zmax then cuts[#cuts+1]=box.MaxZ end
  end
 end
 for _,z in ipairs(geo.Cuts or {})do if z>zmin and z<zmax then cuts[#cuts+1]=z end end
 table.sort(cuts)
 local result={}
 for i=1,#cuts-1 do
  local z0,z1=cuts[i],cuts[i+1];local mid=(z0+z1)*.5
  if z1-z0<.001 then continue end
  local d=math.max(math.abs(z0-cz),math.abs(z1-cz))/(range*2)
  local half=math.sqrt(math.max(0,r*r-d*d))*range*2
  if half<1e-5 then continue end
  local x0,x1=cx-half,cx+half
  local spans,edges={},{}
  local function add(lo,hi,kind,priority)
   lo,hi=math.max(lo,x0),math.min(hi,x1)
   if hi-lo>.001 then
    spans[#spans+1]={MinX=lo,MaxX=hi,Kind=kind,Priority=priority}
    edges[#edges+1]=lo;edges[#edges+1]=hi
   end
  end
  local inputs=bandInputs(geo,z0,z1)
  for _,span in ipairs(inputs.Footprints)do
   local region=geo.Regions[span.RegionId];if region then add(span.MinX,span.MaxX,span.ZoneId or region.Kind,if span.ZoneId then 2 else 1)end
  end
  for _,box in ipairs(geo.Rects)do
   if z0>=box.MinZ and z1<=box.MaxZ then add(box.MinX,box.MaxX,box.Kind,box.Priority)end
  end
  for _,poly in ipairs(geo.Polygons)do
   if poly.MinX<x1 and poly.MaxX>x0 and poly.MinZ<z1 and poly.MaxZ>z0 then
    local intervals=inputs.Polygons[poly]
    if not intervals then intervals=bandPolygon(poly.Points,z0,z1);inputs.Polygons[poly]=intervals end
    for _,interval in ipairs(intervals)do add(interval[1],interval[2],poly.Kind,poly.Priority)end
   end
  end
  table.sort(edges)
  local prior=nil
  for j=1,#edges-1 do
   local a,b=edges[j],edges[j+1]
   if b-a<=.001 then continue end
   local x=(a+b)*.5;local best=nil
   for _,s in ipairs(spans)do
    if x>=s.MinX and x<=s.MaxX and (not best or s.Priority>=best.Priority)then best=s end
   end
   if best then
    local u=.5+(a-cx)/(2*range);local w=(b-a)/(2*range)
    if prior and prior.Kind==best.Kind and math.abs(prior.X+prior.W-u)<1e-6 then prior.W+=w
    else
     prior={X=u,Y=.5+(z0-cz)/(2*range),W=w,H=(z1-z0)/(2*range),Kind=best.Kind}
     result[#result+1]=prior
    end
   else prior=nil end
  end
 end
 -- Existing finite geography fits the pool by construction/test. In the
 -- event a future map exceeds it, degrade detail density instead of allocating
 -- additional GUI on the frame path or truncating a partial geography.
 if #result>M.MaxSpans and rows>12 then return M.Spans(geo,center,range,12)end
 if #result>M.MaxSpans and rows>8 then return M.Spans(geo,center,range,8)end
 if #result>M.MaxSpans then return {}end
 return result
end
function M.Coast(geo,center,range)
 local out={}
 for _,row in ipairs(geo and geo.Lines or {})do
  local seg=M.ClipSegment(center,row.A,row.B,range,nil,.008)
  if seg then seg.Kind=row.Kind;out[#out+1]=seg end
 end
 return out
end
local function mapPoint(center,range,p,margin)
 local u,v=M.Project(center,p,range)
 if M.InDisc(u,v,margin)then return {U=u,V=v}end
 return nil
end
function M.Relief(geo,center,range)
 local out={}
 for _,s in ipairs(geo and geo.Sites or {})do
  local p=mapPoint(center,range,s.Position,.105)
  if p then p.Site=s;p.D=(p.U-.5)^2+(p.V-.5)^2;out[#out+1]=p end
 end
 table.sort(out,function(a,b)return a.D<b.D or a.D==b.D and a.Site.Id<b.Site.Id end)
 while #out>M.MaxRelief do table.remove(out)end
 return out
end
function M.Markers(geo,state,center,range)
 local out={}
 local function add(id,p,kind)
  local mark=mapPoint(center,range,p,.075)
  if mark then mark.Id=id;mark.Kind=kind;out[#out+1]=mark end
 end
 for _,r in ipairs(geo and geo.Landmarks or {})do add(r.Id,r.Position,r.Kind)end
 for _,r in ipairs(geo and Chart.Surveys(geo.Config,state.SurveySites)or {})do add(r.Id,r.Position,r.Completed and "SurveyDone"or "Survey")end
 return out
end
local function circleSegments(center,at,radius,range,count,box,kind)
 local x,_,z=pos(at)
 if not x or not finite(radius)or radius<=0 then return {}end
 local out={}
 for i=0,count-1 do
  local a,b=i*math.pi*2/count,(i+1)*math.pi*2/count
  local seg=M.ClipSegment(center,point(x+math.cos(a)*radius,z+math.sin(a)*radius),
   point(x+math.cos(b)*radius,z+math.sin(b)*radius),range,box,.012)
  if seg then seg.Kind=kind;out[#out+1]=seg end
 end
 return out
end
function M.EventDescriptor(geo,state)
 local e=geo and Chart.Event(geo.Config,state)
 if not e or not key(e.Id)then return nil end
 local region=geo.Config.RegionAt(e.Center)
 local box=region and geo.Regions[region.Id]
 if not box then return nil end
 return e,box
end
function M.EventGeometry(e,box,center,range)
 if not e or not box then return nil end
 local mark=mapPoint(center,range,e.Center,.08)
 return {Phase=e.Phase,Kind=e.Kind,Mark=mark,Lines=circleSegments(center,e.Center,e.Radius,range,M.MaxEvent,box,e.Kind)}
end
function M.Event(geo,state,center,range)
 local e,box=M.EventDescriptor(geo,state)
 return M.EventGeometry(e,box,center,range)
end
function M.Route(state,center,range)
 local out={Lines={}}
 local w=state and state.Waypoint
 if type(w)~="table"or not pos(w.Position)then return out end
 out.Pin=mapPoint(center,range,w.Position,.085)
 if state.Phase=="Docked"or w.Pending==true or w.Suspended==true or w.Unavailable==true then return out end
 -- Use only the accepted local navigation owner's path, never invent an
 -- obstacle-free route from map coordinates or steer the vehicle.
 if type(w.Path)=="table"and #w.Path<=Chart.MaxRouteLegs then
  local last=state.Position
  for i=1,math.min(Chart.MaxRouteLegs,#w.Path)do
   local p=w.Path[i]
   if not pos(p)then break end
   local seg=M.ClipSegment(center,last,p,range,nil,.028)
   if seg and #out.Lines<M.MaxRouteLines then out.Lines[#out.Lines+1]=seg end
   last=p
  end
 end
 local nextPoint=w.Next or type(w.Path)=="table"and w.Path[1]
 if not out.Pin and pos(nextPoint)then out.Edge=M.Edge(center,nextPoint,range,.085)end
 return out
end
local function echoDistance(p,o)
 local x,y,z=pos(p);local ox,oy,oz=pos(o)
 if not x or not ox then return nil end
 return math.sqrt((x-ox)^2+(y-oy)^2+(z-oz)^2)
end
function M.Sonar(state,center,range,reduced)
 local out={Dots={},Pulse={}}
 if type(state)~="table"then return out end
 local s=state.Sonar;local now=state.Now
 if state.Phase=="Docked" or type(s)~="table"or not finite(now)
  or s.WorldSessionId~=state.WorldSessionId or s.Trip~=state.ExpeditionId
  or s.VehicleId~=state.VehicleId or s.Generation~=state.Generation
  or not finite(s.Owner)or s.Owner<=0 or s.Owner~=state.OwnerUserId
  or not finite(s.At)or s.At<0 or not finite(s.EndsAt)or math.abs(s.EndsAt-s.At-6)>.025
  or now<s.At-.10 or now>=s.EndsAt or not pos(s.Origin)
  or not finite(s.Range)or s.Range<30 or s.Range>150 then return out end
 if not reduced and now>=s.At and now<s.At+.95 then
  out.Pulse=circleSegments(center,s.Origin,math.max(.5,s.Range*(now-s.At)/.95),range,M.MaxPulse,nil,"Sonar")
 end
 local specials=0;local rows=type(s.Rows)=="table"and s.Rows or {}
 for i=1,math.min(M.MaxEchoes,#rows)do
  local row=rows[i]
  if type(row)~="table"or typeof(row.Position)~="Vector3"or row.Id~=nil or row.SpeciesId~=nil or row.TargetId~=nil
   or not finite(row.ReturnAt)or not finite(row.ExpiresAt)or math.abs(row.ExpiresAt-s.EndsAt)>.025
   or now<row.ReturnAt or now>=row.ExpiresAt then continue end
  local kind=row.SignalKind
  if kind~="Creature"and kind~="Research"and kind~="Event"then continue end
  local distance=echoDistance(row.Position,s.Origin)
  if not distance or distance<=0 or distance>s.Range+.03 or math.abs(row.ReturnAt-(s.At+.95*distance/s.Range))>.02 then continue end
  if kind~="Creature"then if specials>=2 then continue end;specials+=1 end
  local p=mapPoint(center,range,row.Position,.043)
  if p then p.Kind=kind;p.Opacity=math.clamp(row.ExpiresAt-now,0,1);out.Dots[#out.Dots+1]=p end
 end
 return out
end
function M.Heading(state)return finite(state.Heading)and state.Heading%360 or Chart.Heading(state.LookVector or state.Forward)end
return M
