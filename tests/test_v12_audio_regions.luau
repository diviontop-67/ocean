--!nonstrict
-- Actual audio-only classifier, using real native Roblox Instances with
-- exact WorldBuilder room/tank/marker contracts. No live Studio/audio IDs.
local fs=require("@lune/fs")
local roblox=require("@lune/roblox")
local luau=require("@lune/luau")
local V=roblox.Vector3
local C=roblox.CFrame
local cache={}
local services={ReplicatedStorage=roblox.Instance.new("Folder"),CollectionService={AddTag=function()end}}
local root=roblox.Instance.new("Workspace");root.Name="Workspace"
local function load(name)
	if cache[name]then return cache[name]end
	local files={WorldConfig="WorldConfig",WorldOpticsRules="WorldOpticsRules",WorldAmbience="WorldAmbience",WorldBuilder="WorldBuilder",WorldArtBounds="WorldArtBounds",VisualFrustum="VisualFrustum"}
	local env={script={Parent=files},require=load,game={GetService=function(_,s)return services[s]end},workspace=root,
		Instance=roblox.Instance,Enum=roblox.Enum,Vector3=V,Vector2=roblox.Vector2,CFrame=C,Color3=roblox.Color3,UDim=roblox.UDim,UDim2=roblox.UDim2,NumberSequence=roblox.NumberSequence,NumberSequenceKeypoint=roblox.NumberSequenceKeypoint,ColorSequence=roblox.ColorSequence}
	local module=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment=env})();cache[name]=module;return module
end
local W=load("WorldConfig");local A=load("WorldAmbience")
local n=0
local function check(ok,msg)n+=1;assert(ok,msg or "check "..n)end
local function eq(a,b,m)check(a==b,(m or "").." got "..tostring(a).." expected "..tostring(b))end
local function new(class,parent,name)
	local x=roblox.Instance.new(class);x.Name=name;x.Parent=parent;return x
end
local world=new("Model",root,W.WorldModelName);local plots=new("Folder",world,"Plots")
local function actualRoom(pid,rid,unlocked,withTank)
	local plot=plots:FindFirstChild(pid)or new("Model",plots,pid)
	local rooms=plot:FindFirstChild("Rooms")or new("Folder",plot,"Rooms")
	local room=rooms:FindFirstChild(rid)or new("Model",rooms,rid)
	room:SetAttribute("RoomId",rid);room:SetAttribute("Unlocked",unlocked)
	if withTank then local tid=W.Rooms[rid].Tanks[1];local tank=new("Model",room,tid)
	 tank:SetAttribute("RoomId",rid);tank:SetAttribute("TankId",tid);new("Part",tank,"FishBounds")
	end
	return room
end
local function p(pid,rid,y,dx,dz)
	local slot=W.PlotCenters[pid];local r=W.Rooms[rid];local flip=slot.Yaw==180 and -1 or 1
	return slot.Position+V.new((r.Center.X+(dx or 0))*flip,y or 4,(r.Center.Z+(dz or 0))*flip)
end
local function region(p0)return A.AudioRegionAt(p0,world)end
for pid in pairs(W.PlotCenters)do
	for _,rid in ipairs(W.RoomOrder)do
		local pos=p(pid,rid)
		eq(region(pos),"Dock","empty/locked room not imaginary aquarium")
		local rm=actualRoom(pid,rid,false,true)
		eq(region(pos),"Dock","locked even with bogus tank child")
		rm:SetAttribute("Unlocked",true)
		eq(region(pos),"Aquarium","actual unlocked native room and tank, both orientations")
		eq(region(p(pid,rid,W.Rooms[rid].Size.Y+1)),"Dock","camera above actual roof")
		local tank=rm:FindFirstChild(W.Rooms[rid].Tanks[1]);tank.FishBounds:Destroy()
		eq(region(pos),"Dock","late marker missing fails closed")
		new("Part",tank,"FishBounds");eq(region(pos),"Aquarium","replication recovery")
		tank:SetAttribute("RoomId","old");eq(region(pos),"Dock","stale tank mismatched room")
		tank:SetAttribute("RoomId",rid);eq(region(pos),"Aquarium")
		rm:SetAttribute("Unlocked",false);eq(region(pos),"Dock","room lock reverses audio")
	end
end
eq(region(V.new(133,6.5,0)),"Dock")
eq(region(V.new(212,6,0)),"Dock","actual far pontoon")
eq(region(V.new(314,6,116)),"OpenWater","surface beyond harbor")
eq(region(V.new(285,3,-260)),"OpenWater","salt surface")
eq(region(V.new(245,-14,95)),"Freshwater")
eq(region(W.Zones[2].ReferencePosition),"Rootmaze")
eq(region(W.Zones[3].ReferencePosition),"DeepGrotto")
eq(region(V.new(285,-24,-260)),"Saltwater")
eq(region(V.new(1000,3,1000)),nil,"outside authored surface")
eq(region(V.new(1000,-8,1000)),nil,"outside actual water volume")
eq(A.AudioRegionAt(V.zero,nil),nil)
local latest;local changes={};local calls=0;local audio={SetRegion=function(_,key,gain)latest=key;calls+=1;changes[#changes+1]={key,gain}end}
local providedWorld=world
local a=A.new({audio=audio,worldProvider=function()return providedWorld end})
local shelf=V.new(245,-14,95);local room=W.Zones[2].ReferencePosition
a:_regionCue(shelf,100);eq(latest,"Freshwater","initial exact state")
local before=calls;for i=1,12 do a:_regionCue(room,100+i*.01)end;eq(calls,before,"not per-frame")
a:_regionCue(room,100.25);eq(latest,"Freshwater","short boundary hesitation")
a:_regionCue(shelf,100.5);eq(latest,"Freshwater","jitter does not relaunch loop")
a:_regionCue(room,100.75);a:_regionCue(room,101.00);eq(latest,"Freshwater")
a:_regionCue(room,101.25);eq(latest,"Rootmaze","stable actual region crossfade")
a:_regionCue(room,101.50);eq(latest,"Rootmaze","same key allows existing source retry")
providedWorld=nil;a:_regionCue(room,101.51);eq(latest,nil,"lost world resets immediately")
providedWorld=world;a:_regionCue(shelf,101.52);eq(latest,"Freshwater","new world evidence")
a:_resetRegionCue();eq(latest,nil);eq(a.audioRegion,nil);eq(a.audioWorld,nil)
-- End-to-end native WorldBuilder proof: not just structural mocks.
world:Destroy()
local B=load("WorldBuilder")
local catalog=require("../src/aquarium/AquariumCatalog")
local empty=roblox.Instance.new("Folder")
local built,reason=B.Build(root,{templates=empty,allowFallback=true,catalog=catalog})
check(built~=nil,tostring(reason))
for pid in pairs(W.PlotCenters)do
	eq(A.AudioRegionAt(p(pid,"StarterHall"),built),"Aquarium","real built starter and installed tanks")
	eq(A.AudioRegionAt(p(pid,"ReefWing"),built),"Dock","real locked optional room")
end
local update={PlotId="Plot06",Generation=1,Revision=1,Occupied=true,OwnerUserId=101,Name="Test",Rooms={StarterHall=true,ReefWing=true},Tanks={},Decorations={}}
check(B.SetPlotState(built,update))
eq(A.AudioRegionAt(p("Plot06","ReefWing"),built),"Aquarium","real physical expansion, reversed orientation")
eq(A.AudioRegionAt(p("Plot05","ReefWing"),built),"Dock","neighbor locked")
check(B.SetPlotState(built,{PlotId="Plot06",Generation=2,Revision=0,Occupied=false}))
eq(A.AudioRegionAt(p("Plot06","ReefWing"),built),"Dock","real released expansion closes")
built:Destroy();eq(A.AudioRegionAt(shelf,built),nil,"actual world not parented")
print("PASS actual V12 audio region classifier and hysteresis",n)
