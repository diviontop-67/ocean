-- Actual six-owner source QA camera sweep; native adapter for unsupported
-- Model transforms only. Optional first argument: frozen original checkout
-- for the identical deterministic route baseline. All counts are Luau
-- operations or authored metadata, never measured Roblox FPS/draw calls.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
local process=require("@lune/process")
local sourceRoot=process.args[1] or "."
local baseline=process.args[1]~=nil
local n=0;local function chk(x,m)n+=1;assert(x,m)end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local root=r.Instance.new("Workspace");local folder=r.Instance.new("Folder")
local tagged={}
local function signal()return {Connect=function()return {Disconnect=function()end}end}end
local collection={GetTagged=function()return table.clone(tagged)end,AddTag=function()end,GetInstanceAddedSignal=function()return signal()end,GetInstanceRemovedSignal=function()return signal()end}
local rs=r.Instance.new("Folder")
local services={ReplicatedStorage=rs,CollectionService=collection,RunService={Heartbeat=signal()}}
local names={};for _,file in ipairs(fs.readDir(sourceRoot.."/src/overhaul_world"))do if file:match("%.luau$")then names[file:gsub("%.luau$","")]=file:gsub("%.luau$","")end end
local aNames={};for _,file in ipairs(fs.readDir(sourceRoot.."/src/aquarium"))do if file:match("%.luau$")then aNames[file:gsub("%.luau$","")]=file:gsub("%.luau$","")end end
local loaded={}
local function load(name)
 if loaded[name]then return loaded[name]end
 local group=if names[name]then 'overhaul_world'elseif aNames[name]then 'aquarium'else nil
 assert(group,name)
 loaded[name]=luau.load(fs.readFile(sourceRoot.."/src/"..group.."/"..name..".luau"),{environment={script={Parent=if group=='aquarium'then aNames else names},require=load,game={GetService=function(_,k)return services[k] or folder end},workspace=root,
 Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}})()
 return loaded[name]
end
local B=load("WorldBuilder");local W=load("WorldConfig")
local f=load("WorldVisualBudgetRules")
-- Exact catalog module is loaded as a shared ordinary Lua module from the
-- pinned parent for these unchanged test input definitions.
local Catalog=require("../src/aquarium/AquariumCatalog")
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
			table.insert(instances,{Art=x,Key=k,Position=cf.Position,Center=(cf*r.CFrame.new((bounds[1]+bounds[2])*.5*scale)).Position,Radius=(bounds[2]-bounds[1]).Magnitude*.5*scale})
			raw+=M.Stats[k].Triangles;rawMeshes+=M.Stats[k].Meshes
			local class=f.Class(k);byClass[class]=(byClass[class] or 0)+1
		end
	end
end
chk(plots==6 and byClass.Room==36 and byClass.Tank==60 and byClass.Decor==144,"all actual six fully expanded room, tank and decoration instances")

-- This is explicitly local QA geometry, not GLB imports. Mark actual fallback
-- placement models as authored *only inside the fixture* to exercise real
-- controller enumeration. Native Model bounding/ScaleTo/PivotTo calls unavailable
-- under Lune are represented by exact metadata-centered MeshPart substitutes.
for _,a in ipairs(instances)do a.Art:SetAttribute("TT_AuthoredArt",true);tagged[#tagged+1]=a.Art end
local registry=r.Instance.new("Folder")
for k,b in pairs(M.Bounds)do
 if k:match("_LOD1$")then local src=r.Instance.new("MeshPart");src.Name=k;src.Size=b[2]-b[1];src.Parent=registry end
end
local C=load("WorldVisualLOD");local cloneCounter=0
B.CloneVisualTemplate=function(_,key,parent,cf,scale)
 local b=M.Bounds[key];local source=registry:FindFirstChild(key)
 if not b or not source then return nil end
 cloneCounter+=1
 local m=r.Instance.new("Model");m.Name="FixtureVariant";m.Parent=parent
 local mesh=source:Clone();mesh.Size=(b[2]-b[1])*scale;mesh.CFrame=cf*r.CFrame.new((b[1]+b[2])*.5*scale);mesh.CanCollide=false;mesh.CanQuery=false;mesh.CanTouch=false;mesh.Anchored=true;mesh.Parent=m
 return m
end
local authority={}
for _,x in ipairs(world:GetDescendants())do
 if x:IsA("BasePart")then
 x.LocalTransparencyModifier=0
 authority[x]={Parent=x.Parent,CF=x.CFrame,Size=x.Size,Collide=x.CanCollide,Query=x.CanQuery,Touch=x.CanTouch,LTM=x.LocalTransparencyModifier}
 end
end
local plotProof={}
for _,p in ipairs(world.Plots:GetChildren())do plotProof[p]={Owner=p:GetAttribute("OwnerUserId"),Generation=p:GetAttribute("PlotGeneration"),Revision=p:GetAttribute("PlotRevision")}end
local cam={CFrame=r.CFrame.new(),ViewportSize=r.Vector2.new(1280,720),FieldOfView=70,FieldOfViewMode=r.Enum.FieldOfViewMode.Vertical}
-- Independent perspective viewport reference, not used to author actual
-- controller decisions. A sphere supports even edge/intersecting silhouettes.
local function outside(center,radius)
 local c=cam.CFrame:PointToObjectSpace(center);local d=-c.Z
 if d+radius<0 then return true end
 local ty=math.tan(math.rad(cam.FieldOfView)*.5);local tx=ty*cam.ViewportSize.X/cam.ViewportSize.Y
 return math.abs(c.X)-d*tx>radius*math.sqrt(1+tx*tx) or math.abs(c.Y)-d*ty>radius*math.sqrt(1+ty*ty)
end
function cam:WorldToViewportPoint(pos)
 local c=cam.CFrame:PointToObjectSpace(pos);local d=-c.Z
 local sy=math.tan(math.rad(cam.FieldOfView)*.5);local sx=sy*cam.ViewportSize.X/cam.ViewportSize.Y
 if math.abs(d)<1e-6 then d=1e-6 end
 local vx=(.5+c.X/(d*sx*2))*self.ViewportSize.X;local vy=(.5-c.Y/(d*sy*2))*self.ViewportSize.Y
 return v(vx,vy,d),d>0 and vx>=0 and vy>=0 and vx<=self.ViewportSize.X and vy<=self.ViewportSize.Y
end
local scenarios={{Name="Plot01",Pos=W.PlotCenters.Plot01.Position+v(0,5,-10)},
 {Name="Plot02",Pos=W.PlotCenters.Plot02.Position+v(0,5,-10)},
 {Name="Plot03",Pos=W.PlotCenters.Plot03.Position+v(0,5,-10)},
 {Name="Plot04",Pos=W.PlotCenters.Plot04.Position+v(0,5,10)},
 {Name="Plot05",Pos=W.PlotCenters.Plot05.Position+v(0,5,10)},
 {Name="Plot06",Pos=W.PlotCenters.Plot06.Position+v(0,5,10)},
 {Name="Harbor",Pos=W.BoardingPoint},{Name="Shelf",Pos=W.Zones[1].Center},
 {Name="Rootmaze",Pos=W.Zones[2].Center},{Name="Deep",Pos=W.Zones[3].Center},{Name="Salt",Pos=W.Zones[4].Center}}
local results={};local totalDecisions,totalClones=0,0
for _,mobile in ipairs({true,false})do
 cam.ViewportSize=if mobile then r.Vector2.new(844,390)else r.Vector2.new(1280,720)
 local L=C.new({mobile=mobile,worldProvider=function()return world end,registryProvider=function()return registry end,cameraProvider=function()return cam end})
 local decisions,reconciles,syncParts,hideWrites,restoreWrites=0,0,0,0,0
 local dec=f.Decision;f.Decision=function(...)decisions+=1;return dec(...)end
 local reconcile=L._reconcile;L._reconcile=function(self,...)reconciles+=1;return reconcile(self,...)end
 local sync=L._syncParts;L._syncParts=function(self,e)syncParts+=#e.Parts;return sync(self,e)end
 local hide=L._hide;L._hide=function(self,e)hideWrites+=#e.Parts;return hide(self,e)end
 local restore=L._restore;L._restore=function(self,e)for _ in pairs(e.Saved)do restoreWrites+=1 end;return restore(self,e)end
 local function run(name,pos,frames,angleFn,viewportFn)
  local before={Decision=decisions,Reconcile=reconciles,SyncParts=syncParts,Hide=hideWrites,Restore=restoreWrites,Clone=cloneCounter}
  local maxClone=0
  for i=1,frames do
   if viewportFn then cam.ViewportSize=viewportFn(i)end
   local angle=angleFn(i);cam.CFrame=r.CFrame.new(pos)*r.CFrame.Angles(0,angle,0)
   L:Update(1/60)
   if i==1 or i==frames or i%30==0 then
    local count=0;for _,e in pairs(L.entries)do
     chk(not f.IsStructural(e.Key)or e.State~="Hidden","mandatory silhouette never culled")
     if e.Clone then count+=1 end
    end
    chk(count<=f.StructuralCap()+f.Cap(mobile),"real local clone cap")
    maxClone=math.max(maxClone,count)
   end
  end
  local m=L:Measure();local candidates,off,potential=0,0,0
  for _,a in ipairs(instances)do
   local e=L.entries[a.Art];if e and e.State~="Hidden"then
    candidates+=1;local stat=M.Stats[e.Key..(e.State=="LOD1"and "_LOD1"or "")];if outside(a.Center,a.Radius)then off+=1;potential+=stat and stat.Triangles or 0 end
   end
  end
  local mode=if mobile then "mobile"else"desktop"
  print(string.format("%s %-22s frames=%d decision=%d reconcile=%d syncParts=%d hideUpper=%d restoreUpper=%d cloneCreates=%d maxClone=%d active=%d outside=%d outside authored tris=%d total estimated tris=%d",mode,name,frames,decisions-before.Decision,reconciles-before.Reconcile,syncParts-before.SyncParts,hideWrites-before.Hide,restoreWrites-before.Restore,cloneCounter-before.Clone,maxClone,candidates,off,potential,m.EstimatedTriangles))
  local policy=decisions-before.Decision;local clones=cloneCounter-before.Clone
  totalDecisions+=policy;totalClones+=clones
  if name:match(" back$") or name=="rapid yaw+viewport" then
   if not baseline then chk(policy==0,"settled yaw-only trajectory should make zero policy decisions")end
   chk(clones==0,"yaw-only never allocates replacement geometry")
   local prior=results[#results];chk(prior and prior.Stats.EstimatedTriangles==m.EstimatedTriangles and prior.Stats.Detailed==m.Detailed and prior.Stats.LOD1==m.LOD1 and prior.Stats.Hidden==m.Hidden,"stable same-position visual set")
  end
  results[#results+1]={Mode=mode,Name=name,Stats=m}
 end
 L:Start()
 for _,c in ipairs(scenarios)do
  run(c.Name.." front",c.Pos,120,function()return 0 end)
  run(c.Name.." back",c.Pos,120,function()return math.pi end)
 end
 run("edge yaw",scenarios[1].Pos,120,function()return math.pi*.5 end)
 run("rapid yaw+viewport",scenarios[1].Pos,180,function(i)return i%2==0 and 0 or math.pi end,function(i)
  return if mobile then(i%3==0 and r.Vector2.new(720,320)or i%3==1 and r.Vector2.new(640,360)or r.Vector2.new(844,390))else r.Vector2.new(1280,720)
 end)
 L:Stop()
 f.Decision=dec
 for x,a in pairs(authority)do
  chk(x.Parent==a.Parent and x.CFrame==a.CF and x.Size==a.Size and x.CanCollide==a.Collide and x.CanQuery==a.Query and x.CanTouch==a.Touch,"authority geometry untouched")
  chk(math.abs(x.LocalTransparencyModifier-a.LTM)<1e-5,"local originals restored on stop")
 end
 for p,a in pairs(plotProof)do chk(p:GetAttribute("OwnerUserId")==a.Owner and p:GetAttribute("PlotGeneration")==a.Generation and p:GetAttribute("PlotRevision")==a.Revision,"all six actual ownership states untouched")end
end
world:Destroy()
print("INDEPENDENT ACTUAL SOURCE SIX-OWNER CAMERA SWEEP",n,"checks,",#instances,"QA placements; total decisions",totalDecisions,"clone creations",totalClones,"; no native FPS or memory claims")
