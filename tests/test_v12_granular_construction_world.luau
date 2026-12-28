--!nonstrict
-- Actual optional builder branch, explicit isolated runtime boundary fixture.
-- Not a native receipt, no imported art claim and no gameplay activation.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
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

local d=require('../src/aquarium/AquariumConstructionDomain');local domain=d.new({PricingApprovalSHA256=d.SourceSHA256})
local count=0;local function eq(a,b,m)count+=1;assert(a==b,(m or '')..' got '..tostring(a)..' expected '..tostring(b))end
local mock={Ready=false,Calls=0,Clear=0,Public=false,Fail=false}
function mock:IsReady()return self.Ready end
function mock:InstallPlot(plot,cf,state)
 self.Calls+=1;eq(state.PlotId,plot.Name);eq(state.CatalogVersion,d.CatalogVersion);eq(state.PurchasedBits,domain:EmptyBits());eq(plot:GetAttribute('TT_GranularConstruction'),true)
 return not self.Fail
end
function mock:ClearPlot(plot,gen)self.Clear+=1;return true end
function mock:IsPublicReady(uid,a,rev)return self.Public end
local world,why=B.Build(root,{allowFallback=true,templates=folder,catalog=Catalog,constructionRuntime=mock})
eq(world,nil);eq(why,'ConstructionWorldUnavailable')
mock.Ready=true;world,why=B.Build(root,{allowFallback=true,templates=folder,catalog=Catalog,constructionRuntime=mock});chk(world~=nil,tostring(why))
local plots=world:FindFirstChild('Plots');eq(#plots:GetChildren(),6)
for i=1,6 do
 local id=string.format('Plot%02d',i);local p=plots:FindFirstChild(id)
 eq(p:GetAttribute('TT_GranularConstruction'),true);eq(#p.Rooms:GetChildren(),0);eq(p:FindFirstChild('AquariumPlotPad'),nil);eq(p:FindFirstChild('BuildCounter'),nil)
 eq(p.Markers:FindFirstChild('BuildTerminal'),nil);eq(p.Markers:FindFirstChild('Register'),nil);chk(p.Markers:FindFirstChild('AquariumContractor'));chk(p.Markers:FindFirstChild('Entrance'))
 local top=p.PlotFloorCollision;eq(top.CanCollide,true);eq(top.Transparency,1);chk(math.abs(top.Size.Y*.5+top.CFrame.Position.Y-W.PlotCenters[id].Position.Y-.04)<1e-5)
 local dto={PlotId=id,Generation=1,Revision=1,OwnerUserId=i,Occupied=true,GranularConstruction=true,VisibleVisitorTarget=8,VisitorsPerMin=9}
 local state={OwnerUserId=i,PlotId=id,Generation=1,Revision=1,CatalogVersion=d.CatalogVersion,PurchasedBits=domain:EmptyBits()}
 chk(not B.SetPlotState(world,dto),'legacy builder rejected');chk(B.SetConstructionPlotState(world,dto,state));eq(#p.Rooms:GetChildren(),0);eq(p:GetAttribute('TT_ConstructionInstalled'),true);eq(p:GetAttribute('VisitorTarget'),0)
 chk(B.SetConstructionVisitorState(world,dto));eq(p:GetAttribute('VisitorTarget'),0)
 mock.Public=true;chk(B.SetConstructionVisitorState(world,dto));eq(p:GetAttribute('VisitorTarget'),8);mock.Public=false
 chk(B.SuspendConstructionPlot(world,id,1));eq(p:GetAttribute('VisitorTarget'),0);eq(p:GetAttribute('TT_ConstructionInstalled'),false)
 mock.Fail=true;dto.Revision=2;state.Revision=2;chk(not B.SetConstructionPlotState(world,dto,state));eq(p:GetAttribute('VisitorTarget'),0);mock.Fail=false
 chk(B.SetConstructionPlotState(world,dto,state));eq(p:GetAttribute('TT_ConstructionInstalled'),true)
 chk(not B.SetConstructionPlotState(world,{PlotId=id,Generation=0,Revision=0,Occupied=false},nil))
 chk(B.SetConstructionPlotState(world,{PlotId=id,Generation=2,Revision=0,Occupied=false},nil));eq(p:GetAttribute('Occupied'),false);eq(p:GetAttribute('OwnerUserId'),0);eq(p:GetAttribute('VisitorTarget'),0);eq(#p.Rooms:GetChildren(),0)
end
eq(mock.Calls,18);eq(mock.Clear,6);B.Destroy(world)
print('V12 actual optional WorldBuilder six empty paid plots: '..(count+n)..' checks; renderer fixture only')
