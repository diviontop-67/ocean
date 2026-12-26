--!nonstrict
-- Fictional arcade boss minigame, not a physical tether or weapon model.
-- The player reads two separate glow-plate windows, maintains a bounded
-- SAFE/WARNING/DANGER meter, and manually deploys containment after both.
local V=if script then Vector3 else require("@lune/roblox").Vector3
local CF=if script then CFrame else require("@lune/roblox").CFrame
local Boss={}
Boss.Intent={Ease=true,Steady=true,Pull=true}
Boss.PlateOffsets={V.new(11.3672727273,8.13,0),V.new(-9.2509090909,5.6130629371,0)}
function Boss.AnchorPoint(entity)
	local h=entity.Heading
	if not h or h.Magnitude<.001 then h=V.new(0,0,-1) end
	local basis=CF.lookAt(entity.Position,entity.Position+h)*CF.Angles(0,math.pi*.5,0)
	local ix=math.clamp((entity.BossProgress or 0)+1,1,2)
	return basis:PointToWorldSpace(Boss.PlateOffsets[ix])
end
function Boss.Window(entity,now)
	if not entity or entity.Claim or entity.State=="CAPTURED" then return false,"Unavailable" end
	if entity.BossProgress>=2 and entity.State=="RECOVERY" and now<entity.StateEndsAt then return true,"ContainmentReady" end
	if entity.BossProgress<2 and (entity.State=="RECOVERY" or entity.State=="STUNNED") and now<entity.StateEndsAt then return true,"PlateExposed" end
	return false,"WaitForRecovery"
end
function Boss.Begin(now,stage)
	assert(stage==1 or stage==2)
	return {Stage=stage,StartedAt=now,LastAt=now,Tension=.46,Progress=0,Intent="Steady",IntentAt=now,State="SAFE",Pulling=false}
end
function Boss.SetIntent(t,intent,now)
	if not Boss.Intent[intent] then return false end
	t.Intent=intent;t.IntentAt=now;return true
end
function Boss.Step(t,now,anchorLock,roleScale)
	local dt=math.clamp(now-t.LastAt,0,.2);t.LastAt=now
	if now-t.StartedAt>28 then return "TimedOut" end
	-- Predictable, visible creature rhythm independent of client timestamps.
	-- An active press is needed to bank progress; neutral/AFK cannot complete.
	local rhythm=math.sin((now-t.StartedAt)*2.15+(t.Stage-1)*.7)
	t.Pulling=rhythm>.20
	local intent=(now-t.IntentAt<=.7) and t.Intent or "Steady"
	local drift=t.Pulling and .16 or -.07
	local scale=type(roleScale)=="number" and roleScale==roleScale and math.clamp(roleScale,1,1.26) or 1
	drift/=scale
	if anchorLock then drift*=.62 end
	if intent=="Ease" then drift-=.23
	elseif intent=="Pull" then drift+=.15
	else drift+=(.46-t.Tension)*.85 end
	t.Tension=math.clamp(t.Tension+drift*dt,.05,1)
	t.State=t.Tension<.68 and "SAFE" or t.Tension<.9 and "WARNING" or "DANGER"
	if t.Tension>=.98 then return "Snapped" end
	if intent=="Pull" and t.State=="SAFE" and t.Tension>=.20 and now-t.StartedAt>=1.0 then
		t.Progress=math.min(1,t.Progress+dt/(t.Stage==1 and 4.4 or 4.8))
	end
	if t.Progress>=1 then return "Complete" end
	return nil
end
function Boss.Snapshot(t)
	if not t then return nil end
	return {Stage=t.Stage,Tension=t.Tension,Progress=t.Progress,State=t.State,Pulling=t.Pulling,Intent=t.Intent,StartedAt=t.StartedAt}
end
return Boss
