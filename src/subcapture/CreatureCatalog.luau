--!nonstrict
-- Version 1.2 creature roster. Canonical uppercase IDs are shared with specimen
-- persistence. This is the new game, never the legacy rod-fishing catalogue.
local Catalog = {}
-- Compatibility stage: the original six remain the exact core progression
-- roster. The new species can be decoded/stored/viewed even while encounters
-- are disabled. Enable only in a coordinated later server release after all
-- servers know this additive key and native art/terrain have passed.
Catalog.ZebraEnabled = false
Catalog.Order = {"PEBBLEFIN","DARTFIN","BRISTLEBACK","NEEDLEFIN","ANCHORJAW","GLOWGILL"}
function Catalog.IsCoreOrdinary(id)
 return table.find(Catalog.Order,id)~=nil
end
function Catalog.EncounterOrder()
 local out=table.clone(Catalog.Order)
 if Catalog.ZebraEnabled==true then table.insert(out,"ZEBRAANGELFISH")end
 return out
end
Catalog.Size = {
	Small = {Scale = 0.83, ValueScale = 0.90, AppealBonus = 0},
	Standard = {Scale = 1.00, ValueScale = 1.00, AppealBonus = 0},
	Large = {Scale = 1.18, ValueScale = 1.12, AppealBonus = 1},
}
Catalog.Species = {
	PEBBLEFIN = {CaptureSeconds=8,Name="Pebblefin", Rarity="Common", WaterType="Freshwater", Zones={"SunlitShelf"}, Model="Fish_Pebblefin_A", Sell=53, Attraction=3, Length=3.1, Guard=35, StaggerThreshold=35, StunDuration=3.5, Speed=1.65, Radius=0.75, Behavior="School", Passive=true, CruiseHz=1.8},
	DARTFIN = {CaptureSeconds=11,Name="Dartfin", Rarity="Uncommon", WaterType="Freshwater", Zones={"SunlitShelf","Rootmaze"}, Model="Fish_Dartfin_A", Sell=97, Attraction=7, Length=3.6, Guard=60, StaggerThreshold=45, StunDuration=2.8, Speed=4, Radius=0.62, Behavior="Dash", Tell=1.15, Active=.45, Recovery=3.6, ThreatRange=15, HitRange=3.8, Damage=10, CruiseHz=3.2},
	BRISTLEBACK = {CaptureSeconds=16,Name="Bristleback", Rarity="Rare", WaterType="Freshwater", Zones={"Rootmaze"}, Model="Fish_Bristleback_A", Sell=183, Attraction=14, Length=4.1, Guard=92, StaggerThreshold=65, StunDuration=2.5, Speed=1.8, Radius=1.2, Behavior="Burst", Tell=1.6, Active=.28, Recovery=4.0, ThreatRange=14, HitRange=10, Damage=18, CruiseHz=1.3},
	NEEDLEFIN = {CaptureSeconds=16,Name="Needlefin", Rarity="Rare", WaterType="Saltwater", Zones={"SaltglassReach"}, Model="Fish_Needlefin_A", Sell=227, Attraction=17, Length=4.8, Guard=72, StaggerThreshold=50, StunDuration=2.8, Speed=3.3, Radius=.7, Behavior="Ranged", Tell=1.45, Active=.80, Recovery=3.2, ThreatRange=28, HitRange=3.2, Damage=20, CruiseHz=2.7},
	ANCHORJAW = {CaptureSeconds=18,Name="Anchorjaw", Rarity="Rare", WaterType="Freshwater", Zones={"Rootmaze","DeepGrotto"}, Model="Fish_Anchorjaw_A", Sell=243, Attraction=18, Length=4.5, Guard=105, StaggerThreshold=70, StunDuration=2.5, Speed=1.7, Radius=1.1, Behavior="Hold", Tell=1.5, Active=.65, Recovery=4.0, ThreatRange=13, HitRange=4.8, Damage=13, CruiseHz=1.4},
	GLOWGILL = {CaptureSeconds=17,Name="Glowgill", Rarity="Rare", WaterType="Saltwater", Zones={"SaltglassReach"}, Model="Fish_Glowgill_A", Sell=267, Attraction=22, Length=3.8, Guard=60, StaggerThreshold=45, StunDuration=3.0, Speed=2.4, Radius=.8, Behavior="Escape", Tell=.8, Active=.6, Recovery=3.6, ThreatRange=12, HitRange=0, Damage=0, CruiseHz=1.6, Passive=true},
 ZEBRAANGELFISH = {CaptureSeconds=12,Name="Zebra Angelfish",Rarity="Uncommon",WaterType="Freshwater",Zones={"Rootmaze"},Model="Fish_ZebraAngelfish_A",Sell=83,Attraction=5,Length=3.4,Guard=45,StaggerThreshold=40,StunDuration=3.0,Speed=1.9,Radius=2.2,Behavior="Escape",Tell=.9,Active=.7,Recovery=3.0,ThreatRange=10,HitRange=0,Damage=0,CruiseHz=1.35,Passive=true,Extension=true},
	MIREMAW = {Name="Miremaw", Rarity="Apex", WaterType="Freshwater", Zones={"DeepGrotto"}, Model="Creature_Miremaw_A", Sell=0, Attraction=48, Length=60, Guard=600, StaggerThreshold=150, StunDuration=5, Speed=5.2, Radius=5.0, Behavior="Boss", Tell=2, Active=.7, Recovery=5.5, ThreatRange=40, HitRange=14, Damage=28, CruiseHz=.65, Boss=true},
}
function Catalog.Get(id)
	return typeof(id) == "string" and Catalog.Species[id] or nil
end
function Catalog.IsEncounterEnabled(id)
 return Catalog.Get(id)~=nil and (id~="ZEBRAANGELFISH" or Catalog.ZebraEnabled==true)
end
function Catalog.InZone(id, zoneId, waterType)
	local species=Catalog.Get(id)
	return species ~= nil and Catalog.IsEncounterEnabled(id) and species.WaterType == waterType and table.find(species.Zones,zoneId) ~= nil
end
function Catalog.ValidSize(size)
	return typeof(size) == "string" and Catalog.Size[size] ~= nil
end
function Catalog.Scale(size)
 return Catalog.Size[size] and Catalog.Size[size].Scale or 1
end
function Catalog.TemplateKeys()
	local out={}
	for _,id in ipairs(Catalog.EncounterOrder()) do
		local key=Catalog.Species[id].Model
		for _,suffix in ipairs({"","_LOD1","_LOD2"}) do table.insert(out,key..suffix) end
	end
	local key=Catalog.Species.MIREMAW.Model
	for _,suffix in ipairs({"","_LOD1","_LOD2"}) do table.insert(out,key..suffix) end
	return out
end
return Catalog
