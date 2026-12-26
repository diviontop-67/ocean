--!nonstrict
-- Pure exhibit geometry fit. Actual source mesh +X nose, +Y up.
local Rules={}
local function finite(x)return type(x)=="number" and x==x and x~=math.huge and x~=-math.huge end
local function component(v,key) local ok,x=pcall(function()return v[key]end);return ok and finite(x) and x or nil end
local sizeMultipliers={Small=.78,Standard=1,Medium=1,Large=1.18,Apex=1}
function Rules.Fit(body,tank,species,sizeClass)
	local lx=component(body,"X");local ly=component(body,"Y");local lz=component(body,"Z")
	local tx=component(tank,"X");local ty=component(tank,"Y");local tz=component(tank,"Z")
	if not lx or not ly or not lz or not tx or not ty or not tz or math.min(lx,ly,lz,tx,ty,tz)<=0 then return nil end
	local boss=string.upper(tostring(species))=="MIREMAW"
	local multiplier=sizeMultipliers[sizeClass] or 1
	local scale
	if boss then
		-- Giant natural body stays substantially larger than ordinary specimens;
		-- scene exhibit scale is explicitly different from open-water 60-stud encounter.
		scale=math.min(24/lx,tz*.84/lx,ty*.86/ly,tx*.59/lz)
	else
		local maxLen=math.min(tx*.44,tz*.60)*multiplier
		scale=math.min(maxLen/lx,tz*.64/lx,ty*.47/ly,math.min(tx,tz)*.42/lz)
	end
	if scale<=0 or not finite(scale) then return nil end
	local L,H,W=lx*scale,ly*scale,lz*scale
	local rx,rz,ry
	if boss then
		-- Boss long axis remains aligned along the panoramic long dimension,
		-- with bounded slow yaw, body wave, vertical breathing motion.
		local yaw=.10
		local xExtent=L*.5*math.sin(yaw)+W*.5*math.cos(yaw)
		local zExtent=L*.5*math.cos(yaw)+W*.5*math.sin(yaw)
		rx=math.max(0,math.min(2.8,tx*.5-xExtent-1.10))
		rz=math.max(0,math.min(.85,tz*.5-zExtent-1.05))
		ry=math.max(0,math.min(.33,ty*.5-H*.5-.55))
	else
		local envelope=math.sqrt(L*L+W*W)*.5
		rx=math.max(0,tx*.5-envelope-.35)
		rz=math.max(0,tz*.5-envelope-.35)
		ry=math.max(0,math.min(.36,ty*.5-H*.5-.35))
	end
	return {Scale=scale,Length=L,Height=H,Width=W,RadiusX=rx,RadiusZ=rz,RadiusY=ry,Boss=boss,HalfX=tx*.5,HalfY=ty*.5,HalfZ=tz*.5}
end
function Rules.Sample(fit,t,phase,index,reduced)
	if not fit or not finite(t) then return nil end
	local a=t*(fit.Boss and .19 or .54)+(phase or 0)+(index or 0)*2.094
	local motionScale=reduced and .70 or 1
	local x=fit.RadiusX*math.cos(a)*motionScale
	local z=fit.RadiusZ*math.sin(a)*motionScale
	local y=fit.RadiusY*math.sin(a*.63)
	local headingX,headingZ
	if fit.Boss then
		local yaw=.10*math.sin(a*.73)
		headingX=math.sin(yaw);headingZ=math.cos(yaw)
	else
		headingX=-fit.RadiusX*math.sin(a);headingZ=fit.RadiusZ*math.cos(a)
		if math.abs(headingX)+math.abs(headingZ)<.01 then headingX=1;headingZ=0 end
	end
	local d=math.sqrt(headingX^2+headingZ^2)
	return {X=x,Y=y,Z=z,HeadingX=headingX/d,HeadingZ=headingZ/d}
end
function Rules.Contained(fit,pose)
	if not fit or not pose then return false end
	local hx=math.abs(pose.HeadingX)*fit.Length*.5+math.abs(pose.HeadingZ)*fit.Width*.5
	local hz=math.abs(pose.HeadingZ)*fit.Length*.5+math.abs(pose.HeadingX)*fit.Width*.5
	return math.abs(pose.X)+hx<=fit.HalfX and math.abs(pose.Z)+hz<=fit.HalfZ and math.abs(pose.Y)+fit.Height*.5<=fit.HalfY
end
return Rules
