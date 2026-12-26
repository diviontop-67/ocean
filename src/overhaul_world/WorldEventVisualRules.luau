--!nonstrict
-- Pure presentation descriptor validation. Server phases/current/damage remain
-- authoritative. A local visual may fade, never create or advance gameplay event.
local R={}
local kinds={Stormfront=true,Whirlpool=true,SiltBloom=true}
local phases={Idle=true,Warning=true,Active=true,Ended=true}
local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function xyz(v)
	local ok,x,y,z=pcall(function()return v.X,v.Y,v.Z end)
	if ok and finite(x) and finite(y) and finite(z) then return x,y,z end
	return nil
end
function R.Validate(dto,session,previousRevision)
	if type(dto)~="table" or type(session)~="string" or session=="" or dto.WorldSessionId~=session then return false,"SessionMismatch" end
	local rev=dto.Revision;if not finite(rev) or rev<0 or rev%1~=0 or rev<(previousRevision or -1) then return false,"StaleRevision" end
	if not phases[dto.Phase] then return false,"InvalidPhase" end
	if dto.Phase=="Idle" then return true end
	if type(dto.EventId)~="string" or dto.EventId=="" or not kinds[dto.Kind] then return false,"InvalidEvent" end
	if not (dto.RegionId=="StormglassBasin" and dto.WaterType=="Freshwater" or dto.RegionId=="SaltglassReach" and dto.WaterType=="Saltwater") then return false,"InvalidRegion" end
	if xyz(dto.Center)==nil or not finite(dto.Radius) or dto.Radius<10 or dto.Radius>120 then return false,"InvalidGeometry" end
	if not finite(dto.WarningAt) or not finite(dto.StartsAt) or not finite(dto.EndsAt) or dto.WarningAt>dto.StartsAt or dto.StartsAt>=dto.EndsAt or dto.EndsAt-dto.StartsAt>120 then return false,"InvalidTime" end
	if not finite(dto.DepthMin) or not finite(dto.DepthMax) or dto.DepthMin>=dto.DepthMax or dto.DepthMin< -145 or dto.DepthMax>0 then return false,"InvalidDepth" end
	if dto.Phase=="Ended" and (not finite(dto.FadeEndsAt) or dto.FadeEndsAt<dto.EndsAt or dto.FadeEndsAt-dto.EndsAt>15) then return false,"InvalidFade" end
	if dto.Direction~=nil then
		local x,y,z=xyz(dto.Direction);if x==nil or math.sqrt(x*x+z*z)<.05 or math.abs(y)>.2 then return false,"InvalidDirection" end
	end
	return true
end
function R.Phase(dto,now)
	if not dto or not finite(now) then return "Hidden",0 end
	if dto.Phase=="Warning" and now>=dto.WarningAt-.5 and now<dto.StartsAt+1.5 then return "Warning",1 end
	if dto.Phase=="Active" and now>=dto.StartsAt-.25 and now<dto.EndsAt then return "Active",1 end
	if dto.Phase=="Ended" and now>=dto.EndsAt-.6 and now<(dto.FadeEndsAt or dto.EndsAt) then
		return "Ended",math.clamp((dto.FadeEndsAt-now)/math.max(.01,dto.FadeEndsAt-dto.EndsAt),0,1)
	end
	return "Hidden",0
end
-- Surface weather is cosmetic horizontal coverage from the same accepted
-- descriptor and clock. Do not extend submarine current/damage outside the
-- actual underwater event cylinder. Feather only the visible sky/water edge.
function R.SurfaceStorm(dto,now,position,regionId)
	local phase,fade=R.Phase(dto,now)
	if not dto or dto.Kind~="Stormfront"or dto.RegionId~=regionId or phase=="Hidden"then return 0 end
	local x,_,z=xyz(position);local cx,_y,cz=xyz(dto.Center)
	if not x or not cx or not finite(dto.Radius) or dto.Radius<=0 then return 0 end
	local d=math.sqrt((x-cx)^2+(z-cz)^2)
	local t=math.clamp((dto.Radius+18-d)/36,0,1)
	local coverage=t*t*(3-2*t);local radial=math.clamp(1-d/dto.Radius,0,1)
	local strength=1
	if phase=="Warning" then strength=.45*math.clamp((now-dto.WarningAt)/math.max(1,dto.StartsAt-dto.WarningAt),0,1)
	elseif phase=="Active"then strength=.45+.55*math.clamp((now-dto.StartsAt)/4,0,1)
	elseif phase=="Ended"then strength=fade end
	return math.clamp(coverage*(.58+.42*radial)*strength,0,1)
end
function R.Sample(dto,now,cameraPosition,regionId)
	local phase,fade=R.Phase(dto,now)
	if phase=="Hidden" or not dto or regionId~=dto.RegionId then return {Phase="Hidden",Fade=0,Intensity=0,Visible=false,Inside=false} end
	local x,y,z=xyz(cameraPosition);local cx,_,cz=xyz(dto.Center)
	if not x or not cx then return {Phase="Hidden",Fade=0,Intensity=0,Visible=false,Inside=false} end
	local d=math.sqrt((x-cx)^2+(z-cz)^2)
	local depthInside=y>=dto.DepthMin and y<=dto.DepthMax
	local inside=d<dto.Radius and depthInside
	local radial=math.clamp(1-d/math.max(1,dto.Radius),0,1)
	local intensity=phase=="Active" and inside and fade*(.35+.65*radial) or 0
	return {Phase=phase,Fade=fade,Distance=d,Intensity=intensity,Visible=d<=dto.Radius+115 and y>=dto.DepthMin-10,Inside=inside,NearSurface=y>-12,
		SurfaceStorm=R.SurfaceStorm(dto,now,cameraPosition,regionId),SurfaceDirection=dto.Kind=="Stormfront"and dto.Direction or nil}
end
function R.Budget(mobile)
	return mobile and {Rings=14,Surface=18,Motes=14,Clouds=5} or {Rings=24,Surface=32,Motes=30,Clouds=9}
end
return R
