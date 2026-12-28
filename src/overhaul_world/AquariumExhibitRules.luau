--!nonstrict
-- Pure exhibit geometry fit. Actual source mesh +X nose, +Y up.
local Rules={}
local function finite(x)return type(x)=="number" and x==x and x~=math.huge and x~=-math.huge end
local function component(v,key) local ok,x=pcall(function()return v[key]end);return ok and finite(x) and x or nil end
local sizeMultipliers={Small=.78,Standard=1,Medium=1,Large=1.18,Apex=1}
function Rules.Fit(body,tank,species,sizeClass,expandedApex)
	local lx=component(body,"X");local ly=component(body,"Y");local lz=component(body,"Z")
	local tx=component(tank,"X");local ty=component(tank,"Y");local tz=component(tank,"Z")
	if not lx or not ly or not lz or not tx or not ty or not tz or math.min(lx,ly,lz,tx,ty,tz)<=0 then return nil end
	local boss=string.upper(tostring(species))=="MIREMAW"
 -- This larger authored wet prism is an explicit unified-only visual
 -- option; neither a legacy tank nor an approximate marker may opt in.
 if expandedApex==true and(not boss or math.abs(tx-20)>.03 or math.abs(ty-11)>.03 or math.abs(tz-28.8)>.03)then return nil end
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
		if expandedApex==true then
   -- Actual current continuous weighted giant three-LOD proof supports
   -- this wider/longer/gentle vertical swim, all-axis mesh margins positive.
   -- No encounter, steering or gameplay authority is changed.
   rx=math.max(0,math.min(3.15,tx*.5-xExtent-1.10))
   rz=math.max(0,math.min(1.2,tz*.5-zExtent-1.05))
   ry=math.max(0,math.min(.84,ty*.5-H*.585-.35))
  else
   rx=math.max(0,math.min(2.8,tx*.5-xExtent-1.10))
   rz=math.max(0,math.min(.85,tz*.5-zExtent-1.05))
   ry=math.max(0,math.min(.33,ty*.5-H*.5-.55))
  end
	else
		local envelope=math.sqrt(L*L+W*W)*.5
		rx=math.max(0,tx*.5-envelope-.35)
		rz=math.max(0,tz*.5-envelope-.35)
		ry=math.max(0,math.min(.36,ty*.5-H*.5-.35))
	end
	return {Scale=scale,Length=L,Height=H,Width=W,RadiusX=rx,RadiusZ=rz,RadiusY=ry,Boss=boss,HalfX=tx*.5,HalfY=ty*.5,HalfZ=tz*.5}
end
-- Independent fish occupy exclusive real wet cells. The seven existing
-- approved ordinary families had continuous weighted source mesh bounds:
-- horizontal radius <= .54577*rest length, vertical half <= .62241*rest
-- height (including source phase/interpolation pad, all 21 near/far LODs).
-- Keep generous separate horizontal/vertical pads so a slender fish does
-- not become needlessly tiny merely because its tank has two depth levels.
-- Other non-admitted art uses the conservative sphere, not guessed ratios.
local certified={PEBBLEFIN=true,DARTFIN=true,BRISTLEBACK=true,NEEDLEFIN=true,ANCHORJAW=true,GLOWGILL=true,ZEBRAANGELFISH=true}
function Rules.CellFit(body,tank,species,sizeClass,cell)
 local fit=Rules.Fit(body,tank,species,sizeClass)
 if not fit or fit.Boss then return nil end
 local x,y,z=component(cell,"X"),component(cell,"Y"),component(cell,"Z")
 if not x or not y or not z or math.min(x,y,z)<=.24 then return nil end
 local radius=math.max(fit.Length*.74,math.sqrt(fit.Length^2+fit.Width^2+fit.Height^2)*.60)
 local horizontal,vertical=radius,radius
 if certified[species]then
  horizontal=math.max(fit.Length*.58,math.sqrt(fit.Length^2+fit.Width^2)*.56)
  vertical=fit.Height*.68
 end
 local halfX,halfY,halfZ=x*.5,y*.5,z*.5
 local factor=math.min(1,(halfX-.12)/horizontal,(halfY-.12)/vertical,(halfZ-.12)/horizontal)
 -- Keep visibly distinct size classes even when one limiting axis gives
 -- the same maximum diameter to two members of the same actual species.
 factor*=if sizeClass=='Small'then .93 elseif sizeClass=='Standard'then .97 else 1
 if not finite(factor)or factor<=0 then return nil end
 horizontal*=factor;vertical*=factor
 for _,k in ipairs({"Scale","Length","Height","Width"})do fit[k]*=factor end
 fit.RadiusX=math.max(0,math.min(fit.RadiusX*factor,halfX-horizontal-.10))
 fit.RadiusY=math.max(0,math.min(fit.RadiusY*factor,halfY-vertical-.10))
 fit.RadiusZ=math.max(0,math.min(fit.RadiusZ*factor,halfZ-horizontal-.10))
 fit.HalfX,fit.HalfY,fit.HalfZ=halfX,halfY,halfZ
 fit.BoundHorizontal=horizontal;fit.BoundVertical=vertical
 fit.BoundRadius=math.sqrt(horizontal^2+vertical^2)
 return fit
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
	if fit.BoundHorizontal and fit.BoundVertical then
  local h,v=fit.BoundHorizontal,fit.BoundVertical
  return math.abs(pose.X)+h<=fit.HalfX and math.abs(pose.Y)+v<=fit.HalfY and math.abs(pose.Z)+h<=fit.HalfZ
 end
 local hx=math.abs(pose.HeadingX)*fit.Length*.5+math.abs(pose.HeadingZ)*fit.Width*.5
	local hz=math.abs(pose.HeadingZ)*fit.Length*.5+math.abs(pose.HeadingX)*fit.Width*.5
	return math.abs(pose.X)+hx<=fit.HalfX and math.abs(pose.Z)+hz<=fit.HalfZ and math.abs(pose.Y)+fit.Height*.5<=fit.HalfY
end
return Rules
