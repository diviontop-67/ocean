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

WorldConfig.Version=2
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

-- One analytic geometry contract for physical world, chart, events and
-- ecology. Region AABBs are broad extents only (not water predicates).
WorldConfig.Radial={
	Center=v(0,0,0),SouthMinZ=0,InnerRadius=180,OuterRadius=580,Segments=64,
	NorthApron={MinX=-165,MaxX=415,MinZ=-145,MaxZ=0},
	FloorKnots={{Radius=0,Y=-27},{Radius=270,Y=-27},{Radius=300,Y=-55},{Radius=380,Y=-55},{Radius=430,Y=-125},{Radius=580,Y=-125}},
	NorthFloorRamp={StartZ=-100,EndZ=-145,EndY=-25},
	SaltFloorRamp={StartZ=-145,EndZ=-175,Y0=-25,Y1=-48},
	SaltReef={MinX=182,MaxX=388,MinZ=-345,MaxZ=-175,FloorY=-48,OuterFloorY=-85,Ramp=18},
	FloorCollisionMargin=.25,
}
WorldConfig.Regions={
	Freshwater={Id="StormglassBasin",WaterType="Freshwater",Shape="SouthDiscAndApron",ReferencePosition=v(205,-14,62),MinX=-580,MaxX=580,MinZ=-145,MaxZ=580,MinY=-145,MaxY=0},
	Saltwater={Id="SaltglassReach",WaterType="Saltwater",Shape="Box",ReferencePosition=v(285,-24,-260),MinX=155,MaxX=415,MinZ=-365,MaxZ=-145,MinY=-85,MaxY=0},
}
WorldConfig.Gate={Id="SaltglassGate",Center=v(235,-14,-145),BoundaryZ=-145,MinX=219,MaxX=251,MinY=-24,MaxY=-4.4,HalfLength=5,ArtScale=1.3,ArtFloorY=-25,WallSpans={{MinX=-165,MaxX=219},{MinX=251,MaxX=415}},From="StormglassBasin",To="SaltglassReach"}
WorldConfig.Zones={
	{Id="SunlitShelf",Name="Sunlit Shelf",WaterType="Freshwater",Shape="SouthRing",InnerRadius=180,OuterRadius=285,MinY=-25,MaxY=-3,Center=v(0,-14,142.5),HalfExtents=v(285,11,142.5),ReferencePosition=v(205,-14,62),FloorY=-27,Palette="Sunlit",Species={"Pebblefin","Dartfin"}},
	{Id="Rootmaze",Name="Rootmaze",WaterType="Freshwater",Shape="SouthRing",InnerRadius=285,OuterRadius=405,MinY=-52,MaxY=-18,Center=v(0,-35,202.5),HalfExtents=v(405,17,202.5),ReferencePosition=v(175,-35,303.1),FloorY=-55,Palette="Roots",Species={"Dartfin","Bristleback","Anchorjaw"}},
	{Id="DeepGrotto",Name="Deep Grotto",WaterType="Freshwater",Shape="SouthRing",InnerRadius=405,OuterRadius=580,MinY=-118,MaxY=-48,Center=v(0,-83,290),HalfExtents=v(580,35,290),ReferencePosition=v(150,-83,480),FloorY=-125,Palette="Grotto",Species={"Anchorjaw"},DeepPressureBelowY=-64},
	{Id="SaltglassReach",Name="Saltglass Reach",WaterType="Saltwater",Shape="Box",MinX=182,MaxX=388,MinZ=-345,MaxZ=-175,MinY=-45,MaxY=-3,Center=v(285,-24,-260),HalfExtents=v(103,21,85),ReferencePosition=v(285,-24,-260),FloorY=-48,Palette="Reef",Species={"Needlefin","Glowgill"}},
}
WorldConfig.Radial.Bands={WorldConfig.Zones[1],WorldConfig.Zones[2],WorldConfig.Zones[3]}
local zoneById={}
for _,zone in ipairs(WorldConfig.Zones) do zoneById[zone.Id]=zone end
WorldConfig.FreshSurveyPoint=v(279.61,-48,333.23)
WorldConfig.DeepSurveyPoint=WorldConfig.FreshSurveyPoint
WorldConfig.SaltSurveyPoint=v(265,-15,-222)
WorldConfig.MiremawAnchor=v(461.33,-78.5,205.40)
WorldConfig.MiremawArena={Center=WorldConfig.MiremawAnchor,HalfExtents=v(38,13,38),MaxCenterOffset=v(6,2.5,6),MinBodyClearY=-92.3,MaxEncounterHalfHeight=10.3,MaxEncounterLength=60}
-- Every event disk fits its actual region, stays off the island/gate and
-- avoids the private boss arena. The active signed depth interval naturally
-- clips at the actual seabed, never extending gameplay into solid ground.
WorldConfig.EventSites={
	Stormfront={{C=v(315,-16,246),R=88,W="Freshwater"},{C=v(-280,-25,285),R=84,W="Freshwater"},{C=v(315,-17,-287),R=60,W="Saltwater"}},
	Whirlpool={{C=v(240,-27,380),R=56,W="Freshwater"},{C=v(-355,-25,290),R=52,W="Freshwater"},{C=v(325,-18,-261),R=46,W="Saltwater"}},
	SiltBloom={{C=v(202,-31,407),R=66,W="Freshwater"},{C=v(-240,-28,375),R=58,W="Freshwater"},{C=v(315,-23,-287),R=45,W="Saltwater"}},
}
-- Each habitat asset has conservative simple collision proxy volumes and a spawn avoidance radius.
-- This catalogue is used by the actual builder and spawn clearance audit, not a visual-only guess.
WorldConfig.HabitatSites={
	{Id="ShelfRockArch",ZoneId="SunlitShelf",Template="Habitat_FreshRootArch_A",Position=v(180.58,-27,162.6),Yaw=24,Scale=.66,AvoidRadius=9},
	{Id="ShelfLogA",ZoneId="SunlitShelf",Template="Habitat_FreshLog_A",Position=v(-74.9,-27,205.79),Yaw=27,Scale=1,AvoidRadius=8},
	{Id="ShelfRockA",ZoneId="SunlitShelf",Template="Habitat_FreshBoulder_A",Position=v(-222.15,-27,123.14),Yaw=22,Scale=1,AvoidRadius=8},
	{Id="ShelfPlantA",ZoneId="SunlitShelf",Template="Habitat_FreshReeds_A",Position=v(53.58,-27,199.95),Yaw=0,Scale=1,AvoidRadius=5},
	{Id="RootArchMain",ZoneId="Rootmaze",Template="Habitat_FreshRootArch_A",Position=v(175,-55,303.11),Yaw=0,Scale=1.55,AvoidRadius=17},
	{Id="RootArchWest",ZoneId="Rootmaze",Template="Habitat_FreshRootArch_A",Position=v(-200.43,-55,275.87),Yaw=90,Scale=1.10,AvoidRadius=12},
	{Id="RootLog",ZoneId="Rootmaze",Template="Habitat_FreshLog_A",Position=v(311.77,-55,180),Yaw=30,Scale=1.6,AvoidRadius=14},
	{Id="RootBoulder",ZoneId="Rootmaze",Template="Habitat_FreshBoulder_A",Position=v(-321.15,-55,123.28),Yaw=52,Scale=2,AvoidRadius=12},
	{Id="GrottoDoor",ZoneId="DeepGrotto",Template="Habitat_GrottoArch_A",Position=v(163.49,-125,449.17),Yaw=0,Scale=2.0,AvoidRadius=23},
	{Id="GrottoRocks",ZoneId="DeepGrotto",Template="Habitat_FreshBoulder_A",Position=v(-347.95,-125,386.44),Yaw=40,Scale=2.4,AvoidRadius=16},
	{Id="GrottoPlantsA",ZoneId="DeepGrotto",Template="Habitat_GrottoGlow_A",Position=v(-162.7,-125,423.85),Yaw=0,Scale=1.8,AvoidRadius=8},
	{Id="ReefArch",ZoneId="SaltglassReach",Template="Habitat_SeaArch_A",Position=v(285,-48,-318),Yaw=0,Scale=1.6,AvoidRadius=17},
	{Id="ReefClusterA",ZoneId="SaltglassReach",Template="Habitat_ReefHead_A",Position=v(216,-48,-218),Yaw=25,Scale=1.3,AvoidRadius=9},
	{Id="ReefClusterB",ZoneId="SaltglassReach",Template="Habitat_ReefHead_A",Position=v(356,-48,-284),Yaw=65,Scale=1.8,AvoidRadius=12},
	{Id="ReefKelp",ZoneId="SaltglassReach",Template="Habitat_SeaKelp_A",Position=v(234,-48,-320),Yaw=20,Scale=1.3,AvoidRadius=7},
	{Id="ResearchMarker",ZoneId="SaltglassReach",Template="Habitat_ResearchMarker_A",Position=v(325,-48,-207),Yaw=30,Scale=1.0,AvoidRadius=7},
	{Id="SunlitShelf_ShelfGarden_A_01",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(169.61,-27,105.98),Yaw=8,Scale=1.0,AvoidRadius=5.10,VisualHeight=4.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_02",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(142.7,-27,170.06),Yaw=21,Scale=1.15,AvoidRadius=5.86,VisualHeight=4.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_03",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(236.71,-27,50.31),Yaw=45,Scale=0.82,AvoidRadius=4.18,VisualHeight=3.28,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_04",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(164.55,-27,196.11),Yaw=66,Scale=1.25,AvoidRadius=6.38,VisualHeight=5.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_05",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(-4.42,-27,252.96),Yaw=12,Scale=0.95,AvoidRadius=4.84,VisualHeight=3.80,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_06",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(-169.82,-27,182.11),Yaw=80,Scale=0.9,AvoidRadius=4.59,VisualHeight=3.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_A_07",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_A",Position=v(-175.72,-27,105.58),Yaw=122,Scale=0.83,AvoidRadius=4.23,VisualHeight=3.32,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_01",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(-105.63,-27,198.66),Yaw=90,Scale=1.1,AvoidRadius=5.61,VisualHeight=4.40,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_02",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(127.71,-27,204.38),Yaw=33,Scale=1.0,AvoidRadius=5.10,VisualHeight=4.00,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_03",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(-249.55,-27,35.07),Yaw=45,Scale=0.9,AvoidRadius=4.59,VisualHeight=3.60,Decorative=true},
	{Id="SunlitShelf_ShelfGarden_B_04",ZoneId="SunlitShelf",Template="Habitat_ShelfGarden_B",Position=v(-18.3,-27,209.2),Yaw=8,Scale=0.88,AvoidRadius=4.49,VisualHeight=3.52,Decorative=true},
	{Id="Rootmaze_RootBed_A_01",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(258.85,-55,181.25),Yaw=12,Scale=1.05,AvoidRadius=5.46,VisualHeight=3.99,Decorative=true},
	{Id="Rootmaze_RootBed_A_02",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(317.22,-55,90.96),Yaw=40,Scale=1.2,AvoidRadius=6.24,VisualHeight=4.56,Decorative=true},
	{Id="Rootmaze_RootBed_A_03",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(67.99,-55,319.85),Yaw=52,Scale=1.0,AvoidRadius=5.20,VisualHeight=3.80,Decorative=true},
	{Id="Rootmaze_RootBed_A_04",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(50.1,-55,356.5),Yaw=85,Scale=1.1,AvoidRadius=5.72,VisualHeight=4.18,Decorative=true},
	{Id="Rootmaze_RootBed_A_05",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(-108.16,-55,332.87),Yaw=6,Scale=1.15,AvoidRadius=5.98,VisualHeight=4.37,Decorative=true},
	{Id="Rootmaze_RootBed_A_06",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(-308.63,-55,200.43),Yaw=120,Scale=1.3,AvoidRadius=6.76,VisualHeight=4.94,Decorative=true},
	{Id="Rootmaze_RootBed_A_07",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(-325.72,-55,69.23),Yaw=55,Scale=1.1,AvoidRadius=5.72,VisualHeight=4.18,Decorative=true},
	{Id="Rootmaze_RootBed_A_08",ZoneId="Rootmaze",Template="Habitat_RootBed_A",Position=v(-210.78,-55,234.09),Yaw=130,Scale=0.9,AvoidRadius=4.68,VisualHeight=3.42,Decorative=true},
	{Id="Rootmaze_RootOverhang_A_01",ZoneId="Rootmaze",Template="Habitat_RootOverhang_A",Position=v(118.75,-55,293.92),Yaw=28,Scale=0.9,AvoidRadius=9.45,VisualHeight=7.65,Decorative=false},
	{Id="Rootmaze_RootOverhang_A_02",ZoneId="Rootmaze",Template="Habitat_RootOverhang_A",Position=v(261.63,-55,261.63),Yaw=100,Scale=0.89,AvoidRadius=9.35,VisualHeight=7.57,Decorative=false},
	{Id="DeepGrotto_GrottoGarden_A_01",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(296.54,-125,341.13),Yaw=10,Scale=1.4,AvoidRadius=5.60,VisualHeight=5.46,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_02",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(245,-125,424.35),Yaw=54,Scale=1.5,AvoidRadius=6.00,VisualHeight=5.85,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_03",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(19.19,-125,549.66),Yaw=120,Scale=1.7,AvoidRadius=6.80,VisualHeight=6.63,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_04",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(-481.25,-125,224.41),Yaw=30,Scale=2.0,AvoidRadius=8.00,VisualHeight=7.80,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_05",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(-488.14,-125,42.71),Yaw=82,Scale=1.8,AvoidRadius=7.20,VisualHeight=7.02,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_06",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(-311.15,-125,345.56),Yaw=42,Scale=1.6,AvoidRadius=6.40,VisualHeight=6.24,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_07",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(-212.56,-125,500.75),Yaw=28,Scale=1.65,AvoidRadius=6.60,VisualHeight=6.43,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_08",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(381.84,-125,381.84),Yaw=80,Scale=1.4,AvoidRadius=5.60,VisualHeight=5.46,Decorative=true},
	{Id="DeepGrotto_GrottoGarden_A_09",ZoneId="DeepGrotto",Template="Habitat_GrottoGarden_A",Position=v(31.39,-125,448.9),Yaw=33,Scale=1.9,AvoidRadius=7.60,VisualHeight=7.41,Decorative=true},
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
	site("ShelfPebble01","SunlitShelf","Pebblefin",203.7,-11,60.1,"ShelfSchoolA"),
	site("ShelfPebble02","SunlitShelf","Pebblefin",208.3,-12,60.4,"ShelfSchoolA"),
	site("ShelfPebble03","SunlitShelf","Pebblefin",204.8,-10.5,64,"ShelfSchoolA"),
	site("ShelfPebble04","SunlitShelf","Pebblefin",207.8,-12.5,64.4,"ShelfSchoolA"),
	site("ShelfPebble05","SunlitShelf","Pebblefin",43.88,-11,235.65,"ShelfSchoolB"),
	site("ShelfPebble06","SunlitShelf","Pebblefin",48.48,-12,235.95,"ShelfSchoolB"),
	site("ShelfPebble07","SunlitShelf","Pebblefin",44.98,-10.5,239.55,"ShelfSchoolB"),
	site("ShelfPebble08","SunlitShelf","Pebblefin",47.98,-12.5,239.95,"ShelfSchoolB"),
	site("ShelfDart01","SunlitShelf","Dartfin",251.31,-13,62.66),
	site("ShelfDart02","SunlitShelf","Dartfin",226.53,-17,125.57),
	site("ShelfDart03","SunlitShelf","Dartfin",-203.65,-12,153.46),
	site("ShelfDart04","SunlitShelf","Dartfin",-38.55,-17,218.63),
	site("RootDart01","Rootmaze","Dartfin",289.28,-25,116.88),
	site("RootDart02","Rootmaze","Dartfin",-30.07,-27,343.69),
	site("RootDart03","Rootmaze","Dartfin",-278.68,-28,250.92),
	site("RootBristle01","Rootmaze","Bristleback",201.94,-38,258.47),
	site("RootBristle02","Rootmaze","Bristleback",-25.18,-42,360.12),
	site("RootBristle03","Rootmaze","Bristleback",-351.45,-34,127.92),
	site("RootAnchor01","Rootmaze","Anchorjaw",321.06,-43,92.06),
	site("RootAnchor02","Rootmaze","Anchorjaw",-150.49,-43,338.01),
	site("GrottoAnchor01","DeepGrotto","Anchorjaw",307.8,-75,341.85),
	site("GrottoAnchor02","DeepGrotto","Anchorjaw",124.59,-87,499.7),
	site("GrottoAnchor03","DeepGrotto","Anchorjaw",-237.08,-99,445.89),
	site("GrottoAnchor04","DeepGrotto","Anchorjaw",-476.67,-96,264.22),
	site("SaltNeedle01","SaltglassReach","Needlefin",222,-15,-257),
	site("SaltNeedle02","SaltglassReach","Needlefin",268,-16,-241),
	site("SaltNeedle03","SaltglassReach","Needlefin",340,-19,-236),
	site("SaltNeedle04","SaltglassReach","Needlefin",371,-18,-321),
	site("SaltGlow01","SaltglassReach","Glowgill",243,-29,-292),
	site("SaltGlow02","SaltglassReach","Glowgill",307,-33,-279),
	site("SaltGlow03","SaltglassReach","Glowgill",343,-31,-329),
	site("SaltGlow04","SaltglassReach","Glowgill",204,-24,-300),
}
-- Optional compatibility-stage fish. Original 32 spawn rows and their
-- seeds/IDs remain exactly unchanged. These two separately certified
-- freshwater pockets are not live until the server enables the extension.
WorldConfig.ZebraSpawnSites={
 site("ZebraRootEast01","Rootmaze","ZebraAngelfish",280,-30,185),
 site("ZebraRootWest01","Rootmaze","ZebraAngelfish",-235,-30,235),
}
function WorldConfig.GetEncounterSpawnSites(enableZebra)
 local out=table.clone(WorldConfig.SpawnSites)
 if enableZebra==true then
  for _,row in ipairs(WorldConfig.ZebraSpawnSites)do table.insert(out,row)end
 end
 return out
end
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

-- Canonical geometry. Every map, environment and movement consumer uses
-- these predicates. AABBs are broad extents and cannot establish membership.
local R=WorldConfig.Radial
local fresh,salt=WorldConfig.Regions.Freshwater,WorldConfig.Regions.Saltwater
local eps=1e-7
local function xz(p,z)
 if finite(p)and finite(z)then return p,z end
 local x,_,zz=xyz(p);return x,zz
end
local function insideRect(x,z,b)
 return x>=b.MinX and x<=b.MaxX and z>=b.MinZ and z<=b.MaxZ
end
local function radius(x,z)return math.sqrt(x*x+z*z)end
local function rawRegion(x,z)
 if z>=0 then
  return if x*x+z*z<=(R.OuterRadius+.0001)^2 then fresh else nil
 elseif z>=R.NorthApron.MinZ then
  return if insideRect(x,z,R.NorthApron)then fresh else nil
 else
  return if insideRect(x,z,salt)then salt else nil
 end
end
local function shorePolygon()
 local points={}
 local island=WorldConfig.Island;local c,h=island.Center,island.HalfExtents
 local function signed(n)return (n<0 and -1 or 1)*math.abs(n)^.48 end
 for i=0,63 do
  local a=i*math.pi*2/64
  local jitter=1+.012*math.sin(a*7)+.008*math.cos(a*11)
  local dz=.03*math.sin(a*9)
  local factor=.92+.07*math.clamp((-c.Y+4.5-dz)/2.9,0,1)
  points[#points+1]=v(c.X+h.X*signed(math.cos(a))*factor*jitter,0,c.Z-h.Z*signed(math.sin(a))*factor*jitter)
 end
 return points
end
local coast=shorePolygon()
local core={MinX=-125,MaxX=125,MinZ=-101,MaxZ=101}
WorldConfig.IslandCollisionFootprint=core
function WorldConfig.ShorePolygon()return shorePolygon()end
local function distanceSegment2(x,z,a,b)
 local dx,dz=b.X-a.X,b.Z-a.Z
 local t=math.clamp(((x-a.X)*dx+(z-a.Z)*dz)/math.max(eps,dx*dx+dz*dz),0,1)
 return (x-a.X-dx*t)^2+(z-a.Z-dz*t)^2
end
local function landPoint(x,z)
 if insideRect(x,z,core)then return true end
 if math.abs(x)>140 or math.abs(z)>115 then return false end
 local inside=false
 for i,a in ipairs(coast)do
  local b=coast[i%#coast+1]
  if distanceSegment2(x,z,a,b)<=eps then return true end
  if (a.Z>z)~=(b.Z>z)and x<(b.X-a.X)*(z-a.Z)/(b.Z-a.Z)+a.X then inside=not inside end
 end
 return inside
end
function WorldConfig.IsLand(position,z)
 local x,zz=xz(position,z);return x~=nil and landPoint(x,zz)
end
local function landDisk(x,z,r)
 if landPoint(x,z)then return true end
 local dx=math.max(core.MinX-x,0,x-core.MaxX)
 local dz=math.max(core.MinZ-z,0,z-core.MaxZ)
 if dx*dx+dz*dz<=r*r then return true end
 if math.abs(x)>140+r or math.abs(z)>115+r then return false end
 for i,a in ipairs(coast)do if distanceSegment2(x,z,a,coast[i%#coast+1])<=r*r then return true end end
 return false
end
local function rectIntersectsSegment(x0,x1,z0,z1,a,b)
 local dx,dz=b.X-a.X,b.Z-a.Z;local lo,hi=0,1
 for _,pair in ipairs({{-dx,a.X-x0},{dx,x1-a.X},{-dz,a.Z-z0},{dz,z1-a.Z}})do
  local p,q=pair[1],pair[2]
  if math.abs(p)<eps then if q<0 then return false end
  elseif p<0 then lo=math.max(lo,q/p)
  else hi=math.min(hi,q/p)end
  if lo>hi then return false end
 end
 return true
end
local function landBox(x0,x1,z0,z1)
 if x1>=core.MinX and x0<=core.MaxX and z1>=core.MinZ and z0<=core.MaxZ then return true end
 if x0>140 or x1< -140 or z0>115 or z1< -115 then return false end
 if landPoint(x0,z0)or landPoint(x0,z1)or landPoint(x1,z0)or landPoint(x1,z1)then return true end
 for i,a in ipairs(coast)do if rectIntersectsSegment(x0,x1,z0,z1,a,coast[i%#coast+1])then return true end end
 return false
end
function WorldConfig.RegionFootprintAt(position,z)
 local x,zz=xz(position,z);if not x or landPoint(x,zz)then return nil end
 return rawRegion(x,zz)
end
function WorldConfig.ZoneFootprintAt(position,z)
 local x,zz=xz(position,z);if not x then return nil end
 local region=WorldConfig.RegionFootprintAt(x,zz);if not region then return nil end
 if region==salt then
  local q=zoneById.SaltglassReach;return if insideRect(x,zz,q)then q else nil
 elseif zz>=0 then
  local r=radius(x,zz)
  for i,b in ipairs(R.Bands)do
   if r>=b.InnerRadius and (r<b.OuterRadius or i==#R.Bands and r<=b.OuterRadius+eps)then return b end
  end
 end
 return nil
end
local function radialFloor(r)
 local knots=R.FloorKnots
 for i=2,#knots do
  local a,b=knots[i-1],knots[i]
  if r<=b.Radius then return a.Y+(b.Y-a.Y)*math.clamp((r-a.Radius)/(b.Radius-a.Radius),0,1)end
 end
 return knots[#knots].Y
end
local function saltBed(x,z)
 local b=R.SaltReef
 local outside=math.max(0,b.MinX-x,x-b.MaxX,b.MinZ-z)
 return b.FloorY+(b.OuterFloorY-b.FloorY)*math.clamp(outside/b.Ramp,0,1)
end
local function northDatum(x,z)
 local base=radialFloor(math.abs(x));local blend=R.NorthFloorRamp
 local t=math.clamp((blend.StartZ-z)/(blend.StartZ-blend.EndZ),0,1)
 return base+(blend.EndY-base)*t
end
local function saltDatum(x,z)
 local blend=R.SaltFloorRamp;local y=saltBed(x,z)
 local t=math.clamp((blend.StartZ-z)/(blend.StartZ-blend.EndZ),0,1)
 return blend.Y0+(y-blend.Y0)*t
end
-- Native-scale piecewise planar apron/cove beds. The canonical cell
-- diagonal is the lower of the two interpolants; source and collision
-- consume these same vertices instead of tessellating a hidden bilinear
-- surface. Matching edges are continuous, including the gate at -25.
local function bedCells(xs,zs,datum)
 local out={}
 for i=1,#xs-1 do for j=1,#zs-1 do
  local x0,x1,z0,z1=xs[i],xs[i+1],zs[j],zs[j+1]
  local a,b,c,d=v(x0,datum(x0,z0),z0),v(x1,datum(x1,z0),z0),v(x1,datum(x1,z1),z1),v(x0,datum(x0,z1),z1)
  out[#out+1]={A=a,B=b,C=c,D=d,MinX=x0,MaxX=x1,MinZ=z0,MaxZ=z1,AC=a.Y+c.Y<=b.Y+d.Y}
 end end
 return out
end
R.NorthFloorCells=bedCells({R.NorthApron.MinX,0,270,300,380,R.NorthApron.MaxX},{R.NorthFloorRamp.EndZ,R.NorthFloorRamp.StartZ,0},northDatum)
local sb=R.SaltReef
R.SaltFloorCells=bedCells({salt.MinX,sb.MinX-sb.Ramp,sb.MinX,sb.MaxX,sb.MaxX+sb.Ramp,salt.MaxX},{salt.MinZ,sb.MinZ-sb.Ramp,sb.MinZ,sb.MaxZ,salt.MaxZ},saltDatum)
local function cellY(c,x,z)
 local u=math.clamp((x-c.MinX)/(c.MaxX-c.MinX),0,1)
 local t=math.clamp((z-c.MinZ)/(c.MaxZ-c.MinZ),0,1)
 local a,b,d,e=c.A.Y,c.B.Y,c.D.Y,c.C.Y
 if c.AC then
  if t<=u then return a*(1-u)+b*(u-t)+e*t end
  return a*(1-t)+d*(t-u)+e*u
 elseif u+t<=1 then return a*(1-u-t)+b*u+d*t end
 return b*(1-t)+d*(1-u)+e*(u+t-1)
end
local function gridFloor(cells,x,z)
 for _,c in ipairs(cells)do if insideRect(x,z,c)then return cellY(c,x,z)end end
 return nil
end
local function floorFor(x,z,region)
 if region==fresh then return if z>=0 then radialFloor(radius(x,z))else gridFloor(R.NorthFloorCells,x,z)
 elseif region==salt then return gridFloor(R.SaltFloorCells,x,z)end
 return nil
end
-- Bed datum is defined below the island too, for its physical foundation.
-- Water membership separately excludes the island's actual occupied column.
function WorldConfig.FloorAt(position,z)
 local x,zz=xz(position,z);if not x then return nil end
 return floorFor(x,zz,rawRegion(x,zz))
end
function WorldConfig.RegionAt(position)
 local x,y,z=xyz(position);if not x or y>WorldConfig.WaterlineY then return nil end
 local region=WorldConfig.RegionFootprintAt(x,z)
 local floor=region and floorFor(x,z,region)
 return if floor and y>=floor-eps and y>=region.MinY then region else nil
end
function WorldConfig.ZoneAt(position)
 local x,y,z=xyz(position);if not x or not WorldConfig.RegionAt(position)then return nil end
 local zone=WorldConfig.ZoneFootprintAt(x,z)
 return if zone and y>=zone.MinY and y<=zone.MaxY then zone else nil
end
local function regionRecord(id)
 if id==fresh or id==fresh.Id or id=="Freshwater"then return fresh end
 if id==salt or id==salt.Id or id=="Saltwater"then return salt end
 return nil
end
local function zoneRecord(id)
 if type(id)=="table"then local q=zoneById[id.Id];return if q==id then q else nil end
 return zoneById[id]
end
local function halfExtent(h)
 if h==nil then return 0,0,0 end
 if finite(h)and h>=0 then return h,h,h end
 local x,y,z=xyz(h);if x and x>=0 and y>=0 and z>=0 then return x,y,z end
 return nil
end
local function rectBounds(x0,x1,z0,z1,b)
 return x0>=b.MinX-eps and x1<=b.MaxX+eps and z0>=b.MinZ-eps and z1<=b.MaxZ+eps
end
local function maxR2(x0,x1,z0,z1)return math.max(x0*x0,x1*x1)+math.max(z0*z0,z1*z1)end
local function minR(x0,x1,z0,z1)
 return radius(math.clamp(0,x0,x1),math.clamp(0,z0,z1))
end
local function freshBox(x0,x1,z0,z1)
 if z0<R.NorthApron.MinZ-eps then return false end
 if z0<0 and not rectBounds(x0,x1,z0,math.min(0,z1),R.NorthApron)then return false end
 if z1>=0 and maxR2(x0,x1,math.max(0,z0),z1)>R.OuterRadius^2+eps then return false end
 return true
end
function WorldConfig.RegionContainsBox(id,position,h)
 local region=regionRecord(id);local x,z=xz(position);local ex,_,ez=halfExtent(h)
 if not region or not x or not ex or landBox(x-ex,x+ex,z-ez,z+ez)then return false end
 if ex==0 and ez==0 then return WorldConfig.RegionFootprintAt(x,z)==region end
 if region==fresh then return freshBox(x-ex,x+ex,z-ez,z+ez)end
 return z-ez>=salt.MinZ-eps and z+ez<=salt.MaxZ+eps and rectBounds(x-ex,x+ex,z-ez,z+ez,salt)
end
function WorldConfig.ZoneContainsBox(id,position,h)
 local zone=zoneRecord(id);local x,z=xz(position);local ex,_,ez=halfExtent(h)
 if not zone or not x or not ex or not WorldConfig.RegionContainsBox(zone.WaterType,position,h)then return false end
 if ex==0 and ez==0 then return WorldConfig.ZoneFootprintAt(x,z)==zone end
 if zone.Shape=="Box"then return rectBounds(x-ex,x+ex,z-ez,z+ez,zone)end
 return z-ez>=0 and minR(x-ex,x+ex,z-ez,z+ez)>=zone.InnerRadius-eps and maxR2(x-ex,x+ex,z-ez,z+ez)<=zone.OuterRadius^2+eps
end
local function freshDisk(x,z,r)
 if z-r<R.NorthApron.MinZ-eps then return false end
 if z-r<0 then
  local width=if z<=0 then r else math.sqrt(math.max(0,r*r-z*z))
  if x-width<R.NorthApron.MinX-eps or x+width>R.NorthApron.MaxX+eps then return false end
 end
 if z+r>=0 then
  local d=radius(x,z)
  local far
  if d<eps or z>=0 then far=d+r
  else far=math.abs(x)+math.sqrt(math.max(0,r*r-z*z))end
  if far>R.OuterRadius+eps then return false end
 end
 return true
end
function WorldConfig.RegionContainsDisk(id,position,r)
 local region=regionRecord(id);local x,z=xz(position)
 if not region or not x or not finite(r)or r<0 or landDisk(x,z,r)then return false end
 if r==0 then return WorldConfig.RegionFootprintAt(x,z)==region end
 if region==fresh then return freshDisk(x,z,r)end
 return rectBounds(x-r,x+r,z-r,z+r,salt)
end
function WorldConfig.ZoneContainsDisk(id,position,r)
 local zone=zoneRecord(id);local x,z=xz(position)
 if not zone or not x or not finite(r)or r<0 or not WorldConfig.RegionContainsDisk(zone.WaterType,position,r)then return false end
 if r==0 then return WorldConfig.ZoneFootprintAt(x,z)==zone end
 if zone.Shape=="Box"then return rectBounds(x-r,x+r,z-r,z+r,zone)end
 local d=radius(x,z)
 return z-r>=0 and d-r>=zone.InnerRadius-eps and d+r<=zone.OuterRadius+eps
end
-- Maximum bed over each complete rectangular envelope. Southern radial
-- floors use the nearest radius; native apron/cove facets use clipped
-- affine extrema, including the canonical cell diagonal.
local function gridMax(cells,x0,x1,z0,z1)
 local best=-math.huge
 for _,c in ipairs(cells)do
  local lx,hx=math.max(x0,c.MinX),math.min(x1,c.MaxX)
  local lz,hz=math.max(z0,c.MinZ),math.min(z1,c.MaxZ)
  if lx<=hx and lz<=hz then
   local function add(x,z)best=math.max(best,cellY(c,x,z))end
   add(lx,lz);add(lx,hz);add(hx,lz);add(hx,hz)
   -- A linear facet reaches its max at a clipped polygon vertex; include
   -- actual diagonal intersections with each of the queried box edges.
   local w,h=c.MaxX-c.MinX,c.MaxZ-c.MinZ
   for _,x in ipairs({lx,hx})do
    local u=(x-c.MinX)/w;local z=c.MinZ+(if c.AC then u else 1-u)*h
    if z>=lz and z<=hz then add(x,z)end
   end
   for _,z in ipairs({lz,hz})do
    local t=(z-c.MinZ)/h;local x=c.MinX+(if c.AC then t else 1-t)*w
    if x>=lx and x<=hx then add(x,z)end
   end
  end
 end
 return best
end
local function floorMaxRect(x0,x1,z0,z1)
 local best=-math.huge;local g=WorldConfig.Gate.BoundaryZ
 if z1>=0 then best=math.max(best,radialFloor(minR(x0,x1,math.max(0,z0),z1)))end
 if z0<0 and z1>=g then best=math.max(best,gridMax(R.NorthFloorCells,x0,x1,math.max(g,z0),math.min(0,z1)))end
 if z0<g then best=math.max(best,gridMax(R.SaltFloorCells,x0,x1,z0,math.min(g,z1)))end
 return if best>-math.huge then best else nil
end
function WorldConfig.MaxFloorInBox(position,h)
 local x,z=xz(position);local ex,_,ez=halfExtent(h)
 if not x or not ex then return nil end
 return floorMaxRect(x-ex,x+ex,z-ez,z+ez)
end
function WorldConfig.MaxFloorInDisk(position,r)
 local x,z=xz(position)
 if not x or not finite(r)or r<0 then return nil end
 if z-r>=0 then return radialFloor(math.max(0,radius(x,z)-r))end
 return floorMaxRect(x-r,x+r,z-r,z+r)
end
-- A conservative complete-span water fill; exclude land over the entire
-- strip, never paint a midpoint across an actual coastline or band edge.
local function landEnvelope(z0,z1)
 local lo,hi=math.huge,-math.huge
 local function add(x)lo=math.min(lo,x);hi=math.max(hi,x)end
 if z1>=core.MinZ and z0<=core.MaxZ then add(core.MinX);add(core.MaxX)end
 for i,a in ipairs(coast)do
  local b=coast[i%#coast+1]
  if a.Z>=z0 and a.Z<=z1 then add(a.X)end
  if math.abs(b.Z-a.Z)>eps then
   for _,z in ipairs({z0,z1})do
    local t=(z-a.Z)/(b.Z-a.Z)
    if t>=0 and t<=1 then add(a.X+t*(b.X-a.X))end
   end
  end
 end
 return lo,hi
end
local function spanClip(rows,lo,hi,regionId,zoneId,landLo,landHi)
 if hi-lo<=eps then return end
 if landLo>=hi or landHi<=lo then
  rows[#rows+1]={MinX=lo,MaxX=hi,RegionId=regionId,ZoneId=zoneId}
 else
  if landLo>lo+eps then rows[#rows+1]={MinX=lo,MaxX=landLo,RegionId=regionId,ZoneId=zoneId}end
  if landHi<hi-eps then rows[#rows+1]={MinX=landHi,MaxX=hi,RegionId=regionId,ZoneId=zoneId}end
 end
end
function WorldConfig.FootprintIntervals(z0,z1)
 if not finite(z0)or not finite(z1)or z0>z1 then return {}end
 local rows={};local lo,hi;local region;local bands={}
 if z0>=0 then
  if z1>R.OuterRadius then return rows end
  local w=math.sqrt(math.max(0,R.OuterRadius^2-z1*z1));lo,hi=-w,w;region=fresh
  for _,b in ipairs(R.Bands)do
   if z1<=b.OuterRadius then
    local outer=math.sqrt(math.max(0,b.OuterRadius^2-z1*z1))
    local inner=math.sqrt(math.max(0,b.InnerRadius^2-z0*z0))
    if outer>inner+eps then
     bands[#bands+1]={Lo=-outer,Hi=-inner,Id=b.Id};bands[#bands+1]={Lo=inner,Hi=outer,Id=b.Id}
    end
   end
  end
 elseif z0>=R.NorthApron.MinZ then
  lo,hi=R.NorthApron.MinX,R.NorthApron.MaxX;region=fresh
  if z1>=0 then
   if z1>R.OuterRadius then return rows end
   local w=math.sqrt(math.max(0,R.OuterRadius^2-z1*z1));lo,hi=math.max(lo,-w),math.min(hi,w)
  end
 elseif z0>=salt.MinZ and z1<=salt.MaxZ then
  lo,hi=salt.MinX,salt.MaxX;region=salt
  local q=zoneById.SaltglassReach
  if z0>=q.MinZ and z1<=q.MaxZ then bands[1]={Lo=q.MinX,Hi=q.MaxX,Id=q.Id}end
 else return rows end
 local landLo,landHi=landEnvelope(z0,z1)
 table.sort(bands,function(a,b)return a.Lo<b.Lo end)
 local cursor=lo
 for _,b in ipairs(bands)do
  local a,z=math.max(cursor,b.Lo,lo),math.min(hi,b.Hi)
  if z>a+eps then
   spanClip(rows,cursor,a,region.Id,nil,landLo,landHi)
   spanClip(rows,a,z,region.Id,b.Id,landLo,landHi);cursor=z
  end
 end
 spanClip(rows,cursor,hi,region.Id,nil,landLo,landHi)
 return rows
end
function WorldConfig.HorizontalWaterIntervals(z)return WorldConfig.FootprintIntervals(z,z)end
-- Keep authored prop origins exactly atop the local bed. The salt cove
-- reef plateau is unchanged, so those rows preserve their original Y.
for _,habitatSite in ipairs(WorldConfig.HabitatSites)do
 local p=habitatSite.Position;local y=WorldConfig.FloorAt(p)
 if y and habitatSite.ZoneId~="SaltglassReach"then habitatSite.Position=v(p.X,y,p.Z)end
end

local frameRules={
	GUPPY={Certifications={Freshwater=true},DepthRating=60},
	MANTA={Certifications={Saltwater=true},DepthRating=75},
	TORTOISE={Certifications={Freshwater=true,Brackish=true},DepthRating=90},
	KRAKEN={Certifications={Freshwater=true,Saltwater=true},DepthRating=160,DeepPressure=true},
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
-- Conservative level hull envelope for local chart destinations/guidance;
-- actual server orientation supplies a tighter swept world-axis envelope.
function WorldConfig.LevelHullExtent(frame,margin)
 if type(frame)~="table"then return nil end
 local x,y,z=xyz(frame.BodySize);if not x or x<=0 or y<=0 or z<=0 then return nil end
 margin=if margin==nil then .35 else margin
 if not finite(margin)or margin<0 then return nil end
 local r=math.sqrt(x*x+z*z)*.5+margin
 return v(r,y*.5+margin,r)
end
local function sweptRegions(x0,x1,z0,z1)
 local g=WorldConfig.Gate.BoundaryZ
 if z1>=g and not freshBox(x0,x1,math.max(g,z0),z1)then return nil end
 if z0<g and not rectBounds(x0,x1,z0,math.min(g,z1),salt)then return nil end
 return z1>=g,z0<g
end
local function occupancy(frame,info,position,ex,ey,ez)
 local x,y,z=xyz(position);if not x then return false,"InvalidPosition"end
 local x0,x1,z0,z1=x-ex,x+ex,z-ez,z+ez
 local f,s=sweptRegions(x0,x1,z0,z1)
 if f==nil then return false,"OutsideRegion"end
 if landBox(x0,x1,z0,z1)then return false,"Land"end
 if f and not hasCert(info.Certifications,"Freshwater")then return false,"FreshwaterCertificationRequired"end
 if s and not hasCert(info.Certifications,"Saltwater")then return false,"SaltwaterCertificationRequired"end
 if y+ey>WorldConfig.WaterlineY+eps then return false,"SurfaceClearance"end
 if -y>info.DepthRating+eps then return false,"DepthRatingExceeded"end
 local gate=WorldConfig.Gate
 if z0<gate.BoundaryZ+gate.HalfLength and z1>gate.BoundaryZ-gate.HalfLength then
  if x0<gate.MinX or x1>gate.MaxX or y-ey<gate.MinY or y+ey>gate.MaxY then return false,"UseWaterGate"end
 end
 local deep=zoneById.DeepGrotto
 if f and z1>=0 and maxR2(x0,x1,math.max(0,z0),z1)>=deep.InnerRadius^2 and y-ey<deep.DeepPressureBelowY and not info.DeepPressure then
  return false,"DeepPressureRequired"
 end
 local floor=floorMaxRect(x0,x1,z0,z1)
 local margin=if ex+ey+ez>eps then R.FloorCollisionMargin else 0
 if not floor or y-ey<floor+margin-eps then return false,"SeabedClearance"end
 local region=rawRegion(x,z)
 return true,region and region.Id or (f and fresh.Id or salt.Id)
end
function WorldConfig.CanOccupy(frame,position,hullExtent)
 local info=frameInfo(frame);if not info then return false,"InvalidFrame"end
 local ex,ey,ez=halfExtent(hullExtent);if not ex then return false,"InvalidExtent"end
 return occupancy(frame,info,position,ex,ey,ez)
end
local function sweep(fromPos,toPos,ex,ey,ez,check)
 local ax,ay,az=xyz(fromPos);local bx,by,bz=xyz(toPos)
 if not ax or not bx then return false,"InvalidPosition"end
 local dx,dy,dz=bx-ax,by-ay,bz-az
 local n=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy+dz*dz)/1.4))
 if n>1500 then return false,"OutsideRegion"end
 local sx,sy,sz=math.abs(dx)/(2*n),math.abs(dy)/(2*n),math.abs(dz)/(2*n)
 for i=1,n do
  local t=(i-.5)/n
  local okay,why=check(v(ax+dx*t,ay+dy*t,az+dz*t),ex+sx,ey+sy,ez+sz)
  if not okay then return false,why end
 end
 return true
end
function WorldConfig.CanTraverse(frame,fromPos,toPos,hullExtent)
 local info=frameInfo(frame);if not info then return false,"InvalidFrame"end
 local ex,ey,ez=halfExtent(hullExtent);if not ex then return false,"InvalidExtent"end
 local ok,why=occupancy(frame,info,fromPos,ex,ey,ez);if not ok then return false,why end
 local target,targetWhy=occupancy(frame,info,toPos,ex,ey,ez);if not target then return false,targetWhy end
 local pass,reason=sweep(fromPos,toPos,ex,ey,ez,function(p,x,y,z)return occupancy(frame,info,p,x,y,z)end)
 if not pass then return false,reason end
 return true,targetWhy
end
function WorldConfig.WaterSegment(fromPos,toPos,radius,halfHeight,regionId,zoneId)
 radius=if radius==nil then 0 else radius
 halfHeight=if halfHeight==nil then radius else halfHeight
 if not finite(radius)or not finite(halfHeight)or radius<0 or halfHeight<0 then return false,"InvalidExtent"end
 local region=if regionId then regionRecord(regionId)else WorldConfig.RegionAt(fromPos)
 local zone=zoneId and zoneRecord(zoneId)
 if not region or (zoneId and (not zone or zone.WaterType~=region.WaterType))then return false,"OutsideHabitat"end
 local function check(p,ex,ey,ez)
  local x,y,z=xyz(p);local h=v(ex,ey,ez)
  if not WorldConfig.RegionContainsBox(region,p,h)then return false,"OutsideRegion"end
  if zone and (not WorldConfig.ZoneContainsBox(zone,p,h)or y<zone.MinY or y>zone.MaxY)then return false,"OutsideHabitat"end
  local floor=floorMaxRect(x-ex,x+ex,z-ez,z+ez)
  if not floor or y-ey<floor+R.FloorCollisionMargin-eps or y+ey>WorldConfig.WaterlineY+eps then return false,"SeabedClearance"end
  return true
 end
 local ok,why=check(fromPos,radius,halfHeight,radius);if not ok then return false,why end
 ok,why=check(toPos,radius,halfHeight,radius);if not ok then return false,why end
 return sweep(fromPos,toPos,radius,halfHeight,radius,check)
end
function WorldConfig.IsSpawnSiteSafe(siteRecord,extraRadius)
 if type(siteRecord)~="table"then return false,"InvalidSite"end
 local x,y,z=xyz(siteRecord.Position);if not x then return false,"InvalidPosition"end
 local zone=zoneById[siteRecord.ZoneId];if not zone then return false,"InvalidZone"end
 local radius=tonumber(extraRadius) or siteRecord.SafeRadius or 0
 if not finite(radius)or radius<0 then return false,"InvalidExtent"end
 local region=WorldConfig.RegionAt(siteRecord.Position)
 if not region or region.WaterType~=zone.WaterType then return false,"WaterTypeMismatch"end
 local floor=WorldConfig.MaxFloorInDisk(siteRecord.Position,radius)
 if not WorldConfig.ZoneContainsDisk(zone,siteRecord.Position,radius)or y<zone.MinY or y>zone.MaxY or not floor or y-radius<floor or y+radius>0 then return false,"OutsideHabitat"end
 for _,prop in ipairs(WorldConfig.HabitatSites)do
  if prop.ZoneId==zone.Id and not (prop.Decorative==true and prop.VisualHeight and y-radius>=prop.Position.Y+prop.VisualHeight)then
   local dx,dz=x-prop.Position.X,z-prop.Position.Z
   if dx*dx+dz*dz<(prop.AvoidRadius+radius)^2 then return false,"LandmarkClearance:"..prop.Id end
  end
 end
 return true
end

return WorldConfig
