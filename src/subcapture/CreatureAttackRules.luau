--!nonstrict
-- Fictional game encounter timing/boundaries only. These normalized regions
-- are the actual shared readable virtual danger shapes, not real weapons.
local V=if script then Vector3 else require('@lune/roblox').Vector3
local Capture=if script then require(script.Parent.CaptureRules) else require('./CaptureRules')
local A={SweepVerticalHalf=4.5,BossHoldSeconds=4.0,OrdinaryHoldSeconds=2.5}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e13 end
function A.HorizontalDirection(v)
 local h=V.new(v.X,0,v.Z)
 return h.Magnitude>.001 and h.Unit or V.new(0,0,-1)
end
function A.SweepContains(origin,direction,point,radius,verticalHalf)
 if not Capture.FiniteVector(origin) or not Capture.FiniteVector(direction) or not Capture.FiniteVector(point) or not finite(radius) or radius<=0 or not finite(verticalHalf) or verticalHalf<=0 then return false end
 local d=point-origin;local h=V.new(d.X,0,d.Z)
 return math.abs(d.Y)<=verticalHalf+1e-5 and h.Magnitude<=radius+1e-5 and h:Dot(A.HorizontalDirection(direction))>=-1e-5
end
function A.FrontRadius(radius,alpha)
 if not finite(radius) or radius<=0 or not finite(alpha) then return 0 end
 return radius*math.clamp(alpha,0,1)
end
-- Test crossing of the actual expanding virtual radial front between two
-- accepted server samples. A fast lateral/vertical move can avoid the front;
-- no damage outside the bounded radius, no hit after the ring has passed.
function A.FrontCrosses(origin,priorPoint,point,priorRadius,currentRadius,maxRadius)
 if not Capture.FiniteVector(origin) or not Capture.FiniteVector(priorPoint) or not Capture.FiniteVector(point) or not finite(priorRadius) or not finite(currentRadius) or not finite(maxRadius) or priorRadius<0 or currentRadius<priorRadius or currentRadius>maxRadius+1e-5 then return false end
 local d0=(priorPoint-origin).Magnitude;local d1=(point-origin).Magnitude
 if math.min(d0,d1)>maxRadius+1e-5 then return false end
 local a=d0-priorRadius;local b=d1-currentRadius
 -- Equality at either boundary is intentional. Once a wave has passed a
 -- stationary point, subsequent positive/negative same-side intervals don't hit.
 return (a>=-1e-5 and b<=1e-5) or (a<=1e-5 and b>=-1e-5)
end
function A.SkippedTell(telegraph,now,rawDt)
 return not telegraph or not finite(now) or not finite(rawDt) or not finite(telegraph.ActiveAt) or not finite(telegraph.EndsAt) or now>=telegraph.EndsAt or rawDt>.45
end
function A.BossPattern(attackCount,bossProgress)
 local kind=({'Sweep','MudBurst','Hold'})[(attackCount-1)%3+1]
 -- After one real plate is secured, a single later sweep pattern may use
 -- three separately telegraphed pulses. Its aggregate existing damage stays 28.
 local pulses=kind=='Sweep' and (bossProgress or 0)>=1 and 3 or 1
 return kind,pulses
end
function A.PulseDamage(base,pulse,count)
 if count~=3 then return base end
 local each=math.floor(base/3)
 return pulse==3 and base-each*2 or each
end
function A.HoldBeat(start,now)
 local t=math.max(0,now-start)
 if t<.45 then return 'Clamp',start,start+.45 end
 if t<1.45 then return 'Lift',start+.45,start+1.45 end
 if t<2.35 then return 'Roll',start+1.45,start+2.35 end
 if t<A.BossHoldSeconds then return 'Dive',start+2.35,start+A.BossHoldSeconds end
 return nil
end
return A
