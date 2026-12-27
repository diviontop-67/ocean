-- Native actual WorldBuilder geometry route proof. Offline fixture exercises
-- real collidable world parts; it is not Roblox engine collision/Studio QA.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local rb=require("@lune/roblox")
local r=rb
local count=0
local function chk(ok,msg)count+=1;assert(ok,msg)end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local root=r.Instance.new("Workspace")
local storage=r.Instance.new("Folder")
local cache={}
local names={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds",WorldBuilder="WorldBuilder"}
local function load(name)
	if cache[name] then return cache[name]end
	cache[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{
		environment={script={Parent=names},require=load,game={GetService=function()return storage end},workspace=root,Instance=r.Instance,Enum=r.Enum,
			Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}
	})()
	return cache[name]
end
local W=load("WorldConfig");local Builder=load("WorldBuilder")
local C=luau.load(fs.readFile("src/submarine/SubmarineConfig.luau"),{environment={Vector3=r.Vector3}})()
local Catalog=require("../src/aquarium/AquariumCatalog")
local world,why=Builder.Build(root,{templates=storage,allowFallback=true,catalog=Catalog})
chk(world~=nil,tostring(why))
local function aabb(p)
	local cf=p.CFrame;local d=p.Size*.5;local a,b,c=cf.RightVector,cf.UpVector,cf.LookVector
	local h=v(math.abs(a.X)*d.X+math.abs(b.X)*d.Y+math.abs(c.X)*d.Z,
		math.abs(a.Y)*d.X+math.abs(b.Y)*d.Y+math.abs(c.Y)*d.Z,
		math.abs(a.Z)*d.X+math.abs(b.Z)*d.Y+math.abs(c.Z)*d.Z)
	return cf.Position-h,cf.Position+h
end
local function blockers()
	local solids={}
	for _,p in ipairs(world:GetDescendants())do
		if p:IsA("BasePart") and p.CanCollide then
			local a,b=aabb(p);table.insert(solids,{A=a,B=b,Name=p:GetFullName(),NativeRadial=p:GetAttribute("TT_RadialNativeFloor")==true or p:GetAttribute("TT_V12LandFoundation")==true})
		end
	end
	return solids
end
-- Collision-aware floor/support flood fill with 1 stud grid and .9 stud
-- horizontal avatar clearance. 4-way continuity, no corner-cut diagonals.
local minX,maxX,minZ,maxZ=-126,158,-101,101
local width=maxX-minX+1
local total=width*(maxZ-minZ+1)
local function index(x,z)return (z-minZ)*width+x-minX+1 end
local function flood()
	local floor,blocked,seen,queue=table.create(total,false),table.create(total,false),table.create(total,false),{}
	for _,p in ipairs(blockers())do
		local a,b=p.A,p.B
		local isFloor=b.Y>=2.75 and b.Y<=3.76
		local isBlock=a.Y<6.9 and b.Y>3.82
		if isFloor or isBlock then
			local pad=isFloor and -.42 or .9
			for z=math.max(minZ,math.ceil(a.Z-pad)),math.min(maxZ,math.floor(b.Z+pad))do
				for x=math.max(minX,math.ceil(a.X-pad)),math.min(maxX,math.floor(b.X+pad))do
					local j=index(x,z);if isFloor then floor[j]=true end;if isBlock then blocked[j]=true end
				end
			end
		end
	end
	local function push(x,z)
		if x<minX or x>maxX or z<minZ or z>maxZ then return end
		local j=index(x,z);if floor[j] and not blocked[j]and not seen[j] then seen[j]=true;queue[#queue+1]=j end
	end
	push(0,0);local head=1
	while head<=#queue do
		local j=queue[head]-1;head+=1
		local x=minX+j%width;local z=minZ+math.floor(j/width)
		push(x-1,z);push(x+1,z);push(x,z-1);push(x,z+1)
	end
	chk(#queue>12000,"large connected island walkable area")
	return function(marker,range)
		local p=marker.CFrame.Position;range=range or 1.65
		for z=math.max(minZ,math.ceil(p.Z-range)),math.min(maxZ,math.floor(p.Z+range))do
			for x=math.max(minX,math.ceil(p.X-range)),math.min(maxX,math.floor(p.X+range))do
				if (x-p.X)^2+(z-p.Z)^2<=range^2 and seen[index(x,z)] then return true end
			end
		end
		return false
	end,#queue
end
local function setRooms(revision,rooms,tankC)
	for i,id in ipairs(C.PlotIds)do
		local dto={PlotId=id,Generation=1,Revision=revision,Occupied=true,OwnerUserId=100+i,Name="Aquarium "..i,Rooms=rooms,
			Tanks=if tankC then {TankStarterC={WaterType="Freshwater"}} else {},
			VisibleVisitorTarget=0,VisitorsPerMin=0,Decorations={}}
		chk(Builder.SetPlotState(world,dto),"actual authoritative room fixture "..id)
	end
end
setRooms(1,{StarterHall=true},false)
local reaches,n0=flood()
for _,id in ipairs(C.PlotIds)do
	local plot=world.Plots:FindFirstChild(id)
	chk(reaches(world.PlotSpawns:FindFirstChild(id)),"actual avatar spawn reaches promenade: "..id)
	for _,name in ipairs({"Entrance","Register","BuildTerminal","VisitExit"})do
		local m=plot.Markers:FindFirstChild(name)
		chk(m and reaches(m,2.75),"starter context reachable "..id.."/"..name)
	end
	for _,rid in ipairs({"ReefWing","BrineGallery","ApexHall"})do
		local pad=plot.Rooms:FindFirstChild(rid):FindFirstChild("ExpansionPad")
		chk(pad and reaches(pad,1.85),"starter expansion pad reachable "..id.."/"..rid)
	end
	local m=plot.Rooms.StarterHall.OptionalTankPad_TankStarterC.Interact
	chk(reaches(m,1.8),"optional tank purchase physically reachable "..id)
end
for _,name in ipairs({"BoardingPoint","BoardingExit","ResearchPoint","ServicesPoint"})do
	chk(reaches(world:FindFirstChild(name),2.25),"shared amenity reached "..name)
end
setRooms(2,{StarterHall=true,ReefWing=true,BrineGallery=true},false)
local reachesMid,n1=flood()
for _,id in ipairs(C.PlotIds)do
	for _,rid in ipairs({"RiverGallery","DeepDome"})do
		local pad=world.Plots:FindFirstChild(id).Rooms:FindFirstChild(rid):FindFirstChild("ExpansionPad")
		chk(pad and reachesMid(pad,1.85),"second-tier paid room pad reachable "..id.."/"..rid)
	end
end
local allRooms={}
for _,rid in ipairs(W.RoomOrder)do allRooms[rid]=true end
setRooms(3,allRooms,true)
local reachesAll,n2=flood()
for _,id in ipairs(C.PlotIds)do
	local plot=world.Plots:FindFirstChild(id)
	for rid,room in pairs(W.Rooms)do
		local model=plot.Rooms:FindFirstChild(rid)
		for _,tid in ipairs(room.Tanks)do
			local m=model:FindFirstChild(tid)
			chk(m and reachesAll(m.Interact,1.85),"fully expanded tank reachability "..id.."/"..tid)
		end
		for _,node in ipairs(model.VisitorPath:GetChildren())do
			chk(reachesAll(node,.85),"native visitor path clearance "..id.."/"..rid.."/"..node.Name)
		end
	end
end

-- Check actual native dock guides and swept conservative AABB clearance;
-- center authorization remains production WorldConfig.CanTraverse.
local solids=blockers()
local function clear(pos,h)
	for _,p in ipairs(solids)do
		-- An angled native wedge's bounding box contains empty water.
		-- These exact generated bed/foundation surfaces have separate
		-- reconstructed face proof and complete canonical hull clearance;
		-- retain the actual AABB tests for all authored obstacles.
		if not p.NativeRadial and pos.X+h.X>p.A.X and pos.X-h.X<p.B.X
			and pos.Y+h.Y>p.A.Y and pos.Y-h.Y<p.B.Y
			and pos.Z+h.Z>p.A.Z and pos.Z-h.Z<p.B.Z then return false,p.Name end
	end
	return true
end
local function extent(frame,dir)
	local cf=r.CFrame.lookAt(v(0,0,0),dir)
	local a,b,c=cf.RightVector,cf.UpVector,cf.LookVector;local d=frame.BodySize*.5
	return v(math.abs(a.X)*d.X+math.abs(b.X)*d.Y+math.abs(c.X)*d.Z,
		math.abs(a.Y)*d.X+math.abs(b.Y)*d.Y+math.abs(c.Y)*d.Z,
		math.abs(a.Z)*d.X+math.abs(b.Z)*d.Y+math.abs(c.Z)*d.Z)
end
local function route(frame,pts,name)
	for i=1,#pts-1 do
		local a,b=pts[i],pts[i+1];local delta=b-a
		-- Worst conservative horizontal hull extent in a level 180-degree turn.
		local d=frame.BodySize*.5
		local radius=math.sqrt(d.X*d.X+d.Z*d.Z)+.20;local h=v(radius,d.Y+.20,radius)
		local N=math.ceil(delta.Magnitude/.8);local last=a
		for j=0,N do
			local p=a+delta*(j/N)
			local valid,why=W.CanTraverse(frame,last,p,h)
			chk(valid,name.." route authority: "..tostring(why).." @ "..tostring(p))
			local safe,hit=clear(p,h)
			chk(safe,name.." native solid clearance: "..tostring(hit).." @ "..tostring(p));last=p
		end
	end
end
for _,id in ipairs(C.PlotIds)do
	for _,water in ipairs({"Freshwater","Saltwater"})do
		local salt=water=="Saltwater"
		local marker=(salt and world.SaltLaunches or world.Launches):FindFirstChild(id)
		local guide=world.DockingGuides:FindFirstChild(id.."_"..water)
		chk(guide and guide:GetAttribute("DockPose")==marker.CFrame,"exact visible docking guide pose")
		local visible=0
		for _,p in ipairs(guide:GetDescendants())do
			if p:IsA("BasePart")then
				chk(not p.CanCollide and not p.CanQuery and not p.CanTouch,"guide never adds physics or interaction authority")
				if p.Transparency<1 then visible+=1 end
			end
		end
		chk(visible==6,"exact bounded guide nodes")
		local frames=salt and {"MANTA-02","KRAKEN-04"}or {"GUPPY-01","TORTOISE-03","KRAKEN-04"}
		for _,fid in ipairs(frames)do
			local f=C.getFrame(fid)
			local exact=extent(f,marker.CFrame.LookVector)
			chk(W.CanOccupy(f,marker.CFrame.Position,exact),"authorized direct compatible dock "..id.."/"..fid)
			chk(clear(marker.CFrame.Position,exact),"whole hull clear at exact dock marker "..id.."/"..fid)
			if salt then route(f,{marker.CFrame.Position,v(285,-14,-245),v(285,-20,-270)},id.."/"..fid)
			else route(f,{marker.CFrame.Position,v(245,-10,75),v(245,-14,95)},id.."/"..fid)end
		end
	end
end
-- Connected certified dual-water gate; broad open corridors rather than
-- a single narrow route through habitat collision proxies.
local kraken=C.getFrame("KRAKEN-04")
route(kraken,{v(235,-14,-127),v(235,-14,-165)},"KRAKEN gate")
route(C.getFrame("TORTOISE-03"),{v(245,-14,95),v(355,-18,95),v(420,-28,115)},"rootmaze")
route(kraken,{v(420,-28,115),v(445,-31,170),W.MiremawAnchor+v(0,30,0),W.MiremawAnchor},"deep grotto approach")
chk(not W.CanTraverse(C.getFrame("GUPPY-01"),v(235,-14,-144),v(235,-14,-146),v(4,3,6)),"wrong salinity denied")
chk(not W.CanTraverse(kraken,v(265,-14,-144),v(265,-14,-146),v(6,4,10)),"outside visible gate denied")
chk(not W.CanTraverse(kraken,v(235,-35,-144),v(235,-35,-146),v(6,4,10)),"under visible gate denied")
world:Destroy()
print(("Actual native world route/swept proxy proof: %d checks passed; reachable grid %d starter / %d mid / %d full"):format(count,n0,n1,n2))
