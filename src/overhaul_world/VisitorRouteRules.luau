--!nonstrict
-- Pure route timing for cosmetic R15 visitors; not an economy simulator.
local Rules={}
local function xyz(p) return p.X,p.Y,p.Z end
local function vec(x,y,z)
	if Vector3~=nil then return Vector3.new(x,y,z) end
	return {X=x,Y=y,Z=z}
end
local function len(a,b)
	local ax,ay,az=xyz(a);local bx,by,bz=xyz(b)
	return math.sqrt((ax-bx)^2+(ay-by)^2+(az-bz)^2)
end
local function lerp(a,b,t) return vec(a.X+(b.X-a.X)*t,a.Y+(b.Y-a.Y)*t,a.Z+(b.Z-a.Z)*t) end
function Rules.VisibleCount(target,mobile,near)
	if not near then return 0 end
	local n=tonumber(target) or 0;if n~=n or n==math.huge or n==-math.huge then return 0 end
	return math.clamp(math.floor(n),0,mobile and 6 or 8)
end
function Rules.Build(points,speed)
	if type(points)~="table" or #points<2 then return nil end
	speed=math.clamp(tonumber(speed) or 3.1,2.2,4.5)
	local segments={};local t=0
	for i=2,#points do
		local a,b=points[i-1],points[i]
		local d=len(a.Position,b.Position)
		if d>.01 then
			local duration=d/speed;segments[#segments+1]={Start=t,End=t+duration,A=a.Position,B=b.Position,Walking=true};t+=duration
		end
		if b.Inspect==true then
			local duration=math.clamp(tonumber(b.Dwell) or 3.0,1.2,5.0)
			segments[#segments+1]={Start=t,End=t+duration,A=b.Position,B=b.Position,Walking=false,Inspect=true,LookAt=b.LookAt,Species=b.Species,InspectKey=b.InspectKey};t+=duration
		end
	end
	return t>0 and {Segments=segments,Duration=t,Speed=speed} or nil
end
function Rules.Sample(route,time)
	if not route or route.Duration<=0 then return nil end
	local t=math.max(0,tonumber(time) or 0)%route.Duration
	-- Build emits monotonically increasing End values. Preserve the
	-- original first inclusive endpoint at an exact segment boundary.
	local segments=route.Segments
	local low,high=1,#segments
	while low<high do
		local middle=math.floor((low+high)*.5)
		if t<=segments[middle].End then high=middle else low=middle+1 end
	end
	local s=segments[low]
	if s and t<=s.End then
		local pct=math.clamp((t-s.Start)/math.max(.001,s.End-s.Start),0,1)
		local pos=lerp(s.A,s.B,pct)
		local look=s.LookAt or s.B
		if s.Walking then
			look=vec(pos.X+s.B.X-s.A.X,pos.Y,pos.Z+s.B.Z-s.A.Z)
		end
		return {Position=pos,LookAt=look,Walking=s.Walking,Inspect=s.Inspect==true,Species=s.Species,InspectKey=s.InspectKey,SegmentProgress=pct}
	end
	return nil
end
return Rules
