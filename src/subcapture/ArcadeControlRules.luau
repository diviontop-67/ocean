--!nonstrict
-- Fictional non-lethal arcade control gadgets. Numbers are game balance only.
-- They modify creature Guard/Stagger, never life, real hardware or ownership.
local Rules={}
Rules.Definitions={
	BubbleRepeater={Name="Bubble Repeater",Energy=2,Kind="Bubble",Range=24,Front=.36,Guard=8,Stagger=11,Interval=.32,Burst=3,Cooldown=1.3},
	SonicDisruptor={Name="Sonic Disruptor",Energy=3,Kind="Sonic",Range=12,Front=.02,Guard=18,Stagger=52,Charge=.32,Cooldown=3.4},
	TetherHarpoon={Name="Tether Harpoon",Energy=4,Kind="PaddedTether",Range=34,Front=.38,Guard=30,Stagger=29,Charge=.40,Cooldown=4.25,Slow=1.35},
	ArcLance={Name="Arc Lance",Energy=5,Kind="Arc",Range=29,Front=.42,Guard=7,Stagger=8,Interval=.24,MaxHold=2.15,Refresh=.36,HeatRate=.47,Cooldown=2.45},
}
function Rules.Get(id) return type(id)=="string" and Rules.Definitions[id] or nil end
function Rules.ValidGear(gear)
	if type(gear)~="table" then return false end
	local d=Rules.Get(gear.WeaponId)
	return d~=nil and type(gear.ItemId)=="string" and #gear.ItemId>0 and #gear.ItemId<=100 and
		gear.EnergyCost==d.Energy and type(gear.Level)=="number" and gear.Level%1==0 and gear.Level>=1 and gear.Level<=3
end
function Rules.Effect(gear)
	local d=Rules.Get(gear.WeaponId);local level=gear.Level-1
	-- One transparent small upgrade improvement per role. Energy is not fuel.
	local guard=d.Guard;local stagger=d.Stagger;local cooldown=d.Cooldown
	if d.Kind=="Bubble" then cooldown*=1-level*.07
	elseif d.Kind=="Sonic" then stagger*=1+level*.08
	elseif d.Kind=="PaddedTether" then guard*=1+level*.08
	elseif d.Kind=="Arc" then guard*=1+level*.06 end
	return {Guard=guard,Stagger=stagger,Cooldown=cooldown,Slow=d.Slow or 0}
end
function Rules.ValidIntent(def,intent)
	if not def then return false end
	if def.Kind=="Arc" then return intent=="Hold" or intent=="Release" end
	return intent=="Tap"
end
return Rules
