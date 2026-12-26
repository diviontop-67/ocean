--!nonstrict
-- Shared cosmetic timeline values, pure and deterministic. Presentation has
-- no control authority and never invents a hit or time window.
local Vfx={}
function Vfx.Sample(kind,phase,u,reduced)
	u=math.clamp(type(u)=="number" and u==u and u or 0,0,1)
	local fade=1-u;local scale=(reduced and .75 or 1)
	if phase=="Charge" then
		return {Radius=(1.1-.72*u)*scale,Opacity=.32+.5*u,Width=.08,Glints=0,Travel=0}
	end
	if phase=="Miss" then return {Radius=(.22+.55*u)*scale,Opacity=.40*fade,Width=.055,Glints=1,Travel=0} end
	if kind=="Bubble" then return {Radius=(.35+1.05*u)*scale,Opacity=.82*fade,Width=.08,Glints=reduced and 2 or 4,Travel=math.min(1,u*3)}
	elseif kind=="Sonic" then return {Radius=(.45+3.1*u)*scale,Opacity=.74*fade,Width=.095,Glints=reduced and 2 or 5,Travel=u}
	elseif kind=="PaddedTether" then return {Radius=(.3+1.0*u)*scale,Opacity=.75*fade,Width=.075,Glints=reduced and 1 or 3,Travel=u}
	elseif kind=="Arc" then return {Radius=(.24+.58*u)*scale,Opacity=.68*fade,Width=.065,Glints=reduced and 1 or 3,Travel=u}
	end
	return {Radius=(.3+.75*u)*scale,Opacity=.55*fade,Width=.06,Glints=2,Travel=u}
end
function Vfx.GuidanceScale(enabled)
	-- Cosmetic only. Never consumed by CaptureRules.InVolume or any server
	-- authority. The dashed outer guide is deliberately distinct from hit area.
	return enabled==true and 1.12 or 1
end
return Vfx
