local W=require("../src/overhaul_world/WorldConfig")
local function p(x,y,z) return {X=x,Y=y,Z=z} end
local checks,failures=0,0
local function chk(ok,msg) checks+=1;if not ok then failures+=1;print("FAIL",msg) end end
chk(W.MaxPlots==6,"exact six user-approved slots")
local ids={}
for id,slot in pairs(W.PlotCenters) do
	ids[id]=true;chk(math.abs(slot.Position.X)<=78 and math.abs(slot.Position.Z)==58,id.." assigned space")
	chk(W.Launches[id]~=nil and W.SaltLaunches[id]~=nil,id.." both launches")
	local launch=W.Launches[id].Position
	chk(W.RegionAt(launch).WaterType=="Freshwater",id.." fresh spawn")
	chk(W.RegionAt(W.SaltLaunches[id].Position).WaterType=="Saltwater",id.." salt spawn")
end
local n=0;for _ in pairs(ids) do n+=1 end;chk(n==6,"six slot names")
for id,a in pairs(W.PlotCenters) do for id2,b in pairs(W.PlotCenters) do
	if id~=id2 then
		local dx,dz=math.abs(a.Position.X-b.Position.X),math.abs(a.Position.Z-b.Position.Z)
		chk(dx>=W.PlotSize.X or dz>=W.PlotSize.Z,id.." and "..id2.." footprints nonoverlap")
		local f1,f2=W.Launches[id].Position,W.Launches[id2].Position
		local s1,s2=W.SaltLaunches[id].Position,W.SaltLaunches[id2].Position
		chk((f1.X-f2.X)^2+(f1.Z-f2.Z)^2>=400,"fresh launch separation")
		chk((s1.X-s2.X)^2+(s1.Z-s2.Z)^2>=400,"salt launch separation")
	end
end end
for rid,room in pairs(W.Rooms) do
	chk(math.abs(room.Center.X)+room.Size.X/2<=W.PlotSize.X/2,rid.." plot X")
	chk(math.abs(room.Center.Z)+room.Size.Z/2<=W.PlotSize.Z/2,rid.." plot Z")
	chk(#W.DecorationSockets(rid)==4,rid.." exact decor marker count")
	for _,tid in ipairs(room.Tanks) do
		local t=W.Tanks[tid];chk(t and t.RoomId==rid,tid.." stable tank id")
		if t then
			local swap=math.abs(t.Yaw)==90
			local sx=swap and t.Size.Z or t.Size.X;local sz=swap and t.Size.X or t.Size.Z
			chk(math.abs(t.Position.X)+sx/2<=room.Size.X/2-1,tid.." room X margin")
			chk(math.abs(t.Position.Z)+sz/2<=room.Size.Z/2-1,tid.." room Z margin")
			for _,deco in ipairs(W.DecorationSockets(rid)) do
				chk(math.abs(t.Position.X-deco.Position.X)>sx/2+deco.MaxRadius or math.abs(t.Position.Z-deco.Position.Z)>sz/2+deco.MaxRadius,tid.." does not overlap "..deco.Id)
			end
		end
	end
end
chk(W.CanOccupy("GUPPY-01",p(235,-10,-120))==true,"Guppy freshwater")
chk(W.CanOccupy("GUPPY-01",p(235,-10,-165))==false,"Guppy salt blocked")
chk(W.CanOccupy("MANTA-02",p(235,-10,-165))==true,"Manta salt")
chk(W.CanOccupy("MANTA-02",p(235,-10,-120))==false,"Manta fresh blocked")
chk(W.CanOccupy("TORTOISE-03",p(235,-10,-120))==true,"Tortoise freshwater")
chk(W.CanOccupy("TORTOISE-03",p(235,-10,-165))==false,"Tortoise salt blocked")
chk(W.CanOccupy("KRAKEN-04",p(235,-10,-165))==true,"Kraken dual")
chk(W.CanOccupy("KRAKEN-04",W.MiremawAnchor)==true,"Kraken deep")
chk(W.CanOccupy("TORTOISE-03",W.MiremawAnchor)==false,"Tortoise deep pressure restriction")
chk(W.CanTraverse("KRAKEN-04",p(235,-10,-144),p(235,-10,-146),p(5,3,8))==true,"dual certified open gate traversal")
chk(W.CanTraverse("KRAKEN-04",p(300,-10,-144),p(300,-10,-146),p(5,3,8))==false,"physical boundary outside gate")
chk(W.CanTraverse("KRAKEN-04",p(218,-10,-144),p(218,-10,-146),p(5,3,8))==false,"gate hull extent")
chk(W.CanTraverse("GUPPY-01",p(235,-10,-144),p(235,-10,-146),p(1,1,1))==false,"no certification bypass")
chk(W.CanOccupy({Id="GUPPY-01",Water={Freshwater=true},Depth=60},p(350,-50,3))==true,"runtime frame catalog shape")
chk(W.CanOccupy("GUPPY-01",p(435,-61,3))==false,"actual depth limit")
chk(W.CanOccupy("MANTA-02",p(math.huge,-12,-200))==false,"nonfinite")
chk(W.RegionAt(p(1000,-12,0))==nil,"outside region")
local species={};local siteNames={}
for _,site in ipairs(W.SpawnSites) do
	local safe,reason=W.IsSpawnSiteSafe(site)
	chk(safe,site.Id.." safe placement: "..tostring(reason));chk(not siteNames[site.Id],site.Id.." unique")
	siteNames[site.Id]=true;species[site.SpeciesId]=(species[site.SpeciesId] or 0)+1
	local zone=W.GetZone(site.ZoneId)
	chk(zone and table.find(zone.Species,site.SpeciesId)~=nil,site.Id.." habitat compatibility")
end
chk(species.Pebblefin==8 and species.Dartfin==7 and species.Bristleback==3 and species.Anchorjaw==6 and species.Needlefin==4 and species.Glowgill==4,"six-species population exact")
chk(W.Tanks.TankApexA.ExhibitMaxBodyLength<=W.Tanks.TankApexA.Size.Z-1,"apex exhibit length fit")
chk(W.Tanks.TankApexA.ExhibitMaxBodyWidth<=W.Tanks.TankApexA.Size.X-2,"apex exhibit width fit")
print(("V12 world: %d passed / %d failed"):format(checks-failures,failures))
assert(failures==0,"World config gate failed")
