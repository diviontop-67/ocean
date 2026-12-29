-- Source-only actual WorldBuilder retry proof using the explicit fallback
-- fixture and a failing art-construction dependency; no native import claim.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
local C=require("../src/aquarium/AquariumCatalog")
local n=0
local function check(value,msg)n+=1;assert(value,msg)end
local workspace=r.Instance.new("Workspace")
local templates=r.Instance.new("Folder")
local names={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds",WorldBuilder="WorldBuilder"}
local cache={}
local function load(name)
 if not cache[name]then
  cache[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment={script={Parent=names},require=load,Instance=r.Instance,Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,Enum=r.Enum,UDim2=r.UDim2,UDim=r.UDim,game={GetService=function()return templates end}}})()
 end
 return cache[name]
end
local W=load("WorldBuilder")
local catalog=table.clone(C)
local failTank=nil
catalog.TankCapacity=function(id)
 if id==failTank then error("fixture: native tank assembly unavailable")end
 return C.TankCapacity(id)
end
local world,why=W.Build(workspace,{templates=templates,catalog=catalog,allowFallback=true})
check(world~=nil,tostring(why))
local function counts()
 local imported,fallback=0,0
 for _,model in ipairs(world:GetDescendants())do
  if model:IsA("Model") and model:GetAttribute("TT_ArtKey")then
   if model:GetAttribute("TT_AuthoredArt")==true then imported+=1 else fallback+=1 end
  end
 end
 check(world:GetAttribute("AuthoredVisualCount")==imported,"imported count matches actual live models")
 check(world:GetAttribute("NativeFallbackCount")==fallback,"fallback count matches actual live models: "..tostring(world:GetAttribute("NativeFallbackCount")).." vs "..tostring(fallback))
end
counts()
local dto={PlotId="Plot01",Generation=1,Revision=1,Occupied=true,OwnerUserId=100,Name="Owner A",Rooms={StarterHall=true},VisibleVisitorTarget=3,Tanks={TankStarterA={Specimen={SpeciesId="PEBBLEFIN",Count=1,SizeClass="Standard"}},TankStarterC={WaterType="Freshwater"}}}
check(W.SetPlotState(world,dto),"initial occupied aquarium")
local plot=world.Plots.Plot01
local starter=plot.Rooms.StarterHall
local optional=starter.TankStarterC
local locked=plot.Rooms.ReefWing
local prevCount=world:GetAttribute("NativeFallbackCount")
local prevRevision=plot:GetAttribute("PlotRevision")
dto.Rooms.ReefWing=true;dto.Revision=2
failTank="TankReefA"
local ok,reason=W.SetPlotState(world,dto)
check(ok==false and reason:find("PlotVisualPreparationFailed",1,true),"missing replacement fails explicitly")
check(plot.Rooms.ReefWing==locked and locked.Parent==plot.Rooms,"previous locked room preserved")
check(plot.Rooms.StarterHall==starter and starter.TankStarterC==optional,"existing purchased optional tank preserved")
check(plot:GetAttribute("PlotRevision")==prevRevision and plot:GetAttribute("OwnerUserId")==100,"no acknowledgement or owner change")
check(world:GetAttribute("NativeFallbackCount")==prevCount,"no staging counter drift on failed preparation")
counts()
failTank=nil
check(W.SetPlotState(world,dto),"retry exact same revision")
check(plot:GetAttribute("PlotRevision")==2 and plot.Rooms.ReefWing~=locked and plot.Rooms.ReefWing:GetAttribute("Unlocked"),"rebuild successful only after actual completion")
check(starter.TankStarterC==optional and plot.Rooms.StarterHall==starter,"unrelated existing models kept by identity")
counts()
-- Optional tank replacement failure cannot destroy its expansion pad.
local second={PlotId="Plot02",Generation=1,Revision=1,Occupied=true,OwnerUserId=200,Rooms={},Tanks={}}
check(W.SetPlotState(world,second),"second plot initialized")
local plot2=world.Plots.Plot02
local pad=plot2.Rooms.StarterHall.OptionalTankPad_TankStarterC
second.Tanks.TankStarterC={WaterType="Freshwater"};second.Revision=2
failTank="TankStarterC"
ok,reason=W.SetPlotState(world,second)
check(not ok and plot2.Rooms.StarterHall.OptionalTankPad_TankStarterC==pad,"old optional purchase pad survives failed replacement")
check(plot2:GetAttribute("PlotRevision")==1,"optional failure not acknowledged")
counts()
failTank=nil
check(W.SetPlotState(world,second),"retry same optional purchase revision")
check(plot2.Rooms.StarterHall:FindFirstChild("TankStarterC")~=nil and pad.Parent==nil,"real tank replaced pad after success")
counts()
-- A replacement lease fails closed visually while keeping old geometry for
-- rollback. Old public display labels/rosters and visitors must disappear.
local replacement={PlotId="Plot01",Generation=2,Revision=0,OwnerUserId=300,Occupied=true,Name="Owner B",Rooms={},Tanks={}}
failTank="TankStarterA"
ok,reason=W.SetPlotState(world,replacement)
check(not ok,"new lease's missing room fails")
check(plot.Rooms.StarterHall==starter and not plot:GetAttribute("Occupied"),"geometry kept but old owner hidden")
check(plot:GetAttribute("OwnerUserId")==0 and plot:GetAttribute("VisitorTarget")==0,"old visitor/owner inactive")
check(starter.TankStarterA:GetAttribute("SpecimenSpeciesId")==nil and starter.TankStarterA:GetAttribute("TankFishCount")==nil,"old fish roster cleared")
check(not plot.PlotBadge.TT_Sign.Text.Text:find("Owner A",1,true),"old owner name masked")
dto.Revision=3
check(not W.SetPlotState(world,dto),"older lease cannot resurrect old display during retry")
counts()
failTank=nil
check(W.SetPlotState(world,replacement),"identical replacement revision retries")
check(plot:GetAttribute("PlotGeneration")==2 and plot:GetAttribute("PlotRevision")==0 and plot:GetAttribute("OwnerUserId")==300,"new lease and exact revision committed")
check(plot.Rooms.StarterHall~=starter and starter.Parent==nil,"old lease room retired only after successful replacement")
counts()
print("World staged preflight retry:",n,"checks")
