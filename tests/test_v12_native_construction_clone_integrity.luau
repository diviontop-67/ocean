-- Structural, source-only Lune fixtures. The previously recorded title
-- mesh ID is metadata-only here; never requested or claimed to represent
-- these test pieces. An incomplete receipt cannot enable native assembly.
local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local serde=require("@lune/serde")
local D=require("../src/aquarium/AquariumConstructionDomain")
local d=D.new({PricingApprovalSHA256=D.SourceSHA256})
local V,CF=rb.Vector3,rb.CFrame
local storage=rb.Instance.new("ServerStorage")
local registry=rb.Instance.new("Folder");registry.Parent=storage
local R=luau.load(fs.readFile("src/aquarium/AquariumConstructionNativeRuntime.luau"),{environment={Instance=rb.Instance,game={GetService=function(_,name)assert(name=="ServerStorage");return storage end}}})()
local n=0
local function check(ok,msg)n+=1;assert(ok,msg)end
local id=d.CoreOrder[1]
local meshRef=serde.decode("json",fs.readFile("records/asset_ids/_asset_ids_menu_frame.json")).frame_model.mesh_id
local root=rb.Instance.new("MeshPart");root.Name="FixtureOnly";root.MeshId=meshRef;root.MeshSize=V.new(2,2,2);root.Size=V.new(2,2,2);root.CFrame=CF.new();root.Anchored=true;root.CanTouch=false;root.CanQuery=false;root.CanCollide=false;root.Transparency=0;root.Parent=registry
local group=rb.Instance.new("Folder");group.Name="Group";group.Parent=root
local proxy=rb.Instance.new("Part");proxy.Name="Proxy";proxy.CFrame=CF.new();proxy.Size=V.new(1,1,1);proxy.Transparency=1;proxy.Anchored=true;proxy.CanTouch=false;proxy.CanCollide=true;proxy.CanQuery=true;proxy.Parent=group
local row={PieceId=id,TemplateName=root.Name,SourceSHA256=D.SourceSHA256,PlotLocalCFrame=CF.new(),Leaves={["."]={Kind="Mesh",MeshId=meshRef,MeshSize=root.MeshSize,Size=root.Size,LocalCFrame=CF.new()},["Group/Proxy"]={Kind="Proxy",ClassName="Part",Size=proxy.Size,LocalCFrame=CF.new()}}}
local receipt={NativeVerified=true,CatalogVersion=D.CatalogVersion,EditionSHA256=D.SourceSHA256,LayoutSHA256="76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879",SourceManifestSHA256=D.SourceSHA256,Rows={[id]=row}}
local checks=0
local o={Domain=d,NativeTemplates=registry,Receipt=receipt,VerifyPlacementReceipt=function()checks+=1;return true end,ApplyVerifiedPlotPresentation=function()error("fixture must not install")end,ReadInstalledNativeReadiness=function()return nil end,ClearVerifiedPlotPresentation=function()return false end}
local r,why=R.new(o)
check(r==nil and why=="IncompleteNativeReceipts" and checks==1,"exact one structural row reaches verifier but cannot admit incomplete package: "..tostring(why))
for _,node in ipairs({root,group,proxy})do
 node.Archivable=false;checks=0
 r,why=R.new(o)
 check(r==nil and why=="UnverifiedNativePiece:"..id and checks==0,"uncloneable node rejected before verifier: "..node.Name)
 node.Archivable=true
end
-- A detached clone still has to match its recorded leaves before the native
-- installation record changes. Inject only a fixture selection to simulate
-- a missing descendant at this stage, never a real receipt/adapter.
local world=rb.Instance.new("Folder")
local plot=rb.Instance.new("Model");plot.Parent=world;plot:SetAttribute("PlotId","Plot01")
local pretendRuntime=setmetatable({Domain=d,Ready=true,Registry=registry,ServerStorage=storage,Rows={},Records={},Busy={}},R)
pretendRuntime._verified=function(_,piece)assert(piece==id);return {Template=root,Receipt=row}end
group.Archivable=false
local state={OwnerUserId=1,PlotId="Plot01",Generation=1,Revision=1,CatalogVersion=d.CatalogVersion,PurchasedBits=d:Encode({[id]=true})}
local ok,why=pretendRuntime:InstallPlot(plot,CF.new(),state)
check(not ok and why=="PaidNativeCloneFailed","detached incomplete clone rejected: "..tostring(why))
check(pretendRuntime.Records.Plot01==nil and plot:FindFirstChild("TT_GranularPaidPieces")==nil,"no incomplete paid geometry or readiness record installed")
print("Native construction structural clone integrity:",n,"checks")
