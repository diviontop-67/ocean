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
 local island=config.Island;local cx,ground,cz=pos(island and island.Center)
 local rx,_,rz=pos(island and island.HalfExtents)
 if not cx or not rx or rx<=0 or rz<=0 then return {} end
 count=count or 64;if not finite(count)or count<8 or count>64 then count=64 end
 count=math.floor(count)
 local output={}
 local function signed(x)return (x<0 and -1 or 1)*math.abs(x)^.48 end
 for i=0,count-1 do
  local a=math.floor(i*64/count)*math.pi*2/64;local c,s=math.cos(a),math.sin(a)
  local jitter=1+.012*math.sin(a*7)+.008*math.cos(a*11)
  local dz=.03*math.sin(a*9)
  local f=finite(ringFactor)and ringFactor or .92+.07*math.clamp((-ground+4.5-dz)/2.9,0,1)
  output[#output+1]=vector(cx+rx*signed(c)*f*jitter,0,cz-rz*signed(s)*f*jitter)
 end
 return output
end
function M.IsLand(config,position)
 local x,_,z=pos(position);if not x then return false end
 local c=config.Island and config.Island.Center
 -- Actual island collision proxy: 250×202, plus authored irregular shore.
 if c and math.abs(x-c.X)<=125 and math.abs(z-c.Z)<=101 then return true end
 local poly=M.Shore(config,64);local inside=false
 for i=1,#poly do
  local a=poly[i];local b=poly[i%#poly+1]
  if (a.Z>z)~=(b.Z>z) and x<(b.X-a.X)*(z-a.Z)/(b.Z-a.Z)+a.X then inside=not inside end
 end
 return inside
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
    if kind and x and site.ZoneId==zone.Id and x>=loX and x<=hiX and z>=loZ and z<=hiZ then
     local radius=math.clamp(tonumber(site.AvoidRadius) or 5,3,24)
     sites[#sites+1]={Position=site.Position,Id=site.Id,Kind=kind,X=x,Z=z,Radius=radius,Yaw=finite(site.Yaw)and site.Yaw or 0}
    end
   end
   -- A deliberately generalized terrain-density field, not measured
   -- bathymetry: broad low frequency shapes merge nearby authored sites.
   -- Anisotropy is based on the real instanced prop orientation.
   local function density(x,z)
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
       if keep and M.Distance(a,nextPoint)>.05 then lines[#lines+1]={A=a,B=nextPoint};a=nextPoint end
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
 local ok,reason=config.CanOccupy(frame,vector((region.MinX+region.MaxX)*.5,-10,(region.MinZ+region.MaxZ)*.5))
 if ok then return true end
 if reason=="FreshwaterCertificationRequired" or reason=="SaltwaterCertificationRequired"then return false,reason end
 return nil
end
function M.Geography(config,compact)
 local bounds=M.Bounds(config);if not bounds then return nil end
 local regions,zones,landmarks,plots={},{},{},{}
 for _,r in pairs(config.Regions)do
  regions[#regions+1]={Id=r.Id,WaterType=r.WaterType,MinX=r.MinX,MaxX=r.MaxX,MinZ=r.MinZ,MaxZ=r.MaxZ,X=(r.MinX-bounds.MinX)/bounds.W,Y=(r.MinZ-bounds.MinZ)/bounds.H,W=(r.MaxX-r.MinX)/bounds.W,H=(r.MaxZ-r.MinZ)/bounds.H}
 end
 table.sort(regions,function(a,b)return a.Id<b.Id end)
 for _,z in ipairs(config.Zones or{})do
  local x,_,zz=pos(z.Center);local hx,_,hz=pos(z.HalfExtents)
  if x and hx then zones[#zones+1]={Id=z.Id,Name=z.Name,WaterType=z.WaterType,Center=z.Center,FloorY=z.FloorY,DeepPressureBelowY=z.DeepPressureBelowY,X=(x-hx-bounds.MinX)/bounds.W,Y=(zz-hz-bounds.MinZ)/bounds.H,W=hx*2/bounds.W,H=hz*2/bounds.H}end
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
 return {Atlas=M.HabitatAtlas(config,compact),Buildings=buildings,Services=services,Bounds=bounds,Regions=regions,Zones=zones,Landmarks=landmarks,Land=M.LandBands(config,compact and 10 or 24),LandCore=M.LandBands(config,compact and 8 or 24,.94),Shore=M.Shore(config,compact and 16 or 64),Plots=plots,Gate=config.Gate,Infrastructure=infrastructure}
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
 local r=config.RegionAt(vector(x,y,z));if not r or r.Id~=e.RegionId then return nil end
 return {Id=e.EventId,Kind=e.Kind,Phase=e.Phase,Center=vector(x,y,z),Radius=e.Radius,EndsAt=e.EndsAt}
end
local function frameFor(state)
 if type(state)~="table"then return nil end
 if type(state.Frame)=="table"then return state.Frame end
 return type(state.FrameId)=="string"and state.FrameId or nil
end
local function halfClear(frame)
 if type(frame)=="table"then local _,y=pos(frame.BodySize);if y then return math.clamp(y*.5+.8,2.2,8)end end
 return 3.2
end
local function depthFloor(config,frame,x,z,region)
 local clearance=halfClear(frame)
 local floor=region.MinY+clearance
 for _,zone in ipairs(config.Zones or{})do
  if zone.WaterType==region.WaterType and math.abs(x-zone.Center.X)<=zone.HalfExtents.X and math.abs(z-zone.Center.Z)<=zone.HalfExtents.Z then
   floor=math.max(floor,zone.FloorY+clearance)
   local deep=type(frame)=="table"and frame.DeepPressure==true or type(frame)=="string"and frame:match("^KRAKEN")~=nil
   if zone.DeepPressureBelowY and not deep then floor=math.max(floor,zone.DeepPressureBelowY+clearance)end
  end
 end
 if type(frame)=="table"and finite(frame.Depth)then floor=math.max(floor,-frame.Depth+clearance)end
 return floor
end
function M.ValidateWaypoint(config,state,position)
 local x,y,z=pos(position);local frame=frameFor(state)
 if not x or not frame or type(state.WorldSessionId)~="string"or state.WorldSessionId==""then return false,"NavigationUnavailable" end
 if state.Phase~="Docked" and state.Phase~="Flight" and state.Phase~="Capture"then return false,"NavigationUnavailable"end
 if M.IsLand(config,position)then return false,"Land"end
 local region=config.RegionAt(position)
 if not region or y>=0 then return false,"OutsideWater"end
 if y> -halfClear(frame)+.01 then return false,"SurfaceClearance"end
 if y<depthFloor(config,frame,x,z,region)-.01 then return false,"SeabedClearance"end
 local g=config.Gate
 if g and type(frame)=="table"then
  local hx,hy,hz=pos(frame.BodySize)
  if hx and math.abs(z-g.BoundaryZ)<g.HalfLength+hz*.5 then
   local margin=.35
   if x-hx*.5<g.MinX+margin or x+hx*.5>g.MaxX-margin or y-hy*.5<g.MinY+margin or y+hy*.5>g.MaxY-margin then return false,"UseWaterGate"end
  end
 end
 local ok,reason=config.CanOccupy(frame,position)
 return ok==true,reason
end
function M.WaypointAt(config,state,u,v)
 local bounds=M.Bounds(config);local surface=M.Unproject(bounds,u,v,0)
 if not surface then return nil,"OutsideMap"end
 local frame=frameFor(state);if not frame then return nil,"NavigationUnavailable"end
 local x,_,z=pos(surface)
 if M.IsLand(config,surface)then return nil,"Land"end
 local region=config.RegionAt(surface);if not region then return nil,"OutsideWater"end
 local _,y=pos(state.Phase=="Docked"and state.DockPosition or state.Position)
 if not y then return nil,"NavigationUnavailable"end
 local minY,maxY=depthFloor(config,frame,x,z,region),-halfClear(frame)
 local g=config.Gate
 if g and type(frame)=="table"then
  local hx,hy,hz=pos(frame.BodySize)
  if hx and math.abs(z-g.BoundaryZ)<g.HalfLength+hz*.5 then
   if x-hx*.5<g.MinX+.35 or x+hx*.5>g.MaxX-.35 then return nil,"UseWaterGate"end
   minY=math.max(minY,g.MinY+hy*.5+.35);maxY=math.min(maxY,g.MaxY-hy*.5-.35)
  end
 end
 if minY>maxY then return nil,"SeabedClearance"end
 local depth=math.clamp(y,minY,maxY)
 local target=vector(x,depth,z)
 local ok,reason=M.ValidateWaypoint(config,state,target)
 if not ok then return nil,reason end
 return target
end
function M.RouteNodes(config,from,target)
 local ax,_,az=pos(from);local bx,_,bz=pos(target)
 if not ax or not bx then return {}end
 local a=config.RegionAt(vector(ax,0,az));local b=config.RegionAt(vector(bx,0,bz))
 if a and b and a.Id~=b.Id and config.Gate and pos(config.Gate.Center)then return {from,config.Gate.Center,target}end
 return {from,target}
end
return M
