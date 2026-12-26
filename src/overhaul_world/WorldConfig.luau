--!nonstrict
-- V1.2 canonical world geometry and access contract. Pure data, no services.
-- Roblox world X/Z ground, +Y up, waterline 0; one game metre = one stud.
-- The fresh and salt regions share a boundary only at a visible channel gate.
local WorldConfig = {}

local function v(x,y,z)
	if Vector3 ~= nil then return Vector3.new(x,y,z) end
	return { X=x, Y=y, Z=z }
end

local function finite(n)
	return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge
end

local function xyz(p)
	if p==nil then return nil end
	-- CFrame-like objects must be passed as Position by callers except actual CFrames.
	if typeof(p)=="CFrame" then p=p.Position end
	local ok,x,y,z=pcall(function() return p.X,p.Y,p.Z end)
	if ok and finite(x) and finite(y) and finite(z) then return x,y,z end
	return nil
end

WorldConfig.Version=1
WorldConfig.WaterlineY=0
WorldConfig.GroundY=3
WorldConfig.MaxPlots=6
WorldConfig.WorldModelName="TempestTideV12World"
WorldConfig.Island={ Center=v(0,3,0), HalfExtents=v(136,3,110), FloorY=3, PromenadeWidth=26.3 }
WorldConfig.PlotSize=v(72,12,82)
WorldConfig.PlotFloorY=3.34
WorldConfig.PlotCenters={}
WorldConfig.RoomOrder={"StarterHall","ReefWing","RiverGallery","BrineGallery","DeepDome","ApexHall"}
-- Room coordinates relative to plot floor; front faces local -Z. Rear gallery footprints remain reserved.
WorldConfig.Rooms={
	StarterHall={Center=v(0,0,-19),Size=v(30,8,28),Doors={Front=0,Left=0,Right=0,Back=0},Label="Starter Hall",Accent="Teal",Tanks={"TankStarterA","TankStarterB","TankStarterC"}},
	ReefWing={Center=v(-24,0,-19),Size=v(18,8,28),Doors={Right=0,Back=0},Label="Reef Wing",Accent="Mint",Tanks={"TankReefA","TankReefB"}},
	BrineGallery={Center=v(24,0,-19),Size=v(18,8,28),Doors={Left=0,Back=0},Label="Brine Gallery",Accent="Blue",Tanks={"TankBrineA","TankBrineB"}},
	RiverGallery={Center=v(-22.5,0,15),Size=v(21,8,40),Doors={Front=-1.5},Label="River Gallery",Accent="Moss",Tanks={"TankRiverA"}},
	DeepDome={Center=v(22.5,0,15),Size=v(21,8,40),Doors={Front=1.5},Label="Deep Dome",Accent="Violet",Tanks={"TankDeepA"}},
	ApexHall={Center=v(0,0,15),Size=v(24,12,40),Doors={Front=0},Label="Apex Hall",Accent="Coral",Tanks={"TankApexA"}},
}
-- Room-local transform for each exhibit. Tank front faces into the viewing aisle rather than a wall.
WorldConfig.Tanks={
	TankStarterA={RoomId="StarterHall",Template="AquariumTank_SmallFresh",Position=v(-8.8,.12,6.2),Yaw=-90,Size=v(8.1,5.7,5.0),WaterType="Freshwater",SizeClass="Small",Capacity=1},
	TankStarterB={RoomId="StarterHall",Template="AquariumTank_SmallFresh",Position=v(8.8,.12,6.2),Yaw=90,Size=v(8.1,5.7,5.0),WaterType="Freshwater",SizeClass="Small",Capacity=1},
	TankStarterC={RoomId="StarterHall",Template="AquariumTank_SmallFresh",Position=v(-8.8,.12,-6.6),Yaw=-90,Size=v(8.1,5.7,5.0),WaterType="Freshwater",SizeClass="Small",Capacity=1,Optional=true},
	TankReefA={RoomId="ReefWing",Template="AquariumTank_MediumFresh",Position=v(0,.12,7.5),Yaw=0,Size=v(10.5,6.8,6),WaterType="Freshwater",SizeClass="Medium",Capacity=1},
	TankReefB={RoomId="ReefWing",Template="AquariumTank_MediumFresh",Position=v(0,.12,-7.5),Yaw=180,Size=v(10.5,6.8,6),WaterType="Freshwater",SizeClass="Medium",Capacity=1},
	TankBrineA={RoomId="BrineGallery",Template="AquariumTank_SaltReef",Position=v(0,.12,7.5),Yaw=0,Size=v(10.5,6.8,6),WaterType="Saltwater",SizeClass="Medium",Capacity=1},
	TankBrineB={RoomId="BrineGallery",Template="AquariumTank_SaltReef",Position=v(0,.12,-7.5),Yaw=180,Size=v(10.5,6.8,6),WaterType="Saltwater",SizeClass="Medium",Capacity=1},
	TankRiverA={RoomId="RiverGallery",Template="AquariumTank_RiverLong",Position=v(0,.12,3.2),Yaw=0,Size=v(13.8,7.4,8.5),WaterType="Freshwater",SizeClass="Large",Capacity=1},
	TankDeepA={RoomId="DeepDome",Template="AquariumTank_DeepDome",Position=v(0,.12,3.2),Yaw=0,Size=v(14.2,8.9,9.0),WaterType="Freshwater",SizeClass="Deep",Capacity=1,DeepOnly=true,SelectableWater=true},
	TankApexA={RoomId="ApexHall",Template="AquariumTank_Apex",Position=v(0,.12,3.2),Yaw=0,Size=v(19.8,11.2,28.2),WaterType="Freshwater",SizeClass="Apex",Capacity=1,ApexOnly=true,
		-- Exhibit scale is intentionally smaller than open-water encounter scale.
		-- Large body traces a continuous gentle coil; runtime must fit real model bounds.
		ExhibitMaxBodyLength=27, ExhibitMaxBodyWidth=5.5, ExhibitMaxBodyHeight=5.8,
		SwimHalfExtents=v(7.2,3.7,11.4), PreviewPathRadius=v(5.9,0,8.2)},
}

-- Six persistent world-slot transforms, owners are assigned by server registry independently.
for row=1,2 do
	for col=1,3 do
		local index=(row-1)*3+col
		local id=string.format("Plot%02d",index)
		local z=(row==1 and 58 or -58)
		WorldConfig.PlotCenters[id]={Id=id,Index=index,Position=v((col-2)*78,WorldConfig.PlotFloorY,z),Yaw=(row==1 and 0 or 180),Accent=({"Teal","Golden","Blue","Mint","Coral","Violet"})[index]}
	end
end
WorldConfig.BoardingPoint=v(133,6.5,0)
WorldConfig.BoardingExit=v(130,6.5,0)
WorldConfig.ResearchPoint=v(-119,6.5,-9)
WorldConfig.ServicesPoint=v(-119,6.5,9)
WorldConfig.HangarCenter=v(146,3,0)
-- Physical merchant talk locations; all markers are elevated to standing
-- avatar center, all NPC feet on the real promenade/plot walking plane.
WorldConfig.Merchants={
 {Id="FrameDealer",Label="FRAME DEALER",Interact=v(-88,6.3,-6),Stand=v(-88,3.15,-10),Outfit="Visitor_Collector_A"},
 {Id="FrameEngineer",Label="FRAME ENGINEER",Interact=v(-29,6.3,6),Stand=v(-29,3.15,10),Outfit="Visitor_Explorer_B"},
 {Id="UtilityDealer",Label="UTILITIES",Interact=v(29,6.3,-6),Stand=v(29,3.15,-10),Outfit="Visitor_Casual_A"},
 {Id="GearDealer",Label="EXPLORER GEAR",Interact=v(88,6.3,6),Stand=v(88,3.15,10),Outfit="Visitor_Explorer_A"},
}
WorldConfig.Contractor={Id="AquariumContractor",Label="AQUARIUM CONTRACTOR",Interact=v(10,3.0,-36),Stand=v(10,.16,-38),Outfit="Visitor_Collector_B"}

WorldConfig.Launches={}
WorldConfig.SaltLaunches={}
for i=1,6 do
	local id=string.format("Plot%02d",i); local col=(i-1)%3;local row=math.floor((i-1)/3)
	WorldConfig.Launches[id]={Position=v(185+35*col,-10,(row==0 and -48 or 36)),Forward=v(1,0,0)}
	WorldConfig.SaltLaunches[id]={Position=v(198+37*col,-10,(row==0 and -181 or -218)),Forward=v(0,0,-1)}
end

WorldConfig.Regions={
	Freshwater={Id="StormglassBasin",WaterType="Freshwater",MinX=-165,MaxX=650,MinZ=-145,MaxZ=400,MinY=-145,MaxY=0},
	Saltwater={Id="SaltglassReach",WaterType="Saltwater",MinX=155,MaxX=415,MinZ=-365,MaxZ=-145,MinY=-85,MaxY=0},
}
WorldConfig.Gate={Id="SaltglassGate",Center=v(235,-14,-145),BoundaryZ=-145,MinX=219,MaxX=251,MinY=-24,MaxY=-4.4,HalfLength=5,ArtScale=1.3,ArtFloorY=-25,From="StormglassBasin",To="SaltglassReach"}
WorldConfig.Zones={
	{Id="SunlitShelf",Name="Sunlit Shelf",WaterType="Freshwater",Center=v(245,-14,95),HalfExtents=v(78,11,64),FloorY=-27,Palette="Sunlit",Species={"Pebblefin","Dartfin"}},
	{Id="Rootmaze",Name="Rootmaze",WaterType="Freshwater",Center=v(438,-35,128),HalfExtents=v(72,17,72),FloorY=-55,Palette="Roots",Species={"Dartfin","Bristleback","Anchorjaw"}},
	{Id="DeepGrotto",Name="Deep Grotto",WaterType="Freshwater",Center=v(562,-83,244),HalfExtents=v(69,35,68),FloorY=-125,Palette="Grotto",Species={"Anchorjaw"},DeepPressureBelowY=-64},
	{Id="SaltglassReach",Name="Saltglass Reach",WaterType="Saltwater",Center=v(285,-24,-260),HalfExtents=v(103,21,85),FloorY=-48,Palette="Reef",Species={"Needlefin","Glowgill"}},
}
local zoneById={}
for _,zone in ipairs(WorldConfig.Zones) do zoneById[zone.Id]=zone end
WorldConfig.FreshSurveyPoint=v(510,-48,206)
WorldConfig.DeepSurveyPoint=v(510,-48,206)
WorldConfig.SaltSurveyPoint=v(265,-15,-222)
WorldConfig.MiremawAnchor=v(580,-78.5,253)
WorldConfig.MiremawArena={Center=WorldConfig.MiremawAnchor,HalfExtents=v(38,13,38),MaxCenterOffset=v(6,2.5,6),MinBodyClearY=-92.3,MaxEncounterHalfHeight=10.3,MaxEncounterLength=60}

-- Each habitat asset has conservative simple collision proxy volumes and a spawn avoidance radius.
-- This catalogue is used by the actual builder and spawn clearance audit, not a visual-only guess.
WorldConfig.HabitatSites={
	{Id="ShelfRockArch",ZoneId="SunlitShelf",Template="Habitat_FreshRootArch_A",Position=v(285,-27,145),Yaw=24,Scale=.66,AvoidRadius=9},
	{Id="ShelfLogA",ZoneId="SunlitShelf",Template="Habitat_FreshLog_A",Position=v(184,-27,116),Yaw=27,Scale=1,AvoidRadius=8},
	{Id="ShelfRockA",ZoneId="SunlitShelf",Template="Habitat_FreshBoulder_A",Position=v(296,-27,48),Yaw=22,Scale=1,AvoidRadius=8},
	{Id="ShelfPlantA",ZoneId="SunlitShelf",Template="Habitat_FreshReeds_A",Position=v(206,-27,137),Yaw=0,Scale=1,AvoidRadius=5},
	{Id="RootArchMain",ZoneId="Rootmaze",Template="Habitat_FreshRootArch_A",Position=v(440,-55,140),Yaw=0,Scale=1.55,AvoidRadius=17},
	{Id="RootArchWest",ZoneId="Rootmaze",Template="Habitat_FreshRootArch_A",Position=v(380,-55,151),Yaw=90,Scale=1.10,AvoidRadius=12},
	{Id="RootLog",ZoneId="Rootmaze",Template="Habitat_FreshLog_A",Position=v(466,-55,176),Yaw=30,Scale=1.6,AvoidRadius=14},
	{Id="RootBoulder",ZoneId="Rootmaze",Template="Habitat_FreshBoulder_A",Position=v(498,-55,81),Yaw=52,Scale=2,AvoidRadius=12},
	{Id="GrottoDoor",ZoneId="DeepGrotto",Template="Habitat_GrottoArch_A",Position=v(553,-125,259),Yaw=0,Scale=2.0,AvoidRadius=23},
	{Id="GrottoRocks",ZoneId="DeepGrotto",Template="Habitat_FreshBoulder_A",Position=v(595,-125,220),Yaw=40,Scale=2.4,AvoidRadius=16},
	{Id="GrottoPlantsA",ZoneId="DeepGrotto",Template="Habitat_GrottoGlow_A",Position=v(517,-125,286),Yaw=0,Scale=1.8,AvoidRadius=8},
	{Id="ReefArch",ZoneId="SaltglassReach",Template="Habitat_SeaArch_A",Position=v(285,-48,-318),Yaw=0,Scale=1.6,AvoidRadius=17},
	{Id="ReefClusterA",ZoneId="SaltglassReach",Template="Habitat_ReefHead_A",Position=v(216,-48,-218),Yaw=25,Scale=1.3,AvoidRadius=9},
	{Id="ReefClusterB",ZoneId="SaltglassReach",Template="Habitat_ReefHead_A",Position=v(356,-48,-284),Yaw=65,Scale=1.8,AvoidRadius=12},
	{Id="ReefKelp",ZoneId="SaltglassReach",Template="Habitat_SeaKelp_A",Position=v(234,-48,-320),Yaw=20,Scale=1.3,AvoidRadius=7},
	{Id="ResearchMarker",ZoneId="SaltglassReach",Template="Habitat_ResearchMarker_A",Position=v(325,-48,-207),Yaw=30,Scale=1.0,AvoidRadius=7},
	{Id="SunlitShelf_ShelfGarden_A_01",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(177,-27,74),Yaw=8,Scale=1.0,AvoidRadius=5.10,VisualHeight=4.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_02",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(192,-27,145),Yaw=21,Scale=1.15,AvoidRadius=5.86,VisualHeight=4.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_03",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(223,-27,43),Yaw=45,Scale=0.82,AvoidRadius=4.18,VisualHeight=3.28,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_04",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(264,-27,137),Yaw=66,Scale=1.25,AvoidRadius=6.38,VisualHeight=5.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_05",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(297,-27,151),Yaw=12,Scale=0.95,AvoidRadius=4.84,VisualHeight=3.80,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_06",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(311,-27,62),Yaw=80,Scale=0.9,AvoidRadius=4.59,VisualHeight=3.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_07",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(244,-27,58),Yaw=122,Scale=0.83,AvoidRadius=4.23,VisualHeight=3.32,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_01",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(181,-27,147),Yaw=90,Scale=1.1,AvoidRadius=5.61,VisualHeight=4.40,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_02",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(282,-27,119),Yaw=33,Scale=1.0,AvoidRadius=5.10,VisualHeight=4.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_03",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(306,-27,96),Yaw=45,Scale=0.9,AvoidRadius=4.59,VisualHeight=3.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_04",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(237,-27,153),Yaw=8,Scale=0.88,AvoidRadius=4.49,VisualHeight=3.52,Decorative=true},
	{Id="Rootmaze_RootBed_A_01",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(378,-55,70),Yaw=12,Scale=1.05,AvoidRadius=5.46,VisualHeight=3.99,Decorative=true},
	{Id="Rootmaze_RootBed_A_02",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(406,-55,66),Yaw=40,Scale=1.2,AvoidRadius=6.24,VisualHeight=4.56,Decorative=true},
	{Id="Rootmaze_RootBed_A_03",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(433,-55,85),Yaw=52,Scale=1.0,AvoidRadius=5.20,VisualHeight=3.80,Decorative=true},
	{Id="Rootmaze_RootBed_A_04",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(413,-55,155),Yaw=85,Scale=1.1,AvoidRadius=5.72,VisualHeight=4.18,Decorative=true},
	{Id="Rootmaze_RootBed_A_05",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(451,-55,193),Yaw=6,Scale=1.15,AvoidRadius=5.98,VisualHeight=4.37,Decorative=true},
	{Id="Rootmaze_RootBed_A_06",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(489,-55,111),Yaw=120,Scale=1.3,AvoidRadius=6.76,VisualHeight=4.94,Decorative=true},
	{Id="Rootmaze_RootBed_A_07",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(500,-55,178),Yaw=55,Scale=1.1,AvoidRadius=5.72,VisualHeight=4.18,Decorative=true},
	{Id="Rootmaze_RootBed_A_08",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(370,-55,185),Yaw=130,Scale=0.9,AvoidRadius=4.68,VisualHeight=3.42,Decorative=true},
	{Id="Rootmaze_RootOverhang_A_01",ZoneId="Rootmaze",Template="Habitat_RootOverhang_A",Position=v(382,-55,72),Yaw=28,Scale=0.9,AvoidRadius=9.45,VisualHeight=7.65,Decorative=false},
	{Id="Rootmaze_RootOverhang_A_02",ZoneId="Rootmaze",Template="Habitat_RootOverhang_A",Position=v(481,-55,196),Yaw=100,Scale=0.89,AvoidRadius=9.35,VisualHeight=7.57,Decorative=false},
	{Id="DeepGrotto_GrottoGarden_A_01",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(504,-125,188),Yaw=10,Scale=1.4,AvoidRadius=5.60,VisualHeight=5.46,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_02",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(531,-125,189),Yaw=54,Scale=1.5,AvoidRadius=6.00,VisualHeight=5.85,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_03",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(627,-125,185),Yaw=120,Scale=1.7,AvoidRadius=6.80,VisualHeight=6.63,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_04",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(615,-125,302),Yaw=30,Scale=2.0,AvoidRadius=8.00,VisualHeight=7.80,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_05",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(579,-125,305),Yaw=82,Scale=1.8,AvoidRadius=7.20,VisualHeight=7.02,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_06",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(501,-125,293),Yaw=42,Scale=1.6,AvoidRadius=6.40,VisualHeight=6.24,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_07",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(545,-125,309),Yaw=28,Scale=1.65,AvoidRadius=6.60,VisualHeight=6.43,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_08",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(608,-125,253),Yaw=80,Scale=1.4,AvoidRadius=5.60,VisualHeight=5.46,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_09",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(520,-125,242),Yaw=33,Scale=1.9,AvoidRadius=7.60,VisualHeight=7.41,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_01",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(197,-48,-185),Yaw=35,Scale=1.25,AvoidRadius=6.50,VisualHeight=7.38,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_02",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(218,-48,-278),Yaw=50,Scale=1.4,AvoidRadius=7.28,VisualHeight=8.26,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_03",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(239,-48,-338),Yaw=60,Scale=1.2,AvoidRadius=6.24,VisualHeight=7.08,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_04",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(274,-48,-331),Yaw=81,Scale=1.0,AvoidRadius=5.20,VisualHeight=5.90,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_05",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(323,-48,-340),Yaw=112,Scale=1.4,AvoidRadius=7.28,VisualHeight=8.26,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_06",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(381,-48,-287),Yaw=10,Scale=1.35,AvoidRadius=7.02,VisualHeight=7.97,Decorative=true},
	{Id="SaltglassReach_ReefGarden_A_07",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_A",Position=v(372,-48,-190),Yaw=45,Scale=1.15,AvoidRadius=5.98,VisualHeight=6.79,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_01",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(197,-48,-236),Yaw=32,Scale=1.1,AvoidRadius=5.72,VisualHeight=6.49,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_02",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(225,-48,-190),Yaw=58,Scale=1.1,AvoidRadius=5.72,VisualHeight=6.49,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_03",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(260,-48,-304),Yaw=25,Scale=1.45,AvoidRadius=7.54,VisualHeight=8.55,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_04",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(314,-48,-307),Yaw=80,Scale=1.13,AvoidRadius=5.88,VisualHeight=6.67,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_05",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(361,-48,-251),Yaw=43,Scale=1.15,AvoidRadius=5.98,VisualHeight=6.79,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_06",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(383,-48,-340),Yaw=100,Scale=1.1,AvoidRadius=5.72,VisualHeight=6.49,Decorative=true},
	{Id="SaltglassReach_ReefGarden_B_07",ZoneId="SaltglassReach",Template="Habitat_ReefGarden_B",Position=v(304,-48,-183),Yaw=90,Scale=1.14,AvoidRadius=5.93,VisualHeight=6.73,Decorative=true},
}

local function site(id,zone,species,x,y,z,school)
	return {Id=id,ZoneId=zone,SpeciesId=species,Position=v(x,y,z),SchoolId=school,SafeRadius=5}
end
WorldConfig.SpawnSites={
	site("ShelfPebble01","SunlitShelf","Pebblefin",200,-10,55,"ShelfSchoolA"),
	site("ShelfPebble02","SunlitShelf","Pebblefin",207,-12,59,"ShelfSchoolA"),
	site("ShelfPebble03","SunlitShelf","Pebblefin",214,-10,65,"ShelfSchoolA"),
	site("ShelfPebble04","SunlitShelf","Pebblefin",206,-14,69,"ShelfSchoolA"),
	site("ShelfPebble05","SunlitShelf","Pebblefin",243,-12,87,"ShelfSchoolB"),
	site("ShelfPebble06","SunlitShelf","Pebblefin",250,-15,91,"ShelfSchoolB"),
	site("ShelfPebble07","SunlitShelf","Pebblefin",257,-12,97,"ShelfSchoolB"),
	site("ShelfPebble08","SunlitShelf","Pebblefin",250,-10,100,"ShelfSchoolB"),
	site("ShelfDart01","SunlitShelf","Dartfin",270,-13,45),
	site("ShelfDart02","SunlitShelf","Dartfin",284,-17,92),
	site("ShelfDart03","SunlitShelf","Dartfin",307,-12,112),
	site("ShelfDart04","SunlitShelf","Dartfin",230,-17,128),
	site("RootDart01","Rootmaze","Dartfin",393,-25,92),
	site("RootDart02","Rootmaze","Dartfin",416,-27,110),
	site("RootDart03","Rootmaze","Dartfin",469,-28,112),
	site("RootBristle01","Rootmaze","Bristleback",397,-38,169),
	site("RootBristle02","Rootmaze","Bristleback",416,-42,185),
	site("RootBristle03","Rootmaze","Bristleback",490,-34,135),
	site("RootAnchor01","Rootmaze","Anchorjaw",375,-43,99),
	site("RootAnchor02","Rootmaze","Anchorjaw",486,-43,155),
	site("GrottoAnchor01","DeepGrotto","Anchorjaw",514,-75,213),
	site("GrottoAnchor02","DeepGrotto","Anchorjaw",541,-87,199),
	site("GrottoAnchor03","DeepGrotto","Anchorjaw",605,-99,282),
	site("GrottoAnchor04","DeepGrotto","Anchorjaw",619,-96,250),
	site("SaltNeedle01","SaltglassReach","Needlefin",222,-15,-257),
	site("SaltNeedle02","SaltglassReach","Needlefin",268,-16,-241),
	site("SaltNeedle03","SaltglassReach","Needlefin",340,-19,-236),
	site("SaltNeedle04","SaltglassReach","Needlefin",371,-18,-321),
	site("SaltGlow01","SaltglassReach","Glowgill",243,-29,-292),
	site("SaltGlow02","SaltglassReach","Glowgill",307,-33,-279),
	site("SaltGlow03","SaltglassReach","Glowgill",343,-31,-329),
	site("SaltGlow04","SaltglassReach","Glowgill",204,-24,-300),
}
local spawnByZone={}
for _,s in ipairs(WorldConfig.SpawnSites) do
	spawnByZone[s.ZoneId]=spawnByZone[s.ZoneId] or {};table.insert(spawnByZone[s.ZoneId],s)
end

function WorldConfig.GetZone(id) return zoneById[id] end
function WorldConfig.GetSpawnSites(id) return spawnByZone[id] or {} end
function WorldConfig.GetPlot(id) return WorldConfig.PlotCenters[id] end
function WorldConfig.GetRoom(id) return WorldConfig.Rooms[id] end
function WorldConfig.GetTank(id) return WorldConfig.Tanks[id] end
function WorldConfig.DecorationSockets(roomId)
	local r=WorldConfig.Rooms[roomId];if not r then return {} end
	local sockets={}
	-- Each corner reserved for small decorative module footprints; not door lane or tank.
	for index,p in ipairs({{-1,-1},{1,-1},{-1,1},{1,1}}) do
		sockets[index]={Id=string.format("Decor_%s_%02d",roomId,index),Position=v(p[1]*(r.Size.X*.5-1.5),.12,p[2]*(r.Size.Z*.5-1.5)),MaxRadius=1.15}
	end
	return sockets
end

function WorldConfig.RegionAt(position)
	local x,y,z=xyz(position); if not x then return nil end
	-- The equality plane belongs to freshwater to give a deterministic exact boundary sample.
	local r= z < WorldConfig.Gate.BoundaryZ and WorldConfig.Regions.Saltwater or WorldConfig.Regions.Freshwater
	if x>=r.MinX and x<=r.MaxX and y>=r.MinY and y<=r.MaxY and z>=r.MinZ and z<=r.MaxZ then return r end
	return nil
end

function WorldConfig.ZoneAt(position)
	local x,y,z=xyz(position); if not x then return nil end
	for _,zone in ipairs(WorldConfig.Zones) do
		local c,h=zone.Center,zone.HalfExtents
		if math.abs(x-c.X)<=h.X and math.abs(y-c.Y)<=h.Y and math.abs(z-c.Z)<=h.Z then return zone end
	end
	return nil
end

local frameRules={
	GUPPY={Certifications={Freshwater=true},DepthRating=60},
	MANTA={Certifications={Saltwater=true},DepthRating=75},
	TORTOISE={Certifications={Freshwater=true,Brackish=true},DepthRating=90},
	KRAKEN={Certifications={Freshwater=true,Saltwater=true},DepthRating=145,DeepPressure=true},
}
local function frameInfo(frame)
	if type(frame)=="string" then
		local key=string.match(string.upper(frame),"^[A-Z]+");return key and frameRules[key] or nil
	end
	if type(frame)~="table" then return nil end
	-- The server supplies authoritative frame catalog data, never client-created stats.
	local key=frame.Id or frame.FrameId or frame.Name
	local baseline=type(key)=="string" and frameInfo(key) or nil
	local cert=frame.Water or frame.Certifications or frame.WaterCertifications or frame.WaterTypes or (baseline and baseline.Certifications)
	local depth=frame.Depth or frame.DepthRating or frame.MaxDepth or (baseline and baseline.DepthRating)
	if type(cert)~="table" or not finite(depth) then return nil end
	return {Certifications=cert,DepthRating=depth,DeepPressure=frame.DeepPressure==true or (baseline and baseline.DeepPressure==true)}
end
local function hasCert(cert,water)
	if cert[water]==true then return true end
	for _,key in ipairs(cert) do if key==water then return true end end
	return false
end
function WorldConfig.CanOccupy(frame,position)
	local x,y,_z=xyz(position);if not x then return false,"InvalidPosition" end
	local info=frameInfo(frame);if not info then return false,"InvalidFrame" end
	local region=WorldConfig.RegionAt(position);if not region then return false,"OutsideRegion" end
	if not hasCert(info.Certifications,region.WaterType) then return false,region.WaterType.."CertificationRequired" end
	if -y>info.DepthRating then return false,"DepthRatingExceeded" end
	-- Deep-pressure rating only required inside marked Grotto deep survey/boss habitat, not a salinity type.
	local zone=WorldConfig.ZoneAt(position)
	if zone and zone.DeepPressureBelowY and y<zone.DeepPressureBelowY and not info.DeepPressure then return false,"DeepPressureRequired" end
	return true,region.Id
end
function WorldConfig.CanTraverse(frame,fromPos,toPos,hullExtent)
	local ax,ay,az=xyz(fromPos);local bx,by,bz=xyz(toPos)
	if ax==nil or bx==nil then return false,"InvalidPosition" end
	local ok,reason=WorldConfig.CanOccupy(frame,toPos);if not ok then return false,reason end
	local startOk,startReason=WorldConfig.CanOccupy(frame,fromPos)
	if not startOk then return false,startReason end
	local gate=WorldConfig.Gate;local ca=az<gate.BoundaryZ;local cb=bz<gate.BoundaryZ
	if ca~=cb then
		local t=(gate.BoundaryZ-az)/(bz-az);local x=ax+(bx-ax)*t;local y=ay+(by-ay)*t
		local ex,ey=0,0
		if type(hullExtent)=="number" and finite(hullExtent) then ex=math.max(0,hullExtent);ey=ex
		elseif hullExtent~=nil then
			local hx,hy=xyz(hullExtent);if hx and hy then ex=math.max(0,hx);ey=math.max(0,hy) end
		end
		if x-ex<gate.MinX or x+ex>gate.MaxX or y-ey<gate.MinY or y+ey>gate.MaxY then return false,"UseWaterGate" end
	end
	return true,reason
end

function WorldConfig.IsSpawnSiteSafe(siteRecord,extraRadius)
	if type(siteRecord)~="table" then return false,"InvalidSite" end
	local x,y,z=xyz(siteRecord.Position);if not x then return false,"InvalidPosition" end
	local zone=zoneById[siteRecord.ZoneId];if not zone then return false,"InvalidZone" end
	local radius=math.max(0,tonumber(extraRadius) or siteRecord.SafeRadius or 0)
	local c,h=zone.Center,zone.HalfExtents
	-- Sites must be inside the water region and above the explicit floor. Vertical corridor need not be
	-- as wide as horizontal school bounds, but target centers never start outside habitat.
	if math.abs(x-c.X)+radius>h.X or math.abs(z-c.Z)+radius>h.Z or math.abs(y-c.Y)>h.Y or y-radius<zone.FloorY then return false,"OutsideHabitat" end
	local region=WorldConfig.RegionAt(siteRecord.Position)
	if not region or region.WaterType~=zone.WaterType then return false,"WaterTypeMismatch" end
	for _,prop in ipairs(WorldConfig.HabitatSites) do
		if prop.ZoneId==zone.Id and not (prop.Decorative==true and prop.VisualHeight and y-radius>=prop.Position.Y+prop.VisualHeight) then
			local dx,dz=x-prop.Position.X,z-prop.Position.Z
			-- conservative horizontal exclusion only for currently authored large props
			if dx*dx+dz*dz<(prop.AvoidRadius+radius)^2 then return false,"LandmarkClearance:"..prop.Id end
		end
	end
	return true
end

return WorldConfig
