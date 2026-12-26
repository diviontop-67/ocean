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
	local k=math.clamp(tonumber(intensity) or 0,0,1)
	local weather=1
	if eventKind=="Stormfront" then weather=1-.62*k elseif eventKind=="SiltBloom" then weather=1-.72*k elseif eventKind=="Whirlpool" then weather=1-.12*k end
	return math.clamp((.25+.75*light)*math.exp(-depth/26)*weather,0,1)
end
function O.CausticTransmission(depth,sunElevation,eventKind,intensity)
	if not finite(depth) or depth>=55 then return 0 end
	return O.LightTransmission(depth,sunElevation,eventKind,intensity)*math.clamp(1-depth/55,0,1)^.78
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
return O
