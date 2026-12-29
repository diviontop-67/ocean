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
local names={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds",WorldBuilder="WorldBuilder",AquariumExhibitPresentation="AquariumExhibitPresentation",AquariumExhibitRules="AquariumExhibitRules",VisualFrustum="VisualFrustum"}
local loaded={}
local function load(name)
	if loaded[name]then return loaded[name]end
	loaded[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment={script={Parent=names},require=load,game={GetService=function()return folder end},workspace=root,
		Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}})()
	return loaded[name]
end
local B=load("WorldBuilder");local W=load("WorldConfig")
-- Current unified source-only wet marker positions/orientations for all
-- six plots; simultaneous old legacy geometry contract is retained.
for _,slot in pairs(W.PlotCenters)do for id in pairs(Catalog.Tanks)do
 local w=Catalog.Occupancy.UnifiedWetSpec(id);local o=Catalog.Occupancy.WetOrigin(id)
 local expected=r.CFrame.new(slot.Position)*r.CFrame.Angles(0,math.rad(slot.Yaw),0)*r.CFrame.new(o.X,o.Y,o.Z)*r.CFrame.Angles(0,math.rad(o.Yaw),0)
 local marker=r.Instance.new('Part');marker.CFrame=expected
 for _,axis in ipairs({'X','Y','Z'})do marker:SetAttribute('Bounds'..axis,w[axis])end
 chk(Catalog.Occupancy.MatchesWetMarker(id,marker,expected,true),'actual all-six native-shaped wet frame')
 if id=='TankApexA'then chk(not Catalog.Occupancy.MatchesWetMarker(id,marker,expected,false),'old legacy wet spec never mistaken for expanded unified')end
 marker:Destroy()
end end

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
 local state={OwnerUserId=i,PlotId=id,Generation=1,Revision=1,CatalogVersion=d.CatalogVersion,PurchasedBits=domain:EmptyBits(),Tanks={},PrivateTanks={},PublicTanks={}}
 chk(not B.SetPlotState(world,dto),'legacy builder rejected');chk(B.SetConstructionPlotState(world,dto,state));eq(#p.Rooms:GetChildren(),0);eq(p:GetAttribute('TT_ConstructionInstalled'),true);eq(p:GetAttribute('VisitorTarget'),0)
 chk(B.SetConstructionVisitorState(world,dto));eq(p:GetAttribute('VisitorTarget'),0)
 mock.Public=true;chk(B.SetConstructionVisitorState(world,dto));eq(p:GetAttribute('VisitorTarget'),8);mock.Public=false
 chk(B.SuspendConstructionPlot(world,id,1));eq(p:GetAttribute('VisitorTarget'),0);eq(p:GetAttribute('TT_ConstructionInstalled'),false)
 mock.Fail=true;dto.Revision=2;state.Revision=2;chk(not B.SetConstructionPlotState(world,dto,state));eq(p:GetAttribute('VisitorTarget'),0);mock.Fail=false
 chk(B.SetConstructionPlotState(world,dto,state));eq(p:GetAttribute('TT_ConstructionInstalled'),true)
 chk(not B.SetConstructionPlotState(world,{PlotId=id,Generation=0,Revision=0,Occupied=false},nil))
 chk(B.SetConstructionPlotState(world,{PlotId=id,Generation=2,Revision=0,Occupied=false},nil));eq(p:GetAttribute('Occupied'),false);eq(p:GetAttribute('OwnerUserId'),0);eq(p:GetAttribute('VisitorTarget'),0);eq(#p.Rooms:GetChildren(),0)
end
eq(mock.Calls,18);eq(mock.Clear,6)
-- A real 27-piece domain-private tank (room still publicly locked). The
-- native-shaped fixture exercises actual owner-only roster projection and
-- exact revision/generation gates; no source asset or real renderer claim.
local P=require('../src/aquarium/AquariumProfile');local Rules=require('../src/aquarium/AquariumRules')
local uid=77;local at=1700500000;local p=P.New(uid,at,nil,domain)
for _,key in ipairs(domain.CoreOrder)do local ok,why=domain:Purchase(p,key);chk(ok,tostring(why))end
eq(p.Coins,60)
local gen=3;local pId='Plot01'
local function proof(public)
 return {OwnerUserId=uid,Generation=gen,PlotId=pId,Revision=p.Revision,CatalogVersion=d.CatalogVersion,TemporaryBarriersVerified=true,PrivateTanks={TankStarterA=true},PublicRooms=if public then {StarterHall=true}else {},PublicTanks=if public then {TankStarterA=true}else {},CompleteRooms={},Doors=if public then {Entry=true}else {}}
end
chk(domain:Commission(p,proof(false)));eq(p.Aquarium.Rooms.StarterHall,nil);eq(p.Aquarium.Construction.PublicRooms.StarterHall,nil)
local secured={}
for i,species in ipairs({'PEBBLEFIN','DARTFIN','PEBBLEFIN'})do local ok,receipt=Rules.SecureSpecimen(p,species,'Small','GUPPY-01',1,'Secure',at,nil,nil);chk(ok,tostring(receipt));secured[i]=receipt.SpecimenId end
chk(Rules.Unload(p,at,nil))
for i=1,2 do chk(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=secured[i],TankId='TankStarterA'},at))end
p.Revision=1;local accepted=P.Copy(Rules.View(p,at,domain));accepted.Generation=gen;accepted.PlotId=pId
local plot=plots:FindFirstChild(pId)
local room=r.Instance.new('Model');room.Name='StarterHall';room.Parent=plot.Rooms;room:SetAttribute('Unlocked',false)
local tank=r.Instance.new('Model');tank.Name='TankStarterA';tank.Parent=room;tank:SetAttribute('TankId','TankStarterA')
local marker=r.Instance.new('Part');marker.Name='FishBounds'
local origin=Catalog.Occupancy.WetOrigin('TankStarterA');local slot=W.PlotCenters[pId]
local correct=r.CFrame.new(slot.Position)*r.CFrame.Angles(0,math.rad(slot.Yaw),0)*r.CFrame.new(origin.X,origin.Y,origin.Z)*r.CFrame.Angles(0,math.rad(origin.Yaw),0)
marker.CFrame=correct;marker.Position=correct.Position;marker.Size=v(.5,.5,.5);marker.Parent=tank
local wet=Catalog.Occupancy.Spec('TankStarterA')
for _,axis in ipairs({'X','Y','Z'})do marker:SetAttribute('Bounds'..axis,wet[axis])end
local public=false
mock.InstallPlot=function(self,pl,cf,state)
 eq(pl,plot);eq(state.Tanks.TankStarterA.RoomId,'StarterHall')
 local row=state.Tanks.TankStarterA
 if not public then
  eq(row.Specimen,nil);eq(row.Specimens,nil);eq(row.FishCount,nil);eq(row.UsedUnits,nil);eq(row.Capacity,nil)
  chk(not pcall(function()state.PublicTanks.TankStarterA=true end),'native callback cannot mutate durable visibility')
  chk(not pcall(function()row.Specimen={SpeciesId='PEBBLEFIN',Count=1}end),'native callback cannot mutate private display projection')
 else eq(row.FishCount,2);eq(#row.Specimens,2)end
 room:SetAttribute('Unlocked',public)
 tank:SetAttribute('TT_ConstructionPublicTank',public)
 tank:SetAttribute('TT_ConstructionPublicGeneration',state.Generation)
 tank:SetAttribute('TT_ConstructionPublicRevision',state.Revision)
 return true
end
local function state()
 return {OwnerUserId=uid,PlotId=pId,Generation=gen,Revision=p.Revision,CatalogVersion=d.CatalogVersion,PurchasedBits=p.Aquarium.Construction.PurchasedBits,PrivateTanks={TankStarterA=true},PublicTanks=if public then {TankStarterA=true}else {},PublicRooms=if public then {StarterHall=true}else {},Tanks={TankStarterA=Rules.ExhibitTankView(p,'TankStarterA',at)}}
end
local dto={PlotId=pId,Generation=gen,Revision=p.Revision,OwnerUserId=uid,Occupied=true,GranularConstruction=true}
chk(B.SetConstructionPlotState(world,dto,state()))
eq(tank:GetAttribute('TT_ConstructionPrivateTank'),true);eq(tank:GetAttribute('TT_ConstructionPrivateGeneration'),gen);eq(tank:GetAttribute('TT_ConstructionPrivateRevision'),p.Revision)
for _,name in ipairs({'TT_ExhibitRoster','TankFishCount','TankUsedUnits','TankCapacity','SpecimenSpeciesId','SpecimenSizeClass','SpecimenCount','TreatEndsAt'})do eq(tank:GetAttribute(name),nil,'private Workspace metadata '..name)end
local templates=r.Instance.new('Folder')
for _,key in ipairs({'Fish_Pebblefin_A','Fish_Dartfin_A'})do local source=r.Instance.new('MeshPart');source.Name=key;source.Size=v(3,1,1);source.Parent=templates end
local camera={CFrame=r.CFrame.new(marker.CFrame.Position)}
local Exhibit=load('AquariumExhibitPresentation')
local ops={Bounds=function(m)local part=m:FindFirstChildWhichIsA('BasePart',true);return r.CFrame.new(),part.Size end,Scale=function(m,scale)for _,x in ipairs(m:GetDescendants())do if x:IsA('BasePart')then x.Size*=scale end end end,GetPivot=function()return r.CFrame.new()end,Pivot=function(m,cf)m:SetAttribute('FixturePose',cf)end}
local function viewer(user)
 local e=Exhibit.new({Catalog=Catalog,OwnerUserId=user,ownerProfileProvider=function()return accepted end,mobile=true,worldProvider=function()return world end,cameraProvider=function()return camera end,templatesProvider=function()return templates end,now=function()return at end,modelOps=ops,motion={Bind=function()return{}end,Apply=function()end,Reset=function()end}})
 e.running=true;return e
end
local owner,other=viewer(uid),viewer(uid+1)
owner:Update(.10);other:Update(.10)
chk(owner.entries[tank]~=nil,'locked but genuinely commissioned private tank appears to owner');eq(#owner.entries[tank].Fish,2);eq(other.entries[tank],nil,'nonowner cannot inspect or display private roster')
-- A warmed private cache cannot bypass current water marker compatibility.
local savedWater=tank:GetAttribute('WaterType')
tank:SetAttribute('WaterType','Saltwater');owner:Update(.01);eq(owner.entries[tank],nil,'private cache never hides new current water mismatch')
tank:SetAttribute('WaterType',savedWater)
for _=1,7 do owner:Update(.1)end;chk(owner.entries[tank]~=nil,'matching owner-private view restored')
local prior=accepted;accepted=P.Copy(accepted);accepted.Revision-=1
owner:Update(.10);eq(owner.entries[tank],nil,'stale private profile revision removes local fish')
accepted=prior
marker.CFrame=correct*r.CFrame.new(0,1,0);marker.Position=marker.CFrame.Position
for _=1,7 do owner:Update(.1)end;eq(owner.entries[tank],nil,'near but wrong native wet marker is not used')
marker.CFrame=correct;marker.Position=correct.Position
for _=1,7 do owner:Update(.1)end;chk(owner.entries[tank]~=nil)
marker.CFrame=correct*r.CFrame.Angles(0,.2,0);owner:Update(.01);eq(owner.entries[tank],nil,'wrong yaw invalidates currently rendered owner fish immediately');marker.CFrame=correct
for _=1,7 do owner:Update(.1)end;chk(owner.entries[tank]~=nil)
chk(B.SuspendConstructionPlot(world,pId,gen));owner:Update(.1);other:Update(.1);eq(owner.entries[tank],nil);eq(other.entries[tank],nil)
-- Real third stored fish sale pays the remaining 90 public-core pieces;
-- then real public commission (not ownership alone) exposes two fish.
chk(Rules.ApplyOwner(p,'Sell',{SpecimenId=secured[3],Confirm=true},at))
for _,key in ipairs(domain.PublicOrder)do if not domain:Decode(p.Aquarium.Construction.PurchasedBits)[key]then local ok,why=domain:Purchase(p,key);chk(ok,tostring(why))end end
chk(domain:Commission(p,proof(true)));p.Revision+=1;public=true
dto.Revision=p.Revision;accepted=Rules.View(p,at,domain);accepted.Generation=gen;accepted.PlotId=pId
chk(B.SetConstructionPlotState(world,dto,state()));eq(tank:GetAttribute('TankFishCount'),2);chk(type(tank:GetAttribute('TT_ExhibitRoster'))=='string')
for _=1,7 do owner:Update(.1);other:Update(.1)end
chk(other.entries[tank]~=nil,'only durable public tank release reaches other viewer');eq(#other.entries[tank].Fish,2)
chk(other.publicRosterCache[tank]~=nil,'current real public roster warmed')
-- Same public revision must still close stale installed/visibility markers.
tank:SetAttribute('TT_ConstructionPublicTank',false);other:Update(.01)
eq(other.entries[tank],nil,'nonowner cannot display cached public roster after private transition');eq(other.publicRosterCache[tank],nil)
tank:SetAttribute('TT_ConstructionPublicTank',true)
for _=1,7 do other:Update(.1)end;chk(other.entries[tank]~=nil,'public readiness restoration repacks current real display')
owner:Stop();other:Stop();B.Destroy(world)
print('V12 actual optional WorldBuilder six empty paid plots: '..(count+n)..' checks; renderer fixture only')
