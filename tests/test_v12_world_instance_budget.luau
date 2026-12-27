-- Exact repeated world placement count from real WorldBuilder QA geometry,
-- local procedural GLB triangle metadata and actual shared LOD budget policy.
-- Includes all six fully expanded aquariums and worst-case all coral sockets;
-- reports potential visible authored triangles, not GPU FPS/device memory.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
local f=require("../src/overhaul_world/WorldVisualBudgetRules")
local Catalog=require("../src/aquarium/AquariumCatalog")
local n=0;local function chk(x,m)n+=1;assert(x,m)end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local root=r.Instance.new("Workspace");local folder=r.Instance.new("Folder")
local names={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds",WorldBuilder="WorldBuilder"}
local loaded={}
local function load(name)
	if loaded[name]then return loaded[name]end
	loaded[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment={script={Parent=names},require=load,game={GetService=function()return folder end},workspace=root,
		Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}})()
	return loaded[name]
end
local B=load("WorldBuilder");local W=load("WorldConfig")
local M=load("WorldArtBounds");local world,why=B.Build(root,{allowFallback=true,templates=folder,catalog=Catalog})
chk(world~=nil,tostring(why))
local rooms,decor={},{}
for rid in pairs(W.Rooms)do
	rooms[rid]=true
	for _,s in ipairs(W.DecorationSockets(rid))do decor[s.Id]={DecorId="ReefCoral",Rotation=0}end
end
local plots=0
for id in pairs(W.PlotCenters)do
	plots+=1
	chk(B.SetPlotState(world,{PlotId=id,Generation=1,Revision=1,OwnerUserId=plots,Occupied=true,Rooms=rooms,Tanks={TankStarterC={WaterType="Freshwater"}},Decorations=decor}),"actual build "..id)
end
local instances,raw,rawMeshes,byClass={},0,0,{}
for _,x in ipairs(world:GetDescendants())do
	if x:IsA("Model")then
		local k=x:GetAttribute("TT_ArtKey");local cf=x:GetAttribute("TT_AssetOrigin");local scale=x:GetAttribute("TT_AssetScale")
		if k then
			chk(x:GetAttribute("TT_AuthoredArt")==false,"QA placement does not claim imported")
			chk(typeof(cf)=="CFrame" and type(scale)=="number" and M.Stats[k] and M.Bounds[k],"exact authored placement metadata")
			local bounds=M.Bounds[k]
			table.insert(instances,{Key=k,Position=cf.Position,Center=(cf*r.CFrame.new((bounds[1]+bounds[2])*.5*scale)).Position,Radius=(bounds[2]-bounds[1]).Magnitude*.5*scale})
			raw+=M.Stats[k].Triangles;rawMeshes+=M.Stats[k].Meshes
			local class=f.Class(k);byClass[class]=(byClass[class] or 0)+1
		end
	end
end
chk(plots==6 and byClass.Room==36 and byClass.Tank==60 and byClass.Decor==144,"all actual six fully expanded room, tank and decoration instances")
local function simulate(pos,mobile,radius)
	local desired={}
	for _,a in ipairs(instances)do
		if not radius or (a.Center-pos).Magnitude-a.Radius<=radius then
			local d=(a.Position-pos).Magnitude
			local state,priority=f.Decision(a.Key,d,mobile,M.Stats[a.Key.."_LOD1"]~=nil)
			desired[#desired+1]={Key=a.Key,State=state,Distance=d,Priority=priority}
		end
	end
	table.sort(desired,function(a,b)
		if a.State=="LOD1" and b.State=="LOD1"then if a.Priority~=b.Priority then return a.Priority>b.Priority end;return a.Distance<b.Distance end
		if a.State=="LOD1"then return true end;if b.State=="LOD1"then return false end;return a.Distance<b.Distance
	end)
	local out={Detailed=0,LOD1=0,Hidden=0,Triangles=0,Meshes=0,OldTriangles=0,Optional=0,Structural=0,OldUsed=0,StructuralDemand=0,Loaded=#desired}
	for _,d in ipairs(desired)do
		if d.State=="LOD1"and f.IsStructural(d.Key) then out.StructuralDemand+=1 end
		local state
		state,out.Optional,out.Structural=f.BudgetState(d.Key,d.State,out.Optional,out.Structural,mobile)
		chk(not f.IsStructural(d.Key) or state~="Hidden","never erase navigation silhouette")
		local old=d.State
		if old=="LOD1"then
			if out.OldUsed>=f.Cap(mobile)then old=if f.IsStructural(d.Key)then "Detailed"else "Hidden"
			else out.OldUsed+=1 end
		end
		if old~="Hidden"then out.OldTriangles+=M.Stats[d.Key..(old=="LOD1"and "_LOD1"or "")].Triangles end
		out[state]+=1
		if state~="Hidden"then local a=M.Stats[d.Key..(state=="LOD1"and "_LOD1"or "")];out.Triangles+=a.Triangles;out.Meshes+=a.Meshes end
	end
	chk(out.StructuralDemand<=f.StructuralCap(),"reserve covers all mandatory structural LOD demand")
	chk(out.Optional<=f.Cap(mobile)and out.Structural<=f.StructuralCap(),"independent finite clone caps")
	-- Optional decorations now get their own entire budget; the old cap could
	-- accidentally make visuals cheap by deleting every other optional entry.
	-- Mandatory far-structure cost is lower regardless of that tradeoff.
	return out
end
local cameras={
	{"Promenade",v(0,6,0)},
	{"Plot01",W.PlotCenters.Plot01.Position+v(0,4,-19)},
	{"Plot06",W.PlotCenters.Plot06.Position+v(0,4,19)},
	{"Harbor",W.BoardingPoint},
	{"Shelf",W.Zones[1].ReferencePosition},{"Rootmaze",W.Zones[2].ReferencePosition},
	{"Grotto",W.Zones[3].ReferencePosition},{"Reef",W.Zones[4].ReferencePosition},
}
local maxima={}
print(("All authored repeated placements: %d instances, %d triangles, %d mesh nodes (no culling; all 144 decor coral)"):format(#instances,raw,rawMeshes))
for _,mobile in ipairs({true,false})do
	local biggest,largestResident=0,0
	for _,c in ipairs(cameras)do
		local a=simulate(c[2],mobile,nil)
		local streaming=simulate(c[2],mobile,mobile and 160 or 256)
		biggest=math.max(biggest,a.Triangles);largestResident=math.max(largestResident,streaming.Triangles)
		print(("%s %s all-loaded %d tris (%d detailed/%d LOD/%d hidden, structural %d optional %d; old %d); radial-%d estimate %d tris %d mesh nodes, %d resident")
			:format(mobile and "mobile"or "desktop",c[1],a.Triangles,a.Detailed,a.LOD1,a.Hidden,a.Structural,a.Optional,a.OldTriangles,mobile and 160 or 256,streaming.Triangles,streaming.Meshes,streaming.Loaded))
	end
	print(("Worst sampled %s: all-loaded %d tris, radial placement estimate %d tris"):format(mobile and "mobile"or "desktop",biggest,largestResident))
end
world:Destroy();print("Actual source placement/LOD budgets: "..n.." checks passed")
