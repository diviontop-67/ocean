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
return O
