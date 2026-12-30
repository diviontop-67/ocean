--!nonstrict
-- Stylized physically meaningful sunlight direction and depth-dependent
-- attenuation. Visual only; no submarine physics/capture authority.
local O={}
local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function v(x,y,z)
	if Vector3~=nil then return Vector3.new(x,y,z) end
	return {X=x,Y=y,Z=z}
end
function O.RefractedSunDirection(sun)
	local ok,x,y,z=pcall(function()return sun.X,sun.Y,sun.Z end)
	if not ok or not finite(x) or not finite(y) or not finite(z) then return nil end
	local len=math.sqrt(x*x+y*y+z*z);if len<1e-6 then return nil end
	x/=len;y/=len;z/=len
	if y<=.035 then return nil end
	-- Incident light from the sun enters air->water; stylised Snell refraction
	-- uses n_air/n_water≈.75 and always points down into water.
	local hx,hz=-.75*x,-.75*z;local hy=-math.sqrt(math.max(0,1-hx*hx-hz*hz))
	return v(hx,hy,hz),math.clamp(y,0,1)
end
function O.LightTransmission(depth,sunElevation,eventKind,intensity)
	if not finite(depth) or not finite(sunElevation) then return 0 end
	depth=math.max(0,depth);local light=math.clamp(sunElevation,0,1)
	if light<=.035 then return 0 end
	local numeric=tonumber(intensity);local k=math.clamp(finite(numeric) and numeric or 0,0,1)
	local weather=1
	if eventKind=="Stormfront" then weather=1-.62*k elseif eventKind=="SiltBloom" then weather=1-.72*k elseif eventKind=="Whirlpool" then weather=1-.12*k end
	return math.clamp((.25+.75*light)*math.exp(-depth/26)*weather,0,1)
end
function O.CausticTransmission(depth,sunElevation,eventKind,intensity)
	if not finite(depth) or depth>=55 then return 0 end
	return O.LightTransmission(depth,sunElevation,eventKind,intensity)*math.clamp(1-depth/55,0,1)^.78
end
-- Camera-only depth appearance. No custom shader, shared illumination or
-- collision/game state is inferred from this artistic attenuation curve.
local function smooth(x)x=math.clamp(x,0,1);return x*x*(3-2*x)end
function O.DepthPresentation(depth,sunElevation,eventKind,intensity,mobile,reduced)
 if not finite(depth) or not finite(sunElevation) then return nil end
 depth=math.max(0,depth)
 -- Solar reach softly disappears between 40 and 65 studs. No diffuse
 -- daylight survives the true dark layer; authored lamps/emissive surfaces
 -- remain independent. A faint cool silhouette floor preserves orientation.
 local sunlight=O.LightTransmission(depth,sunElevation,eventKind,intensity)*(1-smooth((depth-40)/25))
 local dark=math.max(1-sunlight,smooth((depth-8)/57))
 local gain=math.clamp(1-dark,0,1)
 local glow=smooth((depth-20)/45)
 return {
  Sunlight=sunlight,Darkness=dark,DiffuseFactor=.025+.70*sunlight,SpecularFactor=.085+.70*sunlight,
  FogDistance=.34+.66*gain,FogStart=1.7+3.3*gain,DensityAdd=.16*dark,HazeAdd=.64*dark,
  GradeBrightness=-.045*dark,GradeContrast=.035+.075*dark,
  BloomIntensity=glow*(mobile and .10 or .23)*(reduced and .78 or 1),
  BloomSize=mobile and 14 or 22,BloomThreshold=1.18-.26*glow,
 }
end
-- Particulate light response, not additive emissive fog. Reallocate the
-- existing live-particle budget in silt, never grow the total emission rate.
function O.ParticleMediumProfile(depth,eventKind,intensity,mobile,reduced)
 if not finite(depth)then return nil end
 local dark=smooth((depth-10)/55)
 local numeric=tonumber(intensity);local silt=if eventKind=="SiltBloom"then math.clamp(finite(numeric)and numeric or 0,0,1)else 0
 local quiet=reduced and .5 or 1
 local shift=(mobile and .50 or 1.15)*silt
 return {MoteRate=((mobile and 2.1 or 4.4)+shift)*quiet,
  BubbleRate=((mobile and 1.1 or 2.7)-shift)*quiet,
  MoteInfluence=.25+.56*dark,BubbleInfluence=.25+.40*dark,
  MoteEmission=.16-.13*dark,BubbleEmission=.16-.10*dark}
end
-- Two anchored counterflow caustic phases. Advance the same shared phase
-- across adjacent verified cards; changing ReducedMotion changes velocity,
-- never rephases the pattern from wall-clock time.
function O.AdvanceCausticPhase(prior,now,reduced)
 if not finite(now) then return prior end
 local speed=reduced and .06 or .32
 local p=prior
 if not p or not finite(p.At) or not finite(p.CoarseU) or not finite(p.CoarseV) or not finite(p.FineU) or not finite(p.FineV) then
  return {At=now,CoarseU=(now*speed)%15,CoarseV=(now*speed*.63)%15,FineU=(-now*speed*.47)%21,FineV=(now*speed*.30)%21}
 end
 local dt=math.clamp(now-p.At,0,.5)
 return {At=now,CoarseU=(p.CoarseU+dt*speed)%15,CoarseV=(p.CoarseV+dt*speed*.63)%15,
  FineU=(p.FineU-dt*speed*.47)%21,FineV=(p.FineV+dt*speed*.30)%21}
end
-- Approximate water/air Schlick Fresnel. No shader or mirror pass:
-- drive only local visual alpha; shared collision and water stay untouched.
function O.SurfaceProfile(viewY,storm,underwater)
 local mu=math.clamp(finite(viewY) and math.abs(viewY)or 0,0,1)
 local severity=math.clamp(finite(storm) and storm or 0,0,1)
 local fresnel=.0204+.9796*(1-mu)^5
 local modifier=math.clamp(.82-.49*fresnel-.19*severity,.16,.86)
 if underwater then modifier=math.clamp(.64-.31*fresnel-.15*severity,.18,.76)end
 return {Fresnel=fresnel,Modifier=modifier,ColorTransparency=math.clamp(.30+.19*mu-.21*severity,.07,.55),HighlightTransparency=math.clamp(.53+.14*mu-.18*severity,.30,.72)}
end
-- Waterline intersection with the actual authored 64-sided irregular island
-- mesh (StormglassIslandBase source ring 0->1; Blender XY becomes Roblox X,-Z).
-- These are visual-only foam positions, never gameplay boundary data.
function O.ShorePoint(i,groundY)
 if not finite(i)or not finite(groundY) then return nil end
 local a=i%64*math.pi*2/64
 local c,s=math.cos(a),math.sin(a)
 local function signed(q)return (q<0 and -1 or 1)*math.abs(q)^.48 end
 local jitter=1+.012*math.sin(a*7)+.008*math.cos(a*11)
 local dz=.03*math.sin(a*9)
 local f=.92+.07*math.clamp((-groundY+4.5-dz)/2.9,0,1)
 return v(136*signed(c)*f*jitter,.047,-110*signed(s)*f*jitter)
end
-- Exact horizontal point-to-perimeter distance for a convex water tile.
-- Works for either winding and triangular/wedge faces. No AABB overreach
-- when a storm is near the missing portion of a triangular segment.
function O.NearestXZ(vertices,x,z)
 if not finite(x) or not finite(z) or type(vertices)~="table"or #vertices<3 or #vertices>4 then return nil end
 local px,pz,d2=nil,nil,math.huge;local inside=false
 for i,a in ipairs(vertices)do
  local b=vertices[i%#vertices+1];local ax,az,bx,bz=a.X,a.Z,b.X,b.Z
  if not finite(ax)or not finite(az)or not finite(bx)or not finite(bz)then return nil end
  local dx,dz=bx-ax,bz-az;local length=dx*dx+dz*dz
  if length<1e-8 then return nil end
  local t=math.clamp(((x-ax)*dx+(z-az)*dz)/length,0,1)
  local qx,qz=ax+dx*t,az+dz*t;local d=(x-qx)^2+(z-qz)^2
  if d<d2 then d2,px,pz=d,qx,qz end
  if (az>z)~=(bz>z) and x<(bx-ax)*(z-az)/(bz-az)+ax then inside=not inside end
 end
 if inside or d2<1e-10 then return x,z,0 end
 return px,pz,d2
end
-- Native face mapping expressed as two U/V unit axes in the actual part
-- CFrame and a face corner origin. All water planes are horizontal. The
-- exact native texture UV orientation remains a Studio texture-grid check;
-- this function keeps the same world clock and absolute world-axis origin
-- across neighboring planes even when their local axes are reversed.
function O.SurfaceFaceFrame(cf,size,faceName)
 if not cf or not size then return nil end
 local ux,uy,uz,vx,vy,vz
 if faceName=="Top"then ux,uy,uz,vx,vy,vz=1,0,0,0,0,1
 elseif faceName=="Bottom"then ux,uy,uz,vx,vy,vz=1,0,0,0,0,-1
 elseif faceName=="Left"then ux,uy,uz,vx,vy,vz=0,0,1,0,-1,0
 elseif faceName=="Right"then ux,uy,uz,vx,vy,vz=0,0,-1,0,-1,0
 elseif faceName=="Front"then ux,uy,uz,vx,vy,vz=1,0,0,0,-1,0
 elseif faceName=="Back"then ux,uy,uz,vx,vy,vz=-1,0,0,0,-1,0
 else return nil end
 local u=cf:VectorToWorldSpace(v(ux,uy,uz));local vv=cf:VectorToWorldSpace(v(vx,vy,vz))
 if math.abs(u.Y)>.015 or math.abs(vv.Y)>.015 then return nil end
 local us=math.abs(ux)*size.X+math.abs(uy)*size.Y+math.abs(uz)*size.Z
 local vs=math.abs(vx)*size.X+math.abs(vy)*size.Y+math.abs(vz)*size.Z
 local origin=cf.Position-u*(us*.5)-vv*(vs*.5)
 return {U=u,V=vv,Origin=origin}
end
function O.SurfaceOffsets(frame,travelX,travelZ,tileU,tileV)
 if not frame then return travelX%tileU,travelZ%tileV end
 local u,vv,o=frame.U,frame.V,frame.Origin
 return ((travelX-o.X)*u.X+(travelZ-o.Z)*u.Z)%tileU,((travelX-o.X)*vv.X+(travelZ-o.Z)*vv.Z)%tileV
end

-- Above-water island viewers may see accepted atmospheric weather over the
-- adjoining basin. Never use this presentation helper for swimming, depth,
-- collisions or environmental damage. Underwater still uses exact region.
function O.CameraRegion(config,position)
 local x,y,z=position.X,position.Y,position.Z
 local region=config.RegionAt(v(x,math.min(y,config.WaterlineY),z))
 if region or y<config.WaterlineY then return region end
 if config.IsLand and config.FloorAt and config.IsLand(x,z)and config.FloorAt(x,z)~=nil then return config.Regions.Freshwater end
 return nil
end

return O
