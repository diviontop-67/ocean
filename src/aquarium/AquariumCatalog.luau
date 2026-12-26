--!strict
-- Tempest Tide v1.2: shared, data-only aquarium and non-combat fleet economy.
local C = {}
C.SchemaVersion = 1
C.StartCoins = 150
C.MaxPlots = 6
C.OfflineCapSeconds = 6 * 3600
C.VisibleVisitorCap = 8
C.SpecimenCap = 1000 -- explicit storage safety limit; never delete a catch
local Creature = if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('SubcaptureShared'):WaitForChild('CreatureCatalog')) else require('../subcapture/CreatureCatalog')
C.SizeOrder = { Small = 1, Standard = 2, Large = 3 }
C.SizeValue = {}
C.SizeAppeal = {}
for size, v in pairs(Creature.Size) do C.SizeValue[size]=v.ValueScale; C.SizeAppeal[size]=v.AppealBonus end
local tankMetadata = {
 PEBBLEFIN={BodySize=1}, DARTFIN={BodySize=1}, BRISTLEBACK={BodySize=2}, NEEDLEFIN={BodySize=2},
 ANCHORJAW={BodySize=2,Deep=true}, GLOWGILL={BodySize=2,Deep=true}, MIREMAW={BodySize=4,Apex=true},
}
C.Species = {}
-- Exactly one canonical source for fish economy. This projection adds only
-- aquarium compatibility and intentionally excludes encounter implementation.
for id, meta in pairs(tankMetadata) do
 local v=assert(Creature.Species[id], 'Creature catalog mismatch: '..id)
 C.Species[id]={Name=v.Name,Water=v.WaterType,Rarity=v.Rarity,Coins=v.Sell,Attraction=v.Attraction,BodySize=meta.BodySize,Deep=meta.Deep,Apex=meta.Apex}
end
C.Rooms = {
	StarterHall = { Level = 1, Cost = 0, Flow = 12, Tanks = {'TankStarterA','TankStarterB'} },
	ReefWing = { Level = 2, Cost = 1200, Flow = 8, Tanks = {'TankReefA','TankReefB'} },
	RiverGallery = { Level = 3, Cost = 3000, Flow = 8, Tanks = {'TankRiverA'}, Requires = 'ReefWing', Preview = true },
	BrineGallery = { Level = 4, Cost = 5000, Flow = 8, Tanks = {'TankBrineA','TankBrineB'}, Requires = 'ReefWing', Survey = 'SaltwaterSurvey' },
	DeepDome = { Level = 5, Cost = 8500, Flow = 12, Tanks = {'TankDeepA'}, Requires = 'BrineGallery', Survey = 'DeepGrottoSurvey', Preview = true },
	ApexHall = { Level = 6, Cost = 0, Flow = 12, Tanks = {'TankApexA'}, Boss = true },
}
C.Tanks = {
	TankStarterA = { RoomId = 'StarterHall', WaterType = 'Freshwater', SizeClass = 'Small', MaxSize = 2 },
	TankStarterB = { RoomId = 'StarterHall', WaterType = 'Freshwater', SizeClass = 'Small', MaxSize = 2 },
	TankReefA = { RoomId = 'ReefWing', WaterType = 'Freshwater', SizeClass = 'Medium', MaxSize = 3 },
	TankReefB = { RoomId = 'ReefWing', WaterType = 'Freshwater', SizeClass = 'Medium', MaxSize = 3 },
	TankRiverA = { RoomId = 'RiverGallery', WaterType = 'Freshwater', SizeClass = 'Large', MaxSize = 3 },
	TankBrineA = { RoomId = 'BrineGallery', WaterType = 'Saltwater', SizeClass = 'Medium', MaxSize = 3 },
	TankBrineB = { RoomId = 'BrineGallery', WaterType = 'Saltwater', SizeClass = 'Medium', MaxSize = 3 },
	TankDeepA = { RoomId = 'DeepDome', WaterType = 'Freshwater', SizeClass = 'Deep', MaxSize = 3, DeepOnly = true },
	TankApexA = { RoomId = 'ApexHall', WaterType = 'Freshwater', SizeClass = 'Apex', MaxSize = 4, ApexOnly = true },
}
C.Decorations = {
	RiverPlant = { Name = 'River plant', Price = 80, Theme = 'Freshwater' },
	ReefCoral = { Name = 'Coral sculpture', Price = 120, Theme = 'Saltwater' },
	ViewingBench = { Name = 'Viewing bench', Price = 100 },
	GlowLamp = { Name = 'Glow lamp', Price = 140, Theme = 'Deep' },
}
C.DecorationSockets = {}
for roomId in pairs(C.Rooms) do
	for i = 1, 4 do C.DecorationSockets[string.format('Decor_%s_%02d', roomId, i)] = roomId end
end
C.Treat = { Price = 30, Bonus = 3, Seconds = 90, MaxOwned = 20 }
C.AquariumXP = { 0,250,650,1200,2000,3000 }
-- Explicit prototype tuning: meaningful active delivery quest + finite visitor
-- milestones avoid making level 4 a calendar-idle-only gate. No extra stars.
C.SupplyContract = {Id='StockAquarium',Name='Deliver 3 newly secured specimens',Goal=3,XP=35}
C.VisitorMilestones = {{10,25},{50,40},{100,60},{250,100},{500,125},{1000,150}}

C.Frames = {
	['GUPPY-01'] = { Tier = 1, Pods = 3, LargePods = 0, Waters = { Freshwater = true }, Price = 0 },
	['MANTA-02'] = { Tier = 2, Pods = 2, LargePods = 0, Waters = { Saltwater = true }, Price = 900 },
	['TORTOISE-03'] = { Tier = 3, Pods = 7, LargePods = 0, Waters = { Freshwater = true, Brackish = true }, Price = 2000, School = true },
	['KRAKEN-04'] = { Tier = 4, Pods = 2, LargePods = 1, Waters = { Freshwater = true, Saltwater = true }, Pressure = true, Price = 4500 },
}
-- Frame/utility/decor prices and size multipliers not specified in GDD are
-- clearly provisional tuning, not final economy. Rank/level thresholds exact.
C.FrameLevelXP = { 100,150,200,250 }
C.FrameLevelCost = { 200,300,450,650 }
C.RankCost = { [2]=1000,[3]=2500 }
C.TierStars = { 0,5,10,16 }
C.Utility = {
	DriveFin = { GradePrices = {200,550,1100} },
	ShieldCapacitor = { GradePrices = {250,600,1200} },
	SonarLens = { GradePrices = {200,500,1000} },
	PodRack = { GradePrices = {300,700,1300} },
	PressureSeal = { GradePrices = {500,1000,1800}, Pressure = true, Name='Deep Pressure Seal' },
 HullReinforcement = { GradePrices = {500,1000,1800}, FrameId='KRAKEN-04', Name='Hull Reinforcement' },
}
C.EventIds = { Stormfront=true, Whirlpool=true, SiltBloom=true }
C.SurveyIds = { SaltwaterSurvey = true, DeepGrottoSurvey = true }
C.Daily = {
	{ Id='Capture3', Name='Capture 3 fish', Counter='Captures', Goal=3, XP=45 },
	{ Id='Visitors10', Name='Welcome 10 visitors', Counter='Visitors', Goal=10, XP=35 },
	{ Id='Sonar5', Name='Use Sonar 5 times', Counter='Sonar', Goal=5, XP=35 },
	{ Id='Exhibit1', Name='Display one new species', Counter='NewExhibits', Goal=1, XP=50 },
	{ Id='Collect1', Name='Collect aquarium income', Counter='Collections', Goal=1, XP=35 },
	{ Id='Event1', Name='Complete an environmental event', Counter='Events', Goal=1, XP=60 },
}
C.Weekly = {
	{ Id='Capture12', Name='Capture 12 fish', Counter='Captures', Goal=12, XP=140 },
	{ Id='Visitors75', Name='Welcome 75 visitors', Counter='Visitors', Goal=75, XP=100 },
	{ Id='Event3', Name='Complete 3 environmental events', Counter='Events', Goal=3, XP=160 },
}
C.Achievements = {
	{ Id='FirstContact', Name='First Contact', Counter='FirstContact', Goal=1, Coins=25 },
	{ Id='FirstCapture', Name='First Capture', Counter='Captures', Goal=1, Coins=40 },
	{ Id='BringItHome', Name='Bring It Home', Counter='Unloaded', Goal=1, Coins=25 },
	{ Id='YourFirstExhibit', Name='Your First Exhibit', Counter='NewExhibits', Goal=1, Coins=25 },
	{ Id='WelcomeVisitors', Name='Welcome Visitors', Counter='Visitors', Goal=10, Coins=40 },
	{ Id='FirstUpgrade', Name='First Upgrade', Counter='Upgrades', Goal=1, Coins=40 },
	{ Id='FastCurrent', Name='Fast Current', Counter='Tier2', Goal=1, Coins=100 },
	{ Id='SaltwaterSurvey', Name='Saltwater Survey', Counter='SaltwaterSurvey', Goal=1, Coins=100 },
	{ Id='CollectorRun', Name="Collector's Run", Counter='SchoolCaptures', Goal=1, Coins=100 },
	{ Id='DeepSignal', Name='Deep Signal', Counter='DeepGrottoSurvey', Goal=1, Coins=100 },
	{ Id='MiremawContract', Name='The Miremaw Contract', Counter='Miremaw', Goal=1, Coins=150 },
}
function C.GetLevel(xp: number): number
	local level=1
	for i, threshold in ipairs(C.AquariumXP) do if xp>=threshold then level=i end end
	return level
end
function C.SpecimenSize(speciesId: string, sizeClass: string): number?
	local s=C.Species[speciesId]; if not s or not C.SizeOrder[sizeClass] then return nil end
	if s.Apex then return 4 end
	return math.clamp(s.BodySize+(if sizeClass=='Large' then 1 elseif sizeClass=='Small' then -1 else 0),1,3)
end
function C.Compatible(speciesId: string, sizeClass: string, tankId: string): (boolean,string?)
	local s,t=C.Species[speciesId],C.Tanks[tankId]
	if not s or not t or not C.SizeOrder[sizeClass] then return false,'UnknownSpecimenOrTank' end
	if s.Apex~=true and t.ApexOnly then return false,'ApexOnly' end
	if s.Apex and not t.ApexOnly then return false,'ApexTankRequired' end
	if t.WaterType~=s.Water then return false,'IncompatibleWater' end
	if t.DeepOnly and not s.Deep then return false,'DeepSpeciesRequired' end
	if (C.SpecimenSize(speciesId,sizeClass) or 999)>t.MaxSize then return false,'LargerTankRequired' end
	return true,nil
end
return C
