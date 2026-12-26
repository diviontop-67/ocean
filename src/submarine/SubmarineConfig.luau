--!strict
-- V1.2 arcade frame definitions. These are game tuning proposals, not
-- realistic submarine physics. Replace numbers through measured playtests.
local C = {}
C.ModeAttribute = "TT_GameplayExperience"
C.ModeValue = "SubmarineV12"
C.MaxPlayers = 6
C.FixedStep = 1/30
C.MaxSubsteps = 5
C.InputHz = 20
C.MaxReceiveRate = 35
C.InputLeaseSeconds = .35
C.StateHz = 10
C.DepthMetersPerStud = 1
C.SeaY = 0
C.BoardRadius = 18
C.DockRadius = 8
C.DockMaxSpeed = 5
C.DockAlignSpeed = 5
C.DockAlignAngular = 1.6
C.DockTimeout = 6
C.ActionRate = 8
C.CrashSeconds = 2.4
C.CrashSinkSpeed = 5.5
C.ShieldRechargeDelay = 6
C.ShieldRechargePerSecond = 8
-- The GDD specifies qualitative short windows and cooldown indicators,
-- but no numeric active durations. §15.5 sets initial cooldown to 25s.
-- These explicit arcade window values are tunable;
-- none grants an automatic catch, invulnerability or free progression.
C.Abilities=table.freeze({
	SteadyGrip=table.freeze({Duration=3,Cooldown=25,CaptureOnly=true,SingleUse=false}),
	FlashSnap=table.freeze({Duration=3.5,Cooldown=25,CaptureOnly=true,SingleUse=true}),
	WideSweep=table.freeze({Duration=4,Cooldown=25,CaptureOnly=true,SingleUse=true}),
	AnchorLock=table.freeze({Duration=4,Cooldown=25,CaptureOnly=false,SingleUse=false}),
})
C.PlotIds = table.freeze({"Plot01","Plot02","Plot03","Plot04","Plot05","Plot06"})

export type Frame = {
	Id: string, Hull: number, Shield: number, Depth: number,
	Water: {[string]: boolean}, DeepPressure: boolean,
	Energy: number, OrdinaryCapacity: number, LargeCapacity: number,
	BodySize: Vector3, ForwardSpeed: number, ReverseSpeed: number,
	StrafeSpeed: number, HeaveSpeed: number, Accel: number, IdleAccel: number,
	TurnAccel: number, YawRate: number, PitchRate: number, RollRate: number,
	CaptureScale: number, Ability: string, Tool: string,
}
local frames: {[string]: Frame} = {
	["GUPPY-01"] = {
		Id="GUPPY-01",Hull=100,Shield=50,Depth=60,Water={Freshwater=true},DeepPressure=false,
		Energy=4,OrdinaryCapacity=3,LargeCapacity=0,BodySize=Vector3.new(6.5,6,12),
		ForwardSpeed=30,ReverseSpeed=20,StrafeSpeed=23,HeaveSpeed=20,
		Accel=28,IdleAccel=20,TurnAccel=8,YawRate=1.95,PitchRate=1.75,RollRate=2.2,
		CaptureScale=.22,Ability="SteadyGrip",Tool="Claw",
	},
	["MANTA-02"] = {
		Id="MANTA-02",Hull=78,Shield=48,Depth=75,Water={Saltwater=true},DeepPressure=false,
		Energy=6,OrdinaryCapacity=2,LargeCapacity=0,BodySize=Vector3.new(11,4.6,14),
		ForwardSpeed=42,ReverseSpeed=26,StrafeSpeed=32,HeaveSpeed=26,
		Accel=39,IdleAccel=27,TurnAccel=10,YawRate=2.45,PitchRate=2.1,RollRate=2.75,
		CaptureScale=.26,Ability="FlashSnap",Tool="Pincers",
	},
	["TORTOISE-03"] = {
		Id="TORTOISE-03",Hull=150,Shield=80,Depth=90,Water={Freshwater=true,Brackish=true},DeepPressure=false,
		Energy=8,OrdinaryCapacity=7,LargeCapacity=0,BodySize=Vector3.new(12,8,17),
		ForwardSpeed=21,ReverseSpeed=14,StrafeSpeed=15,HeaveSpeed=14,
		Accel=17,IdleAccel=15,TurnAccel=4.5,YawRate=1.25,PitchRate=1.2,RollRate=1.45,
		CaptureScale=.18,Ability="WideSweep",Tool="ScoopNet",
	},
	["KRAKEN-04"] = {
		Id="KRAKEN-04",Hull=140,Shield=80,Depth=160,Water={Freshwater=true,Saltwater=true},DeepPressure=true,
		Energy=10,OrdinaryCapacity=2,LargeCapacity=1,BodySize=Vector3.new(12,8,20),
		ForwardSpeed=24,ReverseSpeed=16,StrafeSpeed=18,HeaveSpeed=16,
		Accel=19,IdleAccel=15,TurnAccel=5,YawRate=1.4,PitchRate=1.35,RollRate=1.65,
		CaptureScale=.16,Ability="AnchorLock",Tool="Containment",
	},
}
for _,frame in pairs(frames) do table.freeze(frame.Water);table.freeze(frame) end
C.Frames = table.freeze(frames)
C.DefaultFrame = "GUPPY-01"

function C.isEnabled(world: any): boolean
	return world ~= nil and world:GetAttribute(C.ModeAttribute)==C.ModeValue
end
function C.getFrame(id: any): Frame?
	if type(id)~="string" then return nil end
	return frames[id]
end
function C.canOccupy(frame: Frame, waterType: string, depth: number, deepPressure: boolean?): (boolean,string?)
	if frame.Water[waterType]~=true then return false,"CertificationRequired" end
	if deepPressure==true and not frame.DeepPressure then return false,"DeepPressureRequired" end
	if depth~=depth or math.abs(depth)==math.huge or depth>frame.Depth then return false,"DepthRatingExceeded" end
	if depth<0 then return false,"AboveWater" end
	return true,nil
end
return table.freeze(C)
