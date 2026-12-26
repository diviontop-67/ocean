--!nonstrict
-- Shared cosmetic timeline values, pure and deterministic. Presentation has
-- no control authority and never invents a hit or time window.
local Vfx={}
function Vfx.Sample(kind,phase,u,reduced)
	u=math.clamp(type(u)=="number" and u==u and u or 0,0,1)
	local fade=1-u;local scale=(reduced and .75 or 1)
	if phase=="Charge" then
		return {Radius=(1.1-.72*u)*scale,Opacity=.32+.5*u,Width=.08,Glints=0,Travel=0}
	end
	if phase=="Miss" then return {Radius=(.22+.55*u)*scale,Opacity=.40*fade,Width=.055,Glints=1,Travel=0} end
	if kind=="Bubble" then return {Radius=(.35+1.05*u)*scale,Opacity=.82*fade,Width=.08,Glints=reduced and 2 or 4,Travel=math.min(1,u*3)}
	elseif kind=="Sonic" then return {Radius=(.45+3.1*u)*scale,Opacity=.74*fade,Width=.095,Glints=reduced and 2 or 5,Travel=u}
	elseif kind=="PaddedTether" then return {Radius=(.3+1.0*u)*scale,Opacity=.75*fade,Width=.075,Glints=reduced and 1 or 3,Travel=u}
	elseif kind=="Arc" then return {Radius=(.24+.58*u)*scale,Opacity=.68*fade,Width=.065,Glints=reduced and 1 or 3,Travel=u}
	end
	return {Radius=(.3+.75*u)*scale,Opacity=.55*fade,Width=.06,Glints=2,Travel=u}
end
-- Pure original bubble-bead presentation contract. A complete, already
-- authorized three-pulse fictional action gets 3..7 visible beads total,
-- determined once by actual accepted movement speed. These are not additional
-- hits, pulses, targets, progression or gameplay timing.
function Vfx.BubbleBurstTotal(speed)
 if type(speed)~="number" or speed~=speed or speed<0 or speed==math.huge then speed=0 end
 return 3+math.floor(math.clamp(speed/24,0,1)*4+.5)
end
function Vfx.BubbleBeadsForPulse(total,index)
 if type(total)~="number" or total%1~=0 or total<3 or total>7
  or type(index)~="number" or index%1~=0 or index<1 or index>3 then return nil end
 return math.floor(total*index/3)-math.floor(total*(index-1)/3)
end
function Vfx.BubbleCueBeads(cue)
 if type(cue)~="table"then return 1 end
 local expected=Vfx.BubbleBeadsForPulse(cue.BubbleBurstTotal,cue.BubblePulseIndex)
 return if expected and cue.BubblePulseCount==expected then expected else 1
end
function Vfx.BubbleBeadSample(index,count,u,reduced)
 if type(count)~="number"or count%1~=0 or count<1 or count>3
  or type(index)~="number"or index%1~=0 or index<1 or index>count then return nil end
 u=math.clamp(type(u)=="number"and u==u and u or 0,0,1)
 local lead=.28+.72*u
 local travel=math.clamp(lead-(index-1)*.12,0,1)
 local wave=if reduced then 0 else math.sin(u*math.pi*2+index*1.8)*.045
 -- Pure decorative spacing/wobble on the accepted cue's existing endpoints;
 -- no modeled projectile, simulated contact, or authority.
 local lateral=(index-(count+1)*.5)*.105
 return {Travel=travel,Radius=.115+.018*(index%2)+.026*u,
  Side=lateral+wave,Up=.055*math.sin(index*2.1)+(if reduced then 0 else .05*math.sin(u*math.pi)),
  Opacity=(if reduced then .68 else .82)*math.max(0,1-u)^.65}
end
function Vfx.GuidanceScale(enabled)
	-- Cosmetic only. Never consumed by CaptureRules.InVolume or any server
	-- authority. The dashed outer guide is deliberately distinct from hit area.
	return enabled==true and 1.12 or 1
end
return Vfx
