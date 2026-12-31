--!nonstrict
-- Original source-driven navigation chart. No network, no movement authority,
-- no hidden creature targets/boss positions. All public chart geometry comes
-- from the actual WorldConfig used by WorldBuilder and server physics.
local M={}
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e12 end
local function pos(v)
 local ok,x,y,z=pcall(function()return v.X,v.Y,v.Z end)
 if ok and finite(x)and finite(y)and finite(z)then return x,y,z end
 return nil
end
local function vector(x,y,z)
 if Vector3~=nil then return Vector3.new(x,y,z)end
 return {X=x,Y=y,Z=z}
end
local function xy(v)
 local ok,x,y=pcall(function()return v.X,v.Y end)
 if ok and finite(x)and finite(y)then return x,y end
 return nil
end
function M.Bounds(config)
 if type(config)~="table"or type(config.Regions)~="table"then return nil end
 local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
 for _,r in pairs(config.Regions)do
  if not(finite(r.MinX)and finite(r.MaxX)and finite(r.MinZ)and finite(r.MaxZ)and r.MinX<r.MaxX and r.MinZ<r.MaxZ)then return nil end
  minX=math.min(minX,r.MinX);maxX=math.max(maxX,r.MaxX);minZ=math.min(minZ,r.MinZ);maxZ=math.max(maxZ,r.MaxZ)
 end
 if minX>=maxX or minZ>=maxZ then return nil end
 return {MinX=minX,MaxX=maxX,MinZ=minZ,MaxZ=maxZ,W=maxX-minX,H=maxZ-minZ}
end
function M.Project(bounds,position)
 local x,_,z=pos(position)
 if not x or not bounds or not finite(bounds.W)or bounds.W<=0 or not finite(bounds.H)or bounds.H<=0 then return nil end
 return (x-bounds.MinX)/bounds.W,(z-bounds.MinZ)/bounds.H
end
function M.Unproject(bounds,u,v,y)
 if not bounds or not finite(u)or not finite(v)or not finite(y)or u<0 or u>1 or v<0 or v>1 then return nil end
 return vector(bounds.MinX+u*bounds.W,y,bounds.MinZ+v*bounds.H)
end
function M.Fit(bounds,w,h)
 if not bounds or not finite(w)or not finite(h)or w<=0 or h<=0 then return nil end
 local scale=math.min(w/bounds.W,h/bounds.H)
 return {X=(w-bounds.W*scale)*.5,Y=(h-bounds.H*scale)*.5,W=bounds.W*scale,H=bounds.H*scale}
end
-- GuiBase2d.AbsolutePosition is inside CoreUISafeInsets. Convert screen
-- coordinates exactly once, rejecting letterbox/outside rather than clamping.
function M.PointerUV(pointer,absolutePosition,absoluteSize,inset)
 local x,y=xy(pointer);local ax,ay=xy(absolutePosition);local w,h=xy(absoluteSize);local ix,iy=xy(inset or {X=0,Y=0})
 if not x or not ax or not w or not ix or w<=0 or h<=0 then return nil end
 local u,v=(x-ix-ax)/w,(y-iy-ay)/h
 if u<0 or u>1 or v<0 or v>1 then return nil end
 return u,v
end
function M.Heading(forward)
 local x,_,z=pos(forward);if not x or x*x+z*z<1e-8 then return nil end
 return math.deg(math.atan2(x,-z))%360
end
function M.Bearing(from,to)
 local ax,_,az=pos(from);local bx,_,bz=pos(to)
 if not ax or not bx then return nil end;local x,z=bx-ax,bz-az
 if x*x+z*z<1e-8 then return nil end
 return math.deg(math.atan2(x,-z))%360
end
function M.Distance(from,to)
 local ax,_,az=pos(from);local bx,_,bz=pos(to)
 if not ax or not bx then return nil end;return math.sqrt((bx-ax)^2+(bz-az)^2)
end
-- Same authored shoreline construction as WorldOpticsRules.ShorePoint.
-- Use explicit 64-point geometry, not a guessed coastline texture/map.
function M.Shore(config,count,ringFactor)
 if type(config.ShorePolygon)~="function"then return {}end
 local exact=config.ShorePolygon();if type(exact)~="table"or #exact<8 then return {}end
 -- Reject the whole damaged polygon, including unsampled points. Skipping
 -- one vertex could invent a land/water boundary or throw during drawing.
 for i=1,#exact do if not pos(exact[i])then return {}end end
 local wanted=tonumber(count);if finite(wanted)then count=math.clamp(math.floor(wanted),8,#exact)else count=#exact end
 local cx,_,cz=pos(config.Island and config.Island.Center);if not cx then return {}end
 local out={}
 for i=0,count-1 do
  local p=exact[math.floor(i*#exact/count)+1]
  if finite(ringFactor)then local x,_,z=pos(p);out[#out+1]=vector(cx+(x-cx)*ringFactor,0,cz+(z-cz)*ringFactor)
  else out[#out+1]=p end
 end
 return out
end
function M.IsLand(config,position)
 return type(config.IsLand)=="function"and config.IsLand(position)==true
end
-- Both chart and minimap consume the exact shared conservative footprint
-- strips. Region AABBs supply only extents, never filled pixels.
function M.WaterBands(config,compact)
 local bounds=M.Bounds(config);if not bounds or type(config.FootprintIntervals)~="function"then return {}end
 local n=if compact then 20 else 64;local cuts={}
 for i=0,n do cuts[#cuts+1]=bounds.MinZ+bounds.H*i/n end
 local function cut(z)if finite(z)and z>bounds.MinZ and z<bounds.MaxZ then cuts[#cuts+1]=z end end
 local radial=config.Radial
 if radial then
  local c=radial.Center;local _,_,cz=pos(c);cut(cz or 0);cut(radial.SouthMinZ)
  for _,band in ipairs(radial.Bands or {})do cut((cz or 0)+band.InnerRadius);cut((cz or 0)+band.OuterRadius)end
  local apron=radial.NorthApron;if apron then cut(apron.MinZ);cut(apron.MaxZ)end
 end
 for _,r in pairs(config.Regions or {})do cut(r.MinZ);cut(r.MaxZ)end
 for _,zone in ipairs(config.Zones or {})do cut(zone.MinZ);cut(zone.MaxZ)end
 table.sort(cuts);local rows={}
 for i=1,#cuts-1 do local z0,z1=cuts[i],cuts[i+1]
  if z1-z0>1e-4 then
   local water,habitats={},{}
   local function add(span,list,zone)
    list[#list+1]={MinX=span.MinX,MaxX=span.MaxX,RegionId=span.RegionId,ZoneId=zone}
   end
   for _,span in ipairs(config.FootprintIntervals(z0,z1))do
    if finite(span.MinX)and finite(span.MaxX)and span.MaxX>span.MinX then
     local prior=water[#water]
     if prior and prior.RegionId==span.RegionId and math.abs(prior.MaxX-span.MinX)<1e-5 then prior.MaxX=span.MaxX
     else add(span,water,nil)end
     if span.ZoneId then add(span,habitats,span.ZoneId)end
    end
   end
   -- One actual continuous water base per interval plus habitat overlays
   -- reduces native node count without painting either outside the source.
   for layer,list in ipairs({water,habitats})do
    for _,span in ipairs(list)do
     rows[#rows+1]={X=(span.MinX-bounds.MinX)/bounds.W,Y=(z0-bounds.MinZ)/bounds.H,W=(span.MaxX-span.MinX)/bounds.W,H=(z1-z0)/bounds.H,RegionId=span.RegionId,ZoneId=span.ZoneId,Kind=span.ZoneId or (if span.RegionId==config.Regions.Saltwater.Id then "Saltwater"else "Freshwater"),Layer=layer}
    end
   end
  end
 end
 return rows
end
-- Source-native full-chart paint. The physical region is exactly a
-- half-disc and three contiguous annuli, so four genuine clipped round
-- backgrounds are a more faithful visual than coarse rectangular strips.
-- All descriptors are derived from the shared canonical shape; any new
-- geometry that does not satisfy this contract falls back to exact strips.
function M.RadialPaint(config)
 local r=config.Radial;local bounds=M.Bounds(config)
 local fresh=config.Regions and config.Regions.Freshwater;local salt=config.Regions and config.Regions.Saltwater
 if not(r and bounds and fresh and salt and fresh.Shape=="SouthDiscAndApron"and salt.Shape=="Box"and type(r.Bands)=="table"and #r.Bands==3)then return nil end
 local cx,_,cz=pos(r.Center)
 if not cx or r.SouthMinZ~=cz or not(finite(r.InnerRadius)and finite(r.OuterRadius)and r.InnerRadius>0 and r.OuterRadius>r.InnerRadius)then return nil end
 local apron=r.NorthApron;local reef=config.GetZone(salt.Id)
 if not(apron and reef and reef.Shape=="Box"and apron.MaxZ==cz and apron.MinZ==salt.MaxZ
  and fresh.MinX==cx-r.OuterRadius and fresh.MaxX==cx+r.OuterRadius and fresh.MaxZ==cz+r.OuterRadius
  and r.Bands[1].InnerRadius==r.InnerRadius and r.Bands[#r.Bands].OuterRadius==r.OuterRadius)then return nil end
 local prior=r.InnerRadius
 for _,band in ipairs(r.Bands)do
  if band.Shape~="SouthRing"or band.InnerRadius~=prior or not finite(band.OuterRadius)or band.OuterRadius<=prior then return nil end
  prior=band.OuterRadius
 end
 local function rect(source,region,zone,kind)
  if not(finite(source.MinX)and finite(source.MaxX)and finite(source.MinZ)and finite(source.MaxZ)and source.MaxX>source.MinX and source.MaxZ>source.MinZ)then return nil end
  return {MinX=source.MinX,MaxX=source.MaxX,MinZ=source.MinZ,MaxZ=source.MaxZ,RegionId=region,ZoneId=zone,Kind=kind,
   X=(source.MinX-bounds.MinX)/bounds.W,Y=(source.MinZ-bounds.MinZ)/bounds.H,W=(source.MaxX-source.MinX)/bounds.W,H=(source.MaxZ-source.MinZ)/bounds.H}
 end
 local out={CenterX=cx,CenterZ=cz,OuterRadius=r.OuterRadius,FreshId=fresh.Id,SaltId=salt.Id,Rects={},Discs={},Clip={X=(cx-r.OuterRadius-bounds.MinX)/bounds.W,Y=(cz-bounds.MinZ)/bounds.H,W=2*r.OuterRadius/bounds.W,H=r.OuterRadius/bounds.H,WorldW=2*r.OuterRadius,WorldH=r.OuterRadius}}
 local a,b,c=rect(apron,fresh.Id,nil,"Freshwater"),rect(salt,salt.Id,nil,"Saltwater"),rect(reef,salt.Id,reef.Id,reef.Id)
 if not(a and b and c)then return nil end;out.Rects={a,b,c}
 for i=#r.Bands,1,-1 do local band=r.Bands[i];out.Discs[#out.Discs+1]={Radius=band.OuterRadius,RegionId=fresh.Id,ZoneId=band.Id,Kind=band.Id}end
 out.Discs[#out.Discs+1]={Radius=r.InnerRadius,RegionId=fresh.Id,Kind="Freshwater"}
 return out
end
-- The exact paint predicate is independently compared to canonical water
-- classification in dense boundary/geometry tests. The land mask always
-- has precedence over the mathematical water backgrounds.
function M.PaintKindAt(config,paint,position)
 local x,_,z=pos(position);if not paint or not x or config.IsLand(position)then return nil end
 if z>=paint.CenterZ then
  local d=math.sqrt((x-paint.CenterX)^2+(z-paint.CenterZ)^2)
  if d>paint.OuterRadius then
   -- Canonical geometry permits a subpixel numeric tolerance for native
   -- Vector3 edge samples. It has no extra habitat tint or painted extent.
   if d-paint.OuterRadius<.001 then local actual=config.RegionFootprintAt(position);if actual and actual.Id==paint.FreshId then return paint.FreshId,nil end end
   return nil
  end
  local chosen=paint.Discs[1]
  for i=2,#paint.Discs do local row=paint.Discs[i];if d<row.Radius then chosen=row end end
  return chosen.RegionId,chosen.ZoneId
 end
 local region,zone=nil,nil
 for _,row in ipairs(paint.Rects)do
  if x>=row.MinX and x<=row.MaxX and z>=row.MinZ and z<=row.MaxZ and not(row.RegionId==paint.SaltId and z==row.MaxZ and row.ZoneId==nil)then
   region,zone=row.RegionId,row.ZoneId
  end
 end
 return region,zone
end
-- Geometry decoration uses actual radial boundaries and gate/cove. No
-- artificial full-map wall or four fictitious rectangular habitat boxes.
function M.BoundaryLines(config,compact)
 local out={};local radial=config.Radial;if not radial then return out end
 local cx,_,cz=pos(radial.Center);if not cx then return out end
 local function line(ax,az,bx,bz,kind)
  if finite(ax)and finite(az)and finite(bx)and finite(bz)and math.abs(ax-bx)+math.abs(az-bz)>.001 then
   out[#out+1]={A=vector(ax,0,az),B=vector(bx,0,bz),Kind=kind}
  end
 end
 local arcs={};for _,band in ipairs(radial.Bands or {})do arcs[band.InnerRadius]="HabitatBoundary";arcs[band.OuterRadius]="HabitatBoundary"end
 arcs[radial.OuterRadius]="WaterEdge";local radii={};for r in pairs(arcs)do radii[#radii+1]=r end;table.sort(radii)
 local n=if compact then 16 else 24
 for _,r in ipairs(radii)do
  for i=0,n-1 do local a,b=math.pi*i/n,math.pi*(i+1)/n;line(cx+r*math.cos(a),cz+r*math.sin(a),cx+r*math.cos(b),cz+r*math.sin(b),arcs[r])end
 end
 local apron=radial.NorthApron
 if apron then
  line(cx-radial.OuterRadius,cz,apron.MinX,cz,"WaterEdge");line(apron.MaxX,cz,cx+radial.OuterRadius,cz,"WaterEdge")
  line(apron.MinX,apron.MinZ,apron.MinX,apron.MaxZ,"WaterEdge");line(apron.MaxX,apron.MinZ,apron.MaxX,apron.MaxZ,"WaterEdge")
 end
 local salt=config.Regions and config.Regions.Saltwater
 if salt then
  line(salt.MinX,salt.MinZ,salt.MaxX,salt.MinZ,"WaterEdge");line(salt.MinX,salt.MinZ,salt.MinX,salt.MaxZ,"WaterEdge");line(salt.MaxX,salt.MinZ,salt.MaxX,salt.MaxZ,"WaterEdge")
 end
 local g=config.Gate
 if g then
  for _,span in ipairs(g.WallSpans or {})do line(span.MinX,g.BoundaryZ,span.MaxX,g.BoundaryZ,"Wall")end
  line(g.MinX,g.BoundaryZ,g.MaxX,g.BoundaryZ,"Gate")
 end
 return out
end
-- Slice the real shoreline polygon into bounded bands, suitable for a
-- code-native Roblox GUI (no uploaded map image or guessed map island).
function M.LandBands(config,count,ringFactor)
 local bounds=M.Bounds(config);if not bounds then return {}end
 local poly=M.Shore(config,64,ringFactor)
 count=math.floor(math.clamp(tonumber(count)or 18,8,30));local minZ,maxZ=math.huge,-math.huge
 for _,p in ipairs(poly)do minZ=math.min(minZ,p.Z);maxZ=math.max(maxZ,p.Z)end
 if minZ>=maxZ then return {}end
 local out={}
 for i=0,count-1 do
  local z0=minZ+(maxZ-minZ)*i/count;local z1=minZ+(maxZ-minZ)*(i+1)/count;local z=(z0+z1)*.5
  local left,right=math.huge,-math.huge
  for j,a in ipairs(poly)do local b=poly[j%#poly+1]
   if (a.Z>z)~=(b.Z>z) then local x=a.X+(b.X-a.X)*(z-a.Z)/(b.Z-a.Z);left=math.min(left,x);right=math.max(right,x)end
  end
  if right>left then out[#out+1]={X=(left-bounds.MinX)/bounds.W,Y=(z0-bounds.MinZ)/bounds.H,W=(right-left)/bounds.W,H=(z1-z0)/bounds.H}end
 end
 return out
end
local publicLandmarkIds={
 ShelfRockArch={Name="Shelf arch",Kind="Landmark"},RootArchMain={Name="Old root arch",Kind="Landmark"},GrottoDoor={Name="Grotto arch",Kind="Landmark"},ReefArch={Name="Reef arch",Kind="Landmark"}
}
-- Generalized, original cartographic terrain texture derived solely from
-- publicly visible habitat scenery. These density contours are NOT depth
-- soundings, extra terrain collision, or zone/waypoint boundaries. Real
-- depth categories come from FloorY and region MinY; fish and boss data
-- never enter this function. Continuous simplified linework, bounded
-- per zone, independent of camera/player/device/input.
local function habitatKind(template)
 if type(template)~="string" then return nil end
 if template:find("Research",1,true) then return nil end
 if template:find("Arch",1,true) or template:find("Overhang",1,true) then return "Arch" end
 if template:find("Log",1,true) then return "Log" end
 if template:find("Boulder",1,true) then return "Rock" end
 if template:find("Reef",1,true) or template:find("Kelp",1,true) then return "Reef" end
 if template:find("Glow",1,true) or template:find("Grotto",1,true) then return "Glow" end
 if template:find("Root",1,true) then return "Root" end
 if template:find("Garden",1,true) or template:find("Reed",1,true) then return "Plant" end
 return nil
end
function M.HabitatAtlas(config,compact)
 local bounds=M.Bounds(config);local atlas={};if not bounds then return atlas end
 for _,zone in ipairs(config.Zones or {}) do
  local cx,_,cz=pos(zone.Center);local hx,_,hz=pos(zone.HalfExtents)
  if cx and hx and hx>0 and hz>0 then
   local loX,hiX,loZ,hiZ=cx-hx,cx+hx,cz-hz,cz+hz
   local sites={}
   for _,site in ipairs(config.HabitatSites or {}) do
    local kind=habitatKind(site.Template);local x,_,z=pos(site.Position)
    if kind and x and site.ZoneId==zone.Id and config.ZoneFootprintAt(x,z)==zone then
     local radius=math.clamp(tonumber(site.AvoidRadius) or 5,3,24)
     sites[#sites+1]={Position=site.Position,Id=site.Id,Kind=kind,X=x,Z=z,Radius=radius,Yaw=finite(site.Yaw)and site.Yaw or 0}
    end
   end
   -- A deliberately generalized terrain-density field, not measured
   -- bathymetry: broad low frequency shapes merge nearby authored sites.
   -- Anisotropy is based on the real instanced prop orientation.
   local function density(x,z)
    if config.ZoneFootprintAt(x,z)~=zone or config.IsLand(x,z)then return 0 end
    local strongest,extra=0,0
    for _,site in ipairs(sites)do
     local a=math.rad(site.Yaw);local dx,dz=x-site.X,z-site.Z
     local rx,rz=dx*math.cos(a)+dz*math.sin(a),-dx*math.sin(a)+dz*math.cos(a)
     local reach=site.Radius+11
     local elongated=site.Kind=="Log" or site.Kind=="Root" or site.Kind=="Arch"
     local d=(rx/(reach*(elongated and 1.15 or 1)))^2+(rz/(reach*(elongated and .78 or .94)))^2
     local value=math.max(0,1-d*.70)
     strongest=math.max(strongest,value);extra+=value*.15
    end
    local rim=math.min(x-loX,hiX-x,z-loZ,hiZ-z)
    local taper=math.clamp(rim/7,0,1)
    return (strongest+math.min(.32,extra))*taper
   end
   local layers={}
   -- A continuous contour atlas (marching squares edge crossings). Each
   -- contour is a local density isopleth, interpolated in true world XZ.
   -- Retain only bounded segments at chart scale; no image/terrain asset.
   if not compact then
    local nx,nz=14,14;local grid={}
    for j=0,nz do
     grid[j]={}
     for i=0,nx do grid[j][i]=density(loX+(hiX-loX)*i/nx,loZ+(hiZ-loZ)*j/nz)end
    end
    for _,threshold in ipairs({.22})do
     local segments={}
     for j=0,nz-1 do for i=0,nx-1 do
      local x0,x1=loX+(hiX-loX)*i/nx,loX+(hiX-loX)*(i+1)/nx
      local z0,z1=loZ+(hiZ-loZ)*j/nz,loZ+(hiZ-loZ)*(j+1)/nz
      local points={{X=x0,Z=z0,V=grid[j][i]},{X=x1,Z=z0,V=grid[j][i+1]},{X=x1,Z=z1,V=grid[j+1][i+1]},{X=x0,Z=z1,V=grid[j+1][i]}}
      local crossings={}
      for k,a in ipairs(points)do
       local b=points[k%4+1]
       if (a.V>=threshold)~=(b.V>=threshold)then
        local t=math.clamp((threshold-a.V)/(b.V-a.V),0,1)
        crossings[#crossings+1]=vector(a.X+(b.X-a.X)*t,0,a.Z+(b.Z-a.Z)*t)
       end
      end
      if #crossings==2 then segments[#segments+1]={A=crossings[1],B=crossings[2]}
      elseif #crossings==4 then
       local middle=density((x0+x1)*.5,(z0+z1)*.5)>=threshold
       if middle==(points[1].V>=threshold) then
        segments[#segments+1]={A=crossings[1],B=crossings[4]};segments[#segments+1]={A=crossings[2],B=crossings[3]}
       else
        segments[#segments+1]={A=crossings[1],B=crossings[2]};segments[#segments+1]={A=crossings[3],B=crossings[4]}
       end
      end
     end end
     -- Combine connected segments then simplify tiny bends. The renderer
     -- never creates multiple tiny line instances for a straight edge.
     local chains={}
     local function same(a,b)return math.abs(a.X-b.X)<1e-4 and math.abs(a.Z-b.Z)<1e-4 end
     for _,seg in ipairs(segments)do
      local matched=nil
      for i,c in ipairs(chains)do
       if same(c[#c],seg.A)then c[#c+1]=seg.B;matched=i;break
       elseif same(c[#c],seg.B)then c[#c+1]=seg.A;matched=i;break
       elseif same(c[1],seg.B)then table.insert(c,1,seg.A);matched=i;break
       elseif same(c[1],seg.A)then table.insert(c,1,seg.B);matched=i;break end
      end
      if not matched then chains[#chains+1]={seg.A,seg.B}
      else
       local c=chains[matched]
       -- Stitch another chain at either endpoint where possible.
       for i=#chains,1,-1 do if i~=matched then
        local other=chains[i]
        local merge=nil
        if same(c[#c],other[1])then merge=other
        elseif same(c[#c],other[#other])then merge={};for j=#other,1,-1 do merge[#merge+1]=other[j]end end
        if merge then for j=2,#merge do c[#c+1]=merge[j]end;table.remove(chains,i);if i<matched then matched-=1 end end
       end end
      end
     end
     local lines={}
     for _,c in ipairs(chains)do
      local a=c[1]
      for i=2,#c do
       local nextPoint=c[i]
       local keep=i==#c or M.Distance(a,nextPoint)>=19
       if keep and M.Distance(a,nextPoint)>.05 then
        local length=M.Distance(a,nextPoint);local midpoint=vector((a.X+nextPoint.X)*.5,0,(a.Z+nextPoint.Z)*.5);if config.ZoneContainsDisk(zone.Id,midpoint,length*.5)then lines[#lines+1]={A=a,B=nextPoint}end;a=nextPoint
       end
      end
     end
     -- The four current zones remain under a fixed 56 segments
     -- each. A future larger catalogue cannot explode GUI construction.
     if #lines>56 then
      table.sort(lines,function(a,b)
       local al,bl=M.Distance(a.A,a.B),M.Distance(b.A,b.B)
       if math.abs(al-bl)>1e-6 then return al>bl end
       return a.A.X<b.A.X or a.A.X==b.A.X and a.A.Z<b.A.Z
      end)
      while #lines>56 do table.remove(lines)end
     end
     layers[#layers+1]={Threshold=threshold,Lines=lines}
    end
   end
   local selected=sites
   if compact then
    selected={}
    local occupied={}
    for _,site in ipairs(sites)do
     local key=math.floor((site.X-loX)/28)..":"..math.floor((site.Z-loZ)/28)
     if not occupied[key] then
      occupied[key]=true;selected[#selected+1]=site
     end
    end
   end
   atlas[#atlas+1]={Id=zone.Id,Layers=layers,Sites=selected,FloorY=zone.FloorY}
  end
 end
 return atlas
end
-- Cosmetic access key only. Uses the same accepted certification predicate
-- as actual waypoint selection; shallow salinity is separate from deep rating.
function M.RegionAccess(config,state,region)
 if type(state)~="table" or type(region)~="table"then return nil end
 local frame=state.Frame or state.FrameId
 if not frame then return nil end
 if not pos(region.ReferencePosition)then return nil end
 local ok,reason=config.CanOccupy(frame,region.ReferencePosition)
 if ok then return true end
 if reason=="FreshwaterCertificationRequired" or reason=="SaltwaterCertificationRequired"then return false,reason end
 return nil
end
function M.Geography(config,compact)
 local bounds=M.Bounds(config);if not bounds then return nil end
 local regions,zones,landmarks,plots={},{},{},{}
 for _,r in pairs(config.Regions)do
  regions[#regions+1]={Id=r.Id,WaterType=r.WaterType,ReferencePosition=r.ReferencePosition,MinX=r.MinX,MaxX=r.MaxX,MinZ=r.MinZ,MaxZ=r.MaxZ,X=(r.MinX-bounds.MinX)/bounds.W,Y=(r.MinZ-bounds.MinZ)/bounds.H,W=(r.MaxX-r.MinX)/bounds.W,H=(r.MaxZ-r.MinZ)/bounds.H}
 end
 table.sort(regions,function(a,b)return a.Id<b.Id end)
 for _,z in ipairs(config.Zones or{})do
  local x,_,zz=pos(z.Center);local hx,_,hz=pos(z.HalfExtents)
  if x and hx then zones[#zones+1]={Id=z.Id,Name=z.Name,WaterType=z.WaterType,Center=z.Center,ReferencePosition=z.ReferencePosition,FloorY=z.FloorY,DeepPressureBelowY=z.DeepPressureBelowY,X=(x-hx-bounds.MinX)/bounds.W,Y=(zz-hz-bounds.MinZ)/bounds.H,W=hx*2/bounds.W,H=hz*2/bounds.H}end
 end
 local home=config.Island and config.Island.Center;local dock=config.BoardingPoint
 if home then landmarks[#landmarks+1]={Id="Home",Name="Stormglass Island",Kind="Home",Position=home}end
 if dock then landmarks[#landmarks+1]={Id="Harbor",Name="Launch harbor",Kind="Dock",Position=dock}end
 if config.Gate and config.Gate.Center then landmarks[#landmarks+1]={Id="Gate",Name="Saltglass gate",Kind="Gate",Position=config.Gate.Center}end
 if not compact then for _,s in ipairs(config.HabitatSites or{})do local d=publicLandmarkIds[s.Id];if d then landmarks[#landmarks+1]={Id=s.Id,Name=d.Name,Kind=d.Kind,Position=s.Position}end end end
 for id,slot in pairs(config.PlotCenters or{})do if pos(slot.Position)then plots[#plots+1]={Id=id,Position=slot.Position,Yaw=slot.Yaw}end end
 table.sort(plots,function(a,b)return a.Id<b.Id end)
 -- Display-only footprints from WorldBuilder's actual promenade and
 -- launch peninsula/approach/pontoon placements. These are scenery,
 -- never walk/dive collision or waypoint authority.
 local infrastructure={}
 local function addRect(id,x,z,w,h)
  infrastructure[#infrastructure+1]={Id=id,X=(x-w*.5-bounds.MinX)/bounds.W,Y=(z-h*.5-bounds.MinZ)/bounds.H,W=w/bounds.W,H=h/bounds.H}
 end
 if config.Island and home and finite(config.Island.PromenadeWidth)then addRect("Promenade",home.X,home.Z,244,config.Island.PromenadeWidth)end
 local hangar=config.HangarCenter
 if pos(hangar)and pos(dock)then
  addRect("LaunchApproach",dock.X-1,dock.Z,26,19)
  addRect("HarborPeninsula",hangar.X+3,hangar.Z,40,36)
  for i=0,3 do addRect("Pontoon"..i,hangar.X+26+i*12,hangar.Z,17,12)end
 end
 -- Starter halls are the only permanently installed room. Future
 -- expansions and locked footprints are not depicted as completed buildings.
 local buildings={}
 local services={}
 if pos(config.ResearchPoint)then services[#services+1]={Id="Research",Position=config.ResearchPoint}end
 if pos(config.ServicesPoint)then services[#services+1]={Id="Services",Position=config.ServicesPoint}end
 local room=config.Rooms and config.Rooms.StarterHall
 if room and pos(room.Center)and pos(room.Size)then
  for _,slot in ipairs(plots)do
   local a=math.rad(slot.Yaw or 0);local co,si=math.cos(a),math.sin(a)
   local x=slot.Position.X+room.Center.X*co+room.Center.Z*si
   local z=slot.Position.Z-room.Center.X*si+room.Center.Z*co
   buildings[#buildings+1]={Id=slot.Id,Position=vector(x,0,z),Size=room.Size,Yaw=slot.Yaw}
  end
 end
 return {RadialPaint=M.RadialPaint(config),WaterBands=M.WaterBands(config,compact),BoundaryLines=M.BoundaryLines(config,compact),Atlas=M.HabitatAtlas(config,compact),Buildings=buildings,Services=services,Bounds=bounds,Regions=regions,Zones=zones,Landmarks=landmarks,Land=M.LandBands(config,compact and 10 or 24),LandCore=M.LandBands(config,compact and 8 or 24,.94),Shore=M.Shore(config,compact and 16 or 64),Plots=plots,Gate=config.Gate,Infrastructure=infrastructure}
end
function M.Surveys(config,sites)
 local expected={SaltwaterSurvey={Name="Saltglass survey",Position=config.SaltSurveyPoint},DeepGrottoSurvey={Name="Deep Grotto survey",Position=config.DeepSurveyPoint}}
 local out,seen={},{}
 for _,row in ipairs(type(sites)=="table"and sites or{})do
  local known=type(row)=="table"and expected[row.Id]
  local x,y,z;if known then x,y,z=pos(row.Position)end
  if known and x and not seen[row.Id] and (row.Available==true or row.Completed==true)then
   local ex,ey,ez=pos(known.Position)
   if ex and math.abs(x-ex)<.001 and math.abs(y-ey)<.001 and math.abs(z-ez)<.001 then
    seen[row.Id]=true;out[#out+1]={Id=row.Id,Name=known.Name,Position=known.Position,Completed=row.Completed==true,Available=row.Available==true}
   end
  end
 end
 return out
end
function M.Event(config,state)
 local e=state and (state.WorldEvent or state.Event)
 if type(e)~="table"or type(state.WorldSessionId)~="string"or e.WorldSessionId~=state.WorldSessionId then return nil end
 if e.Kind~="Stormfront"and e.Kind~="Whirlpool"and e.Kind~="SiltBloom"then return nil end
 local now=state.Now;local x,y,z=pos(e.Center)
 if not(x and finite(e.Radius)and e.Radius>=10 and e.Radius<=120 and finite(now)and finite(e.StartsAt)and finite(e.EndsAt))then return nil end
 local valid=e.Phase=="Warning"and finite(e.WarningAt)and now>=e.WarningAt-.5 and now<e.StartsAt+1.5 or e.Phase=="Active"and now>=e.StartsAt-.25 and now<e.EndsAt
 if not valid then return nil end
 local r=config.RegionAt(vector(x,y,z));if not r or r.Id~=e.RegionId or not config.RegionContainsDisk(r.Id,vector(x,y,z),e.Radius)then return nil end
 return {Id=e.EventId,Kind=e.Kind,Phase=e.Phase,Center=vector(x,y,z),Radius=e.Radius,EndsAt=e.EndsAt}
end
local function frameFor(state)
 if type(state)~="table"then return nil end
 if type(state.Frame)=="table"then return state.Frame end
 return type(state.FrameId)=="string"and state.FrameId or nil
end
local function hullHalf(config,frame)
 return type(config.LevelHullExtent)=="function"and config.LevelHullExtent(frame,.35)or nil
end
function M.HullHalf(config,frame)return hullHalf(config,frame)end
local function depthRange(config,frame,x,z,region,half)
 local floor=config.FloorAt(x,z);if not finite(floor)then return nil end
 local minY=math.max(region.MinY,floor)+half.Y+(config.Radial.FloorCollisionMargin or 0)
 local maxY=-half.Y
 local zone=config.ZoneFootprintAt(x,z)
 if zone and zone.DeepPressureBelowY and frame.DeepPressure~=true then minY=math.max(minY,zone.DeepPressureBelowY+half.Y)end
 if finite(frame.Depth)then minY=math.max(minY,-frame.Depth)end
 local g=config.Gate
 if g and math.abs(z-g.BoundaryZ)<g.HalfLength+half.Z then
  if x-half.X<g.MinX or x+half.X>g.MaxX then return nil,"UseWaterGate"end
  minY=math.max(minY,g.MinY+half.Y);maxY=math.min(maxY,g.MaxY-half.Y)
 end
 if minY>maxY then return nil,"SeabedClearance"end
 return minY,maxY
end
function M.ValidateWaypoint(config,state,position)
 local x,y,z=pos(position);local frame=frameFor(state);local half=hullHalf(config,frame)
 if not x or not half or type(state.WorldSessionId)~="string"or state.WorldSessionId==""then return false,"NavigationUnavailable"end
 if state.Phase~="Docked" and state.Phase~="Flight" and state.Phase~="Capture"then return false,"NavigationUnavailable"end
 if M.IsLand(config,position)then return false,"Land"end
 local region=config.RegionFootprintAt(x,z);if not region then return false,"OutsideWater"end
 local minY,maxY=depthRange(config,frame,x,z,region,half)
 if not minY then return false,maxY end
 if y>maxY+.001 then return false,"SurfaceClearance"end
 if y<minY-.001 then return false,"SeabedClearance"end
 return config.CanOccupy(frame,position,half)
end
function M.WaypointAt(config,state,u,v)
 local bounds=M.Bounds(config);local surface=M.Unproject(bounds,u,v,0)
 if not surface then return nil,"OutsideMap"end
 local frame=frameFor(state);local half=hullHalf(config,frame);if not half then return nil,"NavigationUnavailable"end
 local x,_,z=pos(surface)
 if M.IsLand(config,surface)then return nil,"Land"end
 local region=config.RegionFootprintAt(x,z);if not region then return nil,"OutsideWater"end
 local _,y=pos(state.Phase=="Docked"and state.DockPosition or state.Position);if not y then return nil,"NavigationUnavailable"end
 local minY,maxY=depthRange(config,frame,x,z,region,half)
 if not minY then return nil,maxY end
 -- Preserve the chosen X/Z. If a sloped floor crosses part of the
 -- actual hull footprint, seek a shallower valid center only; never
 -- move a point across a land/region/gate/certification boundary.
 local first=math.clamp(y,minY,maxY)
 local target=vector(x,first,z)
 local ok,reason=M.ValidateWaypoint(config,state,target)
 if ok then return target end
 if first<maxY-.01 then
  local high=vector(x,maxY,z);local topOk=M.ValidateWaypoint(config,state,high)
  if topOk then
   local a,b=first,maxY
   for _=1,12 do local mid=(a+b)*.5;if M.ValidateWaypoint(config,state,vector(x,mid,z))then b=mid else a=mid end end
   return vector(x,b,z)
  end
 end
 return nil,reason
end
-- Only the actual local route owner's accepted path can advertise a line.
-- A lone pin is not a claim that its straight line is navigable.
M.MaxRouteLegs=12
function M.AcceptedRouteNodes(state)
 local w=state and state.Waypoint
 if type(w)~="table"or type(w.Path)~="table"or #w.Path<1 or #w.Path>M.MaxRouteLegs or not pos(state.Position)or w.Pending==true or w.Suspended==true or w.Unavailable==true or state.Phase=="Docked"then return {}end
 local out={state.Position};for _,p in ipairs(w.Path)do if not pos(p)then return {}end;out[#out+1]=p end
 return out
end
return M
