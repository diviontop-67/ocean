--!nonstrict
local M=require("../src/overhaul_ui/OverhaulUIMapRules")
local C=require("../src/overhaul_world/WorldConfig")
local roblox=require("@lune/roblox");local V=roblox.Vector3
local Sub=require("@lune/luau").load(require("@lune/fs").readFile("src/submarine/SubmarineConfig.luau"),{environment={Vector3=V,CFrame=roblox.CFrame}})()
local n=0;local function chk(x,msg)n+=1;assert(x,msg or tostring(n))end
local function near(a,b,e)return math.abs(a-b)<(e or 1e-6)end
local b=M.Bounds(C);chk(b.MinX==-580 and b.MaxX==580 and b.MinZ==-365 and b.MaxZ==580 and b.W==1160 and b.H==945,"actual contiguous chart extent")
for i=0,100 do for j=0,100 do
 local u,v=i/100,j/100;local p=M.Unproject(b,u,v,-12);local x,y=M.Project(b,p)
 chk(near(u,x)and near(v,y)and p.Y==-12,"precise normalized chart inverse")
end end
chk(not M.Unproject(b,-.001,0,0)and not M.Unproject(b,.5,1.001,0)and not M.Unproject(b,0/0,.5,0),"never clamp outside or NaN click")
for _,size in ipairs({{1366,768},{844,390},{390,844},{280,240},{120,90}})do
 local f=M.Fit(b,size[1],size[2]);chk(near(f.W/f.H,b.W/b.H)and f.X>=-.001 and f.Y>=-.001 and f.W<=size[1]+.001 and f.H<=size[2]+.001,"correct aspect fit letterbox")
 local uvx,uvy=.73,.22;local inset={X=11,Y=47};local abs={X=20+f.X,Y=35+f.Y}
 local raw={X=abs.X+uvx*f.W+inset.X,Y=abs.Y+uvy*f.H+inset.Y}
 local u,v=M.PointerUV(raw,abs,{X=f.W,Y=f.H},inset)
 chk(near(u,uvx)and near(v,uvy),"raw pointer inset exactly once")
 local g={X=raw.X-inset.X,Y=raw.Y-inset.Y};u,v=M.PointerUV(g,abs,{X=f.W,Y=f.H})
 chk(near(u,uvx)and near(v,uvy),"InputObject GUI coordinate no second inset")
 chk(not M.PointerUV({X=abs.X-.01,Y=abs.Y},{X=abs.X,Y=abs.Y},{X=f.W,Y=f.H}),"letterbox rejected")
end
for angle=0,359 do
 local r=math.rad(angle);chk(near(M.Heading(V.new(math.sin(r),-.5,-math.cos(r))),angle,2e-5)or angle==0,"true XZ orientation")
end
chk(M.Heading(V.new(0,1,0))==nil,"no invented vertical heading")
local geo=M.Geography(C,false);local mini=M.Geography(C,true)
chk(#geo.Regions==2 and #geo.Zones==4 and #geo.Plots==6 and #geo.Landmarks==7 and #mini.Landmarks==3,"exact actual sparse public geometry")
chk(#geo.Land==24 and #geo.LandCore==24 and #geo.Shore==64 and #mini.Shore==16,"bounded authored shoreline and actual top-ring primitives")
chk(#geo.Infrastructure==7,"exact actual promenade+approach+peninsula+four pontoon footprints")
-- Original contour art uses only known public terrain and actual authored
-- coordinates. No private boss, fish spawn, survey marker or extra zone.
local zones={}
for _,z in ipairs(C.Zones)do zones[z.Id]=z end
local publicSites={}
for _,site in ipairs(C.HabitatSites)do if site.Id~="ResearchMarker" then publicSites[site.Id]=site end end
local atlasCount=0;local contourCount=0
for _,row in ipairs(geo.Atlas)do
 local zone=zones[row.Id];chk(zone and row.FloorY==zone.FloorY,"real authored depth datum")
 for _,site in ipairs(row.Sites)do
  local original=publicSites[site.Id]
  chk(original and original.Position==site.Position and original.ZoneId==row.Id,"atlas site exact authoritative public scene location")
  atlasCount+=1
 end
 for _,layer in ipairs(row.Layers)do
  chk(#layer.Lines<=56,"bounded contour primitive count")
  contourCount+=#layer.Lines
  for _,line in ipairs(layer.Lines)do
   for _,p in ipairs({line.A,line.B})do
    chk(C.ZoneFootprintAt(p)==zone,"terrain contour remains within real habitat extent")
   end
  end
 end
end
chk(#geo.Atlas==4 and atlasCount==59 and contourCount>15 and contourCount<=224,"four real terrain fields; stable bounded detail")
local compactSites=0
for _,row in ipairs(mini.Atlas)do
 chk(#row.Layers==0,"no tiny-map contour geometry")
 for _,site in ipairs(row.Sites)do chk(publicSites[site.Id] and publicSites[site.Id].Position==site.Position,"mini uses exact same real site");compactSites+=1 end
end
chk(compactSites<=atlasCount and compactSites>=30,"mini bounded representative authored terrain")
chk(#geo.Buildings==6 and #geo.Services==2,"exact permanent hall and service footprints")
for _,h in ipairs(geo.Buildings)do
 local p=C.PlotCenters[h.Id];local room=C.Rooms.StarterHall
 chk(h.Size==room.Size and math.abs(h.Position.X-p.Position.X)<.001 and math.abs(h.Position.Z-(p.Position.Z+(p.Yaw==0 and -19 or 19)))<.001,"real permanent StarterHall rotated footprint")
end
chk(geo.Services[1].Position==C.ResearchPoint and geo.Services[2].Position==C.ServicesPoint,"only real island service marker centers")
local fresh=C.Regions.Freshwater;local salt=C.Regions.Saltwater
chk(M.RegionAccess(C,{Frame=Sub.getFrame("GUPPY-01")},fresh)==true and M.RegionAccess(C,{Frame=Sub.getFrame("GUPPY-01")},salt)==false,"actual Guppy salinity certificate only")
chk(M.RegionAccess(C,{Frame=Sub.getFrame("MANTA-02")},fresh)==false and M.RegionAccess(C,{Frame=Sub.getFrame("MANTA-02")},salt)==true,"actual Manta certificate only")
chk(M.RegionAccess(C,{Frame=Sub.getFrame("KRAKEN-04")},fresh)==true and M.RegionAccess(C,{Frame=Sub.getFrame("KRAKEN-04")},salt)==true,"actual Kraken dual salinity")
chk(M.RegionAccess(C,{},fresh)==nil,"no fictional unknown-frame lock")
for _,inner in ipairs(geo.LandCore)do chk(inner.W>0 and inner.H>0,"actual source land core bands")end
for _,p in ipairs(geo.Plots)do chk(M.IsLand(C,p.Position),"all six aquariums on actual island")end
for _,m in ipairs(geo.Landmarks)do
 chk(m.Id~="MiremawAnchor"and m.Id~="GrottoAnchor01"and m.Id~="ResearchMarker","no boss or spawn/survey prop spoiler")
end
for i=0,63 do local p=geo.Shore[i+1];chk(M.IsLand(C,{X=p.X*.95,Y=0,Z=p.Z*.95}),"inside real coast contour")end
chk(not M.IsLand(C,V.new(245,-12,95)),"actual sunlit water")
local surveys=M.Surveys(C,{
 {Id="SaltwaterSurvey",Position=C.SaltSurveyPoint,Available=true},
 {Id="DeepGrottoSurvey",Position=C.DeepSurveyPoint,Available=false,Completed=true},
 {Id="MiremawAnchor",Position=C.MiremawAnchor,Available=true},
 {Id="SaltwaterSurvey",Position=C.SaltSurveyPoint,Available=true},
})
chk(#surveys==2 and surveys[1].Available and surveys[2].Completed,"owner real surveyed objectives only")
chk(#M.Surveys(C,{{Id="SaltwaterSurvey",Position=C.MiremawAnchor,Available=true}})==0,"wrong location not authoritative survey")
chk(#M.Surveys(C,{{Id="DeepGrottoSurvey",Position=C.DeepSurveyPoint,Available=false}})==0,"unavailable survey not revealed")
local function state(id,p,phase)
 return {WorldSessionId="test",FrameId=id,Frame=Sub.getFrame(id),Phase=phase or "Flight",Position=p,DockPosition=p,Now=25}
end
-- Every rendered water strip corresponds to conservative canonical geometry
-- throughout its rectangle, not just its midpoint. Shared analytic void and
-- radial band classification agree with the actual visible fill.
chk(#geo.WaterBands>80 and #geo.WaterBands<600 and #geo.BoundaryLines>100,"bounded native radial footprint and outlines")
local paint=assert(geo.RadialPaint,"valid exact canonical semicircle native plan")
chk(#paint.Discs==4 and #paint.Rects==3 and paint.Clip.WorldW==1160 and paint.Clip.WorldH==580,"four true discs and actual north water footprints")
for x=-580,580,8 do for z=-365,580,8 do local p=V.new(x,0,z);local reg,zone=C.RegionFootprintAt(p),C.ZoneFootprintAt(p);local ri,zi=M.PaintKindAt(C,paint,p);chk(ri==(reg and reg.Id)and zi==(zone and zone.Id),"exact paint vs actual canonical footprint")end end
for _,r in ipairs({179.99,180,180.01,284.99,285,285.01,404.99,405,405.01,579.99,580,580.01})do
 for deg=0,180,15 do local a=math.rad(deg);local p=V.new(r*math.cos(a),0,r*math.sin(a));local reg,zone=C.RegionFootprintAt(p),C.ZoneFootprintAt(p);local ri,zi=M.PaintKindAt(C,paint,p);chk(ri==(reg and reg.Id)and zi==(zone and zone.Id),"exact radial seam classification "..r.."/"..deg.." paint="..tostring(ri).."/"..tostring(zi).." world="..tostring(reg and reg.Id).."/"..tostring(zone and zone.Id))end
end
local kindSeen={}
for _,band in ipairs(geo.WaterBands)do
 kindSeen[band.Kind]=true
 for _,offset in ipairs({{.001,.001},{.999,.001},{.001,.999},{.999,.999},{.5,.5}})do
  local p=M.Unproject(b,band.X+band.W*offset[1],band.Y+band.H*offset[2],0)
  local region=C.RegionFootprintAt(p);chk(region and region.Id==band.RegionId and not C.IsLand(p),"actual full-strip water footprint")
  if band.ZoneId then local zon=C.ZoneFootprintAt(p);chk(zon and zon.Id==band.ZoneId,"actual full-strip habitat")end
 end
end
for _,kind in ipairs({"Freshwater","Saltwater","SunlitShelf","Rootmaze","DeepGrotto","SaltglassReach"})do chk(kindSeen[kind],"actual displayed geography "..kind)end
for _,edge in ipairs(geo.BoundaryLines)do
 if edge.Kind=="Wall"then chk(edge.A.Z==C.Gate.BoundaryZ and edge.B.Z==C.Gate.BoundaryZ and edge.A.X>=C.Radial.NorthApron.MinX and edge.B.X<=C.Radial.NorthApron.MaxX,"no phantom chart-wide seawall")end
end
local good=state("GUPPY-01",V.new(245,-11,95));local manta=state("MANTA-02",V.new(285,-18,-260));local kraken=state("KRAKEN-04",V.new(245,-12,95))
local function click(s,x,z)
 local u,v=M.Project(b,V.new(x,0,z));return M.WaypointAt(C,s,u,v)
end
local w=click(good,280,100);chk(w and near(w.X,280)and near(w.Z,100)and near(w.Y,-11),"click exact fresh water XZ and depth")
local bad,why=click(good,0,0);chk(not bad and why=="Land","land click rejected")
bad,why=click(good,-100,-275);chk(not bad and why=="OutsideWater","water-region gap rejected")
for _,q in ipairs({{510,300},{-510,300},{-500,-100},{585,1},{0,581}})do local p=select(1,click(good,q[1],q[2]));chk(not p,"true radial outside/corner void")end
for _,q in ipairs({{-215,80},{0,230},{215,80},{-345,100},{345,100},{0,500}})do local p,reason=click(good,q[1],q[2]);chk(p and C.CanOccupy(good.Frame,p,M.HullHalf(C,good.Frame)),"actual navigable arc point "..tostring(reason))end
local edgePoint=V.new(578,-12,0);chk(not M.ValidateWaypoint(C,good,edgePoint),"whole hull cannot clip outside arc seam")
bad,why=click(good,280,-250);chk(not bad and why=="SaltwaterCertificationRequired","GUPPY cannot mark salt")
bad,why=click(manta,280,100);chk(not bad and why=="FreshwaterCertificationRequired","MANTA cannot mark fresh")
w=click(manta,300,-260);chk(w and near(w.X,300)and C.CanOccupy(manta.Frame,w),"MANTA real salt position")
local dock=state("MANTA-02",V.new(235,-10,-191),"Docked");dock.Position=V.new(0,6,0)
w=click(dock,300,-270);chk(w and near(w.Y,-10),"docked click uses actual berth depth not avatar surface")
local dee=state("TORTOISE-03",V.new(350,-40,130));w=click(dee,490,150);chk(w and w.Y>=-64 and C.CanOccupy(dee.Frame,w),"non-pressure frame upper grotto only")
local deep=state("KRAKEN-04",V.new(490,-100,150));w=click(deep,250,95);chk(w and w.Y>-27 and C.CanOccupy(deep.Frame,w),"actual shelf floor clearance when clicking from deep")
chk(not M.ValidateWaypoint(C,good,V.new(280,-.02,100)),"direct API surface hull clear")
chk(not M.ValidateWaypoint(C,good,V.new(240,-30,80)),"direct API floor guard")
bad,why=click(kraken,180,-145);chk(not bad and why=="UseWaterGate","actual gate walls not markable")
w=click(kraken,C.Gate.Center.X,C.Gate.BoundaryZ);chk(w and C.CanOccupy(kraken.Frame,w),"actual gate opening selectable")
chk(not M.ValidateWaypoint(C,kraken,V.new(180,-14,-145)),"direct gate wall invalid")
local noPhase=table.clone(good);noPhase.Phase="Crash";chk(not click(noPhase,280,100),"no crash waypoint")
local noSession=table.clone(good);noSession.WorldSessionId=nil;chk(not click(noSession,280,100),"no unknown session")
chk(#M.AcceptedRouteNodes({Phase="Flight",Position=V.new(245,-12,95),Waypoint={Position=V.new(270,-12,100)}})==0,"pin alone never fabricates a route")
local actualPath={V.new(240,-12,50),V.new(235,-14,-136),V.new(235,-14,-155),V.new(285,-18,-250)}
local r=M.AcceptedRouteNodes({Phase="Flight",Position=good.Position,Waypoint={Position=actualPath[#actualPath],Path=actualPath}})
chk(#r==#actualPath+1 and r[2]==actualPath[1]and r[#r]==actualPath[#actualPath],"full actual staged path preserved")
chk(#M.AcceptedRouteNodes({Phase="Flight",Position=good.Position,Waypoint={Position=actualPath[4],Path=actualPath,Suspended=true}})==0,"suspended route no lines")
local event={WorldSessionId="test",EventId="actual-1",Kind="Stormfront",Phase="Warning",RegionId="StormglassBasin",Center=V.new(314,-16,116),Radius=88,WarningAt=15,StartsAt=30,EndsAt=105}
good.WorldEvent=event;chk(M.Event(C,good)~=nil,"actual warning coverage")
good.Now=34;chk(M.Event(C,good)==nil,"warning cannot fake active")
event.Phase="Active";chk(M.Event(C,good)~=nil,"actual active footprint")
good.WorldSessionId="other";chk(M.Event(C,good)==nil,"old session event hidden")
good.WorldSessionId="test";good.Now=106;chk(M.Event(C,good)==nil,"expired event hidden")
good.Now=34;event.Center=V.new(530,-16,100);event.Radius=88;chk(not M.Event(C,good),"event disk crossing actual radial rim not drawn")
print("V12 chart transform/geography/local waypoint guards: "..n.." checks passed")
