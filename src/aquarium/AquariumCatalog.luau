--!strict
-- Tempest Tide v1.2: shared, data-only aquarium and non-combat fleet economy.
local C = {}
C.SchemaVersion = 3
-- Granular profiles are admitted only by an explicitly verified server domain.
C.ConstructionSchemaVersion = 4
C.StartCoins = 150
C.MiremawReturnReward=600 -- provisional, banked once only on real unload
C.MiremawTrophyTitle='Miremaw Keeper'
C.MaxPlots = 6
C.OfflineCapSeconds = 6 * 3600
C.VisibleVisitorCap = 8
C.SpecimenCap = 1000 -- explicit storage safety limit; never delete a catch
local Creature = if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('SubcaptureShared'):WaitForChild('CreatureCatalog')) else require('../subcapture/CreatureCatalog')
local Occupancy=if script and script.Parent then require(script.Parent.AquariumTankOccupancy)else require('./AquariumTankOccupancy')
C.Occupancy=Occupancy
function C.TankCapacity(tankId:string):number return Occupancy.Capacity(tankId)end
C.SizeOrder = { Small = 1, Standard = 2, Large = 3 }
C.SizeValue = {}
C.SizeAppeal = {}
for size, v in pairs(Creature.Size) do C.SizeValue[size]=v.ValueScale; C.SizeAppeal[size]=v.AppealBonus end
C.CoreOrdinarySpecies=table.freeze(table.clone(Creature.Order))
function C.IsCoreOrdinarySpecies(id:string):boolean return table.find(C.CoreOrdinarySpecies,id)~=nil end
function C.IsCaptureSpeciesEnabled(id:string):boolean return Creature.IsEncounterEnabled(id) end
local tankMetadata = {
 PEBBLEFIN={BodySize=1,MassGrams=2000}, DARTFIN={BodySize=1,MassGrams=3000}, BRISTLEBACK={BodySize=2,MassGrams=4500}, NEEDLEFIN={BodySize=2,MassGrams=4000},
 ANCHORJAW={BodySize=2,Deep=true,MassGrams=6000}, GLOWGILL={BodySize=2,Deep=true,MassGrams=3500}, ZEBRAANGELFISH={BodySize=2,MassGrams=2400}, MIREMAW={BodySize=4,Apex=true,MassGrams=240000},
}
C.Species = {}
-- Exactly one canonical source for fish economy. This projection adds only
-- aquarium compatibility and intentionally excludes encounter implementation.
for id, meta in pairs(tankMetadata) do
 local v=assert(Creature.Species[id], 'Creature catalog mismatch: '..id)
 C.Species[id]={Name=v.Name,Water=v.WaterType,Rarity=v.Rarity,Coins=v.Sell,Attraction=v.Attraction,BodySize=meta.BodySize,Deep=meta.Deep,Apex=meta.Apex,MassGrams=meta.MassGrams}
end
C.Rooms = {
	StarterHall = { Level = 1, Cost = 0, Flow = 12, Tanks = {'TankStarterA','TankStarterB'} },
	ReefWing = { Level = 2, Cost = 1200, Flow = 8, Tanks = {'TankReefA','TankReefB'} },
	RiverGallery = { Level = 3, Cost = 3000, Flow = 8, Tanks = {'TankRiverA'}, Requires = 'ReefWing' },
	BrineGallery = { Level = 4, Cost = 5000, Flow = 8, Tanks = {'TankBrineA','TankBrineB'}, Requires = 'ReefWing', Survey = 'SaltwaterSurvey' },
	DeepDome = { Level = 5, Cost = 8500, Flow = 12, Tanks = {'TankDeepA'}, Requires = 'BrineGallery', Survey = 'DeepGrottoSurvey', WaterChoice=true },
	ApexHall = { Level = 6, Cost = 0, Flow = 12, Tanks = {'TankApexA'}, Boss = true },
}
C.Tanks = {
	TankStarterA = { RoomId = 'StarterHall', WaterType = 'Freshwater', SizeClass = 'Small', MaxSize = 2 },
	TankStarterB = { RoomId = 'StarterHall', WaterType = 'Freshwater', SizeClass = 'Small', MaxSize = 2 },
 TankStarterC = { RoomId='StarterHall',WaterType='Freshwater',SizeClass='Small',MaxSize=2,Optional=true },
	TankReefA = { RoomId = 'ReefWing', WaterType = 'Freshwater', SizeClass = 'Medium', MaxSize = 3 },
	TankReefB = { RoomId = 'ReefWing', WaterType = 'Freshwater', SizeClass = 'Medium', MaxSize = 3 },
	TankRiverA = { RoomId = 'RiverGallery', WaterType = 'Freshwater', SizeClass = 'Large', MaxSize = 3 },
	TankBrineA = { RoomId = 'BrineGallery', WaterType = 'Saltwater', SizeClass = 'Medium', MaxSize = 3 },
	TankBrineB = { RoomId = 'BrineGallery', WaterType = 'Saltwater', SizeClass = 'Medium', MaxSize = 3 },
	TankDeepA = { RoomId = 'DeepDome', WaterType = 'Freshwater', SizeClass = 'Deep', MaxSize = 3, DeepOnly = true, SelectableWater=true },
	TankApexA = { RoomId = 'ApexHall', WaterType = 'Freshwater', SizeClass = 'Apex', MaxSize = 4, ApexOnly = true },
}
C.OptionalTanks={TankStarterC={RoomId='StarterHall',Cost=350,Level=1}}
C.DailyRewards={25,40,60,75,100,125,150}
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
	['GUPPY-01'] = { Role = 'Collector', RoleDescription = 'Starter collection • 3 ordinary pods', Tier = 1, Pods = 3, LargePods = 0, PodMassGrams=18000, PodRackMassGrams=6000, LargePodMassGrams=0, Waters = { Freshwater = true }, Price = 0 },
	['MANTA-02'] = { Role = 'Scout', RoleDescription = 'Fast exploration • Saltwater certified', Tier = 2, Pods = 2, LargePods = 0, PodMassGrams=10000, PodRackMassGrams=5000, LargePodMassGrams=0, Waters = { Saltwater = true }, Price = 900 },
	['TORTOISE-03'] = { Role = 'Defense', RoleDescription = 'High hull and shield • 7 ordinary pods', Tier = 3, Pods = 7, LargePods = 0, PodMassGrams=36000, PodRackMassGrams=5500, LargePodMassGrams=0, Waters = { Freshwater = true, Brackish = true }, Price = 2000, School = true },
	['KRAKEN-04'] = { Role = 'Attack', RoleDescription = 'Deep pressure • Giant containment', Tier = 4, Pods = 2, LargePods = 1, PodMassGrams=14000, PodRackMassGrams=7000, LargePodMassGrams=320000, Waters = { Freshwater = true, Saltwater = true }, Pressure = true, Price = 4500 },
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
-- Noncombat progression modifiers; GDD leaves exact magnitudes for tuning.
-- One explicit primary benefit/tradeoff per utility, no change to Energy.
local drive={1,1.08,1.14,1.20};local turns={1,.96,.93,.90}
local shield={0,8,14,20};local hull={0,10,18,26};local sonar={0,10,18,26};local pressure={0,.15,.25,.35}
-- Fictional game mass, deterministic integer grams, not real-world animal masses.
-- SchoolSizes is canonical Small/Standard/Large integer histogram (e.g. 1/2/0).
local massScales={Small=75,Standard=100,Large=130}
local sizeNames={'Small','Standard','Large'}
function C.SchoolHistogram(sizeClass,count,schoolSizes)
 if not C.SizeOrder[sizeClass] or type(count)~='number' or count~=math.floor(count) or count<1 or count>7 then return nil end
 local counts={0,0,0}
 if schoolSizes==nil then counts[C.SizeOrder[sizeClass]]=count;return counts end
 if type(schoolSizes)~='string' or #schoolSizes~=5 then return nil end
 local a,b,c=string.match(schoolSizes,'^([0-7])/([0-7])/([0-7])$')
 if not a then return nil end
 counts={tonumber(a),tonumber(b),tonumber(c)}
 if counts[1]+counts[2]+counts[3]~=count or counts[C.SizeOrder[sizeClass]]<1 then return nil end
 return counts
end
function C.SpecimenMassGrams(speciesId:string,sizeClass:string,count:number?,schoolSizes:string?):any
 local species:any=C.Species[speciesId];local hist=C.SchoolHistogram(sizeClass,count or 1,schoolSizes)
 if not species or not hist or (species.Apex and (count or 1)~=1) then return nil end
 local mass=0;for i,size in ipairs(sizeNames)do mass+=hist[i]*math.floor(species.MassGrams*massScales[size]/100+.5)end
 return mass
end
function C.SchoolBestSize(sizeClass,count,schoolSizes)
 local hist=C.SchoolHistogram(sizeClass,count,schoolSizes);if not hist then return nil end
 for i=3,1,-1 do if hist[i]>0 then return sizeNames[i]end end;return nil
end
-- These bounds are fictional game weights, not real animal masses.
-- Return a fresh description of the currently admitted exact weight tiers.
type WeightLimits={MinGrams:number,StandardGrams:number,MaxGrams:number,Sellable:boolean}
function C.SpeciesWeightLimits(speciesId:string):WeightLimits?
 local species:any=C.Species[speciesId];if not species then return nil end
 local min=math.floor(species.MassGrams*massScales.Small/100+.5)
 local standard=math.floor(species.MassGrams*massScales.Standard/100+.5)
 local max=math.floor(species.MassGrams*massScales.Large/100+.5)
 return {MinGrams=min,StandardGrams=standard,MaxGrams=max,Sellable=not species.Apex and species.Coins>0}
end
local function weightUnitPrice(species:any,limits:WeightLimits,grams:number):number?
 if grams<limits.MinGrams or grams>limits.MaxGrams then return nil end
 -- Weight determines value. Preserve the approved existing light,
 -- standard and heavy price anchors, conservatively interpolating
 -- between them only if finer-grained weights are admitted in future.
 local multiplier
 if grams<=limits.StandardGrams then
  multiplier=C.SizeValue.Small+(1-C.SizeValue.Small)*(grams-limits.MinGrams)/(limits.StandardGrams-limits.MinGrams)
 else
  multiplier=1+(C.SizeValue.Large-1)*(grams-limits.StandardGrams)/(limits.MaxGrams-limits.StandardGrams)
 end
 return math.floor(species.Coins*multiplier+.5)
end
function C.SpecimenWeightSaleCoins(speciesId:string,sizeClass:string,count:number,schoolSizes:string?,actualMassGrams:any):number?
 local species:any=C.Species[speciesId];local hist=C.SchoolHistogram(sizeClass,count,schoolSizes)
 if not species or species.Apex or not hist or species.Coins<=0 then return nil end
 -- Only an exact stored server-authoritative mass with the canonical
 -- specimen/school histogram is eligible. No caller-supplied price or
 -- inferred client weight is accepted, including NaN/fractional mass.
 local expected=C.SpecimenMassGrams(speciesId,sizeClass,count,schoolSizes)
 if not expected or type(actualMassGrams)~='number' or actualMassGrams~=expected then return nil end
 local limits=assert(C.SpeciesWeightLimits(speciesId))
 if count==1 then return weightUnitPrice(species,limits,actualMassGrams) end
 -- A mixed-size school is one durable specimen, but sale value remains
 -- the sum of each admitted member weight, not aggregate rounding.
 local total=0
 for i,size in ipairs(sizeNames)do
  local mass=math.floor(species.MassGrams*massScales[size]/100+.5)
  total+=hist[i]*assert(weightUnitPrice(species,limits,mass))
 end
 return total
end
-- Read-only canonical quotation for deterministic size/histogram callers.
-- Actual sale and owner view always pass the existing stored mass above.
function C.SchoolSaleCoins(speciesId:string,sizeClass:string,count:number,schoolSizes:string?):number?
 return C.SpecimenWeightSaleCoins(speciesId,sizeClass,count,schoolSizes,C.SpecimenMassGrams(speciesId,sizeClass,count,schoolSizes))
end
function C.GetPodMassCapacity(frameId,owned)
 local f=C.Frames[frameId];if not f or not owned then return 0,0 end
 local grade=math.clamp(math.floor((owned.Modules and owned.Modules.PodRack)or 0),0,3)
 return f.PodMassGrams+grade*f.PodRackMassGrams,f.LargePodMassGrams
end
function C.GetUtilityModifiers(frameId,owned)
 if not C.Frames[frameId] or type(owned)~='table' or type(owned.Modules)~='table' then return nil end
 local function grade(id)return math.clamp(math.floor(owned.Modules[id] or 0),0,3)end
 local pod=grade('PodRack');local rank=math.clamp(owned.Rank or 1,1,3);local level=math.clamp(owned.Level or 1,1,5)
 local kraken=frameId=='KRAKEN-04'
 return {AccelerationScale=drive[grade('DriveFin')+1],TurnScale=turns[pod+1],ShieldBonus=shield[grade('ShieldCapacitor')+1],HullBonus=if kraken then hull[grade('HullReinforcement')+1] else 0,SonarRange=90+sonar[grade('SonarLens')+1],OrdinaryPodBonus=pod,PressureResistance=if kraken then pressure[grade('PressureSeal')+1] else 0,RoleScale=1+.015*((rank-1)*4+level-1)+.04*(rank-1)}
end
C.Utility.DriveFin.Name='Drive Fin · acceleration'
C.Utility.ShieldCapacitor.Name='Shield Capacitor · maximum shield'
C.Utility.SonarLens.Name='Sonar Lens · scan range'
C.Utility.PodRack.Name='Pod Rack · capacity / turning tradeoff'
C.PreferenceSpec={
 CameraSensitivity={Default=1,Min=.25,Max=2},GamepadPreset={Default='Standard',Allowed={Standard=true,Southpaw=true}},RollFollow={Default=false},ReducedMotion={Default=false},ReducedShake={Default=false},AimAssist={Default=true},HighContrast={Default=false},HudScale={Default=1,Min=1,Max=1.15},AutoStabilise={Default=true},MusicVolume={Default=.7,Min=0,Max=1},SfxVolume={Default=.8,Min=0,Max=1},AmbienceVolume={Default=.7,Min=0,Max=1},Subtitles={Default=true},
}
function C.ValidPreference(key, value)
 local d=C.PreferenceSpec[key];if not d then return false end
 if type(d.Default)=='boolean'then return type(value)=='boolean'end
 if type(d.Default)=='string'then return type(value)=='string' and d.Allowed[value]==true end
 return type(value)=='number' and value==value and value>=d.Min and value<=d.Max
end
function C.NewPreferences(legacy)
 local out={};for key,d in pairs(C.PreferenceSpec)do out[key]=d.Default end
 if type(legacy)=='table'then
  for _,key in ipairs({'MusicVolume','SfxVolume','AmbienceVolume','ReducedMotion','Subtitles'})do if C.ValidPreference(key,legacy[key])then out[key]=legacy[key]end end
  if type(legacy.CameraSensitivity)=='number'and legacy.CameraSensitivity>=0 and legacy.CameraSensitivity<=1 then out.CameraSensitivity=math.clamp(legacy.CameraSensitivity*2,.25,2)end
 end
 return out
end
-- Shared, remappable desktop action map. Historical shapes are exact:
-- old 14 actions and the prior 15-action Map release only. Never discard
-- a customized binding to make room for a newly preferred default.
local legacyBindingDefaults:{[string]:string}={Forward='W',Reverse='S',StrafeLeft='A',StrafeRight='D',Rise='Space',Dive='LeftControl',RollLeft='Q',RollRight='E',ReLevel='X',SearchLight='L',CaptureToggle='LeftShift',Sonar='R',Ability='F',Menu='M'}
local previousBindingDefaults:{[string]:string}=table.clone(legacyBindingDefaults)
previousBindingDefaults.Menu='T';previousBindingDefaults.Map='M'
C.BindingDefaults=table.clone(previousBindingDefaults)
C.BindingDefaults.RollLeft='Z';C.BindingDefaults.RollRight='C'
C.BindingDefaults.CaptureToggle='Q';C.BindingDefaults.CaptureCancel='LeftShift'
C.BindingDefaults.GadgetLeft='J';C.BindingDefaults.GadgetRight='K'
C.AllowedBindingKeys={Space=true,LeftControl=true,RightControl=true,LeftShift=true,RightShift=true,Up=true,Down=true,Left=true,Right=true}
for i=65,90 do C.AllowedBindingKeys[string.char(i)]=true end
function C.NewBindings()local b={};for action,key in pairs(C.BindingDefaults)do b[action]=key end;return b end
local function validBindingShape(bindings:any,expected:{[string]:string}):boolean
 if type(bindings)~='table'then return false end
 local seen={};for action in pairs(expected)do local key=bindings[action];if type(key)~='string'or not C.AllowedBindingKeys[key]or seen[key]then return false end;seen[key]=true end
 for action in pairs(bindings)do if not expected[action]then return false end end;return true
end
function C.ValidBindings(bindings):boolean return validBindingShape(bindings,C.BindingDefaults) end
local bindingOrder={'Forward','Reverse','StrafeLeft','StrafeRight','Rise','Dive','RollLeft','RollRight','ReLevel','SearchLight','CaptureToggle','CaptureCancel','GadgetLeft','GadgetRight','Sonar','Ability','Map','Menu'}
function C.ReconcileBindings(bindings:any):({[string]:string}?,string?)
 if bindings==nil then return C.NewBindings(),nil end
 if C.ValidBindings(bindings)then return table.clone(bindings),nil end
 local expected:{[string]:string}
 if validBindingShape(bindings,previousBindingDefaults)then expected=previousBindingDefaults
 elseif validBindingShape(bindings,legacyBindingDefaults)then expected=legacyBindingDefaults
 else return nil,'InvalidControlBindings'end
 local out:{[string]:string}={};local used:{[string]:boolean}={}
 -- Preserve every historical nondefault assignment, and every unchanged
 -- default. Free only the exact defaults superseded by Q/Z/C/J/K/Shift/M/T.
 for action,key in pairs(bindings)do
  if key~=expected[action] or key==C.BindingDefaults[action]then out[action]=key;used[key]=true end
 end
 -- Reserve every available new preferred key before allocating any
 -- fallback. A colliding custom binding is never stolen, nor can a
 -- fallback unnecessarily occupy a different action's desired default.
 for _,action in ipairs(bindingOrder)do
  local preferred=C.BindingDefaults[action]
  if out[action]==nil and not used[preferred]then out[action]=preferred;used[preferred]=true end
 end
 for _,action in ipairs(bindingOrder)do
  if out[action]==nil then
   -- All supported historical maps have fewer than 26 assigned letters.
   -- Deterministic alphabetical fallback is always a legal free letter.
   for i=65,90 do local key=string.char(i);if not used[key]then out[action]=key;used[key]=true;break end end
   if out[action]==nil then return nil,'InvalidControlBindings'end
  end
 end
 if not C.ValidBindings(out)then return nil,'InvalidControlBindings'end
 return out,nil
end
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
 { Id='CollectTickets',Name='Collect aquarium earnings',Counter='Collections',Goal=1,XP=25 },
 { Id='EnrichExhibit',Name='Use an enrichment treat',Counter='TreatsUsed',Goal=1,XP=25 },
 { Id='OpenReefWing',Name='Open Reef Wing',Counter='OpenReef',Goal=1,Coins=25 },
 { Id='OpenBrineGallery',Name='Open Brine Gallery',Counter='OpenBrine',Goal=1,Coins=50 },
 { Id='FeatureRare',Name='Feature a rare specimen',Counter='FeaturedRare',Goal=1,XP=50 },
}
-- Versioned recurring schedules. Legacy active periods keep their original
-- tasks and reward amounts; new periods use the updated eligible schedule.
local Retention = if script and script.Parent then require(script.Parent:WaitForChild('RetentionQuestRules')) else require('./RetentionQuestRules')
C.QuestVersion=2
function C.QuestTemplates(kind, key, version, focusZone)
 if kind=='Achievements' then return C.Achievements end
 return Retention.Templates(kind,key,version,focusZone,C)
end
function C.QuestDefinition(kind,id) return Retention.Definition(kind,id,C) end
function C.QuestProgress(q,counters) return Retention.Progress(q,counters) end
function C.QuestProgressDetail(q,counters) return Retention.ProgressDetail(q,counters) end
function C.QuestFocusZone(profile,key) return Retention.FocusZone(profile,key) end
function C.ValidQuestFocusZone(zone) return Retention.ValidFocusZone(zone) end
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
function C.Compatible(speciesId: string,sizeClass: string,tankId: string,actualWater: string?): (boolean,string?)
	local s,t=C.Species[speciesId],C.Tanks[tankId]
	if not s or not t or not C.SizeOrder[sizeClass] then return false,'UnknownSpecimenOrTank' end
	if s.Apex~=true and t.ApexOnly then return false,'ApexOnly' end
	if s.Apex and not t.ApexOnly then return false,'ApexTankRequired' end
	local water=t.WaterType
 if t.SelectableWater and actualWater~=nil then if actualWater~='Freshwater' and actualWater~='Saltwater'then return false,'InvalidWaterChoice'end;water=actualWater end
 if water~=s.Water then return false,'IncompatibleWater' end
	if t.DeepOnly and not s.Deep then return false,'DeepSpeciesRequired' end
	if (C.SpecimenSize(speciesId,sizeClass) or 999)>t.MaxSize then return false,'LargerTankRequired' end
	return true,nil
end
-- Shared by actual visitor accrual and the selected stored fish preview.
function C.ExhibitAppeal(a:any,id:string,s:any,at:number):number
 local species=C.Species[s.SpeciesId]; local room=C.Tanks[id].RoomId
 local theme=0
 for socket,d in pairs(a.Decorations) do if C.DecorationSockets[socket]==room then
  local tag=C.Decorations[d.DecorId].Theme; if tag==species.Water or (tag=='Deep' and species.Deep) then theme+=1 end
 end end
 local size=C.SpecimenSize(s.SpeciesId,s.SizeClass)
 local fit=if size==C.Tanks[id].MaxSize or (size and size+1==C.Tanks[id].MaxSize) then 1 else 0
 -- School token occupies one slot and has one attraction contribution;
 -- count metadata never multiplies persistent attraction indefinitely.
 local contribution=species.Attraction+C.SizeAppeal[s.SizeClass]+fit+math.min(2,theme)
 if (a.TreatUntil[s.Id] or 0)>at then contribution+=C.Treat.Bonus end
 return contribution
end
function C.VisitorRate(points:number,cap:number):number
 return math.min(cap,math.floor(points/3))
end
return C
