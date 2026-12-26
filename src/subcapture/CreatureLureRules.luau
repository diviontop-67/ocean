--!nonstrict
-- Optional reusable virtual aquarium lure. This is a local ecological nudge,
-- not a catch, reward, spawn, combat or rarity modifier. The actual registry
-- owns eligibility/placement and bounded real water movement.
local V=if script then Vector3 else require('@lune/roblox').Vector3
local Catalog=if script then require(script.Parent.CreatureCatalog) else require('./CreatureCatalog')
local Capture=if script then require(script.Parent.CaptureRules) else require('./CaptureRules')
local L={Cooldown=45,MaxActive=6,MaxCooldowns=128}
local profiles={
 PEBBLEFIN={Duration=12,Radius=17,Interest=.62,MaxFish=4,School=true},
 DARTFIN={Duration=9,Radius=18,Interest=.45,MaxFish=2},
 BRISTLEBACK={Duration=10,Radius=14,Interest=.42,MaxFish=2},
 NEEDLEFIN={Duration=9,Radius=18,Interest=.48,MaxFish=2},
 ANCHORJAW={Duration=10,Radius=13,Interest=.40,MaxFish=2},
 GLOWGILL={Duration=11,Radius=15,Interest=.58,MaxFish=3,Dim=true},
}
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<1e13 end
local function id(x)return type(x)=='string' and #x>0 and #x<=128 end
function L.Profile(speciesId)
 local p=profiles[speciesId];return p and table.clone(p) or nil
end
function L.ActorMatches(lure,a,now)
 return type(lure)=='table' and type(a)=='table' and finite(now) and now<lure.EndsAt and now>=lure.StartedAt and a.Phase=='Flight' and
  a.UserId==lure.OwnerUserId and a.Generation==lure.Generation and a.VehicleId==lure.VehicleId and a.ExpeditionId==lure.ExpeditionId and a.WorldSessionId==lure.WorldSessionId and
  a.WaterType==lure.WaterType and a.ZoneId==lure.ZoneId and Capture.FiniteVector(a.Position)
end
function L.New(uid,a,speciesId,siteId,position,now)
 local p=profiles[speciesId]
 if not p or not id(siteId) or not finite(now) or not finite(uid) or uid<1 or uid%1~=0 or type(a)~='table' or a.UserId~=uid or a.Phase~='Flight' or not finite(a.Generation) or a.Generation<1 or a.Generation%1~=0 or not id(a.VehicleId) or not id(a.ExpeditionId) or not id(a.WorldSessionId) or not Capture.FiniteVector(position) or position.Y>=0 or not id(a.ZoneId) or not Catalog.InZone(speciesId,a.ZoneId,a.WaterType) then return nil end
 if p.Dim and (a.BrightLight==true or not finite(a.Speed) or a.Speed>4) then return nil end
 return {Id=siteId,SpeciesId=speciesId,Position=position,StartedAt=now,EndsAt=now+p.Duration,OwnerUserId=uid,Generation=a.Generation,
  VehicleId=a.VehicleId,ExpeditionId=a.ExpeditionId,WorldSessionId=a.WorldSessionId,WaterType=a.WaterType,ZoneId=a.ZoneId}
end
function L.View(l)
 if not l then return nil end
 return {Id=l.Id,SpeciesId=l.SpeciesId,Position=l.Position,StartedAt=l.StartedAt,EndsAt=l.EndsAt,OwnerUserId=l.OwnerUserId,VehicleId=l.VehicleId,ExpeditionId=l.ExpeditionId,Generation=l.Generation,WorldSessionId=l.WorldSessionId}
end
function L.Eligible(l,e,now)
 if type(l)~='table' or type(e)~='table' or not finite(now) or now<l.StartedAt or now>=l.EndsAt or e.State~='CRUISE' or e.Claim or e.PrivateOwner or e.SpeciesId~=l.SpeciesId or e.WaterType~=l.WaterType or e.ZoneId~=l.ZoneId or not Capture.FiniteVector(e.Position) then return false end
 local p=profiles[l.SpeciesId];if not p or (e.Position-l.Position).Magnitude>p.Radius then return false end
 if now<(e.ProvokedUntil or 0) or now<(e.TimeoutFleeUntil or 0) or now<(e.MissUntil or 0) then return false end
 for uid,w in pairs(e.CaptureWindows or {})do
  if uid~=l.OwnerUserId and type(w)=='table' and finite(w.Deadline) and now<w.Deadline then return false end
 end
 return true
end
-- Deterministic closest actual members, one influence per entity; school
-- lures never pull a fabricated or unrelated second school. Only at most six
-- current owners and the registry's real ≤80 entries are considered.
function L.Assign(lures,entities,now,clear)
 local rows={}
 for _,l in pairs(lures)do
  if profiles[l.SpeciesId] then
   for _,e in pairs(entities)do
    if L.Eligible(l,e,now) then
     table.insert(rows,{Lure=l,Entity=e,Distance=(e.Position-l.Position).Magnitude})
    end
   end
  end
 end
 table.sort(rows,function(a,b)
  if a.Distance~=b.Distance then return a.Distance<b.Distance end
  if a.Lure.Id~=b.Lure.Id then return a.Lure.Id<b.Lure.Id end
  return a.Entity.Id<b.Entity.Id
 end)
 local selected,counts,groups={},{},{}
 for _,r in ipairs(rows)do
  local l,e=r.Lure,r.Entity;local p=profiles[l.SpeciesId];local count=counts[l.Id] or 0
  local group=groups[l.Id];local fitsGroup=not p.School or count==0 or (group~=false and e.SchoolId==group)
  if not selected[e.Id] and count<p.MaxFish and fitsGroup and (not clear or clear(e.Position,l.Position,e)) then
   selected[e.Id]=l;counts[l.Id]=count+1
   if p.School and count==0 then groups[l.Id]=e.SchoolId or false end
  end
 end
 return selected
end
function L.Bias(l,e,desired,maxSpeed,now)
 if not L.Eligible(l,e,now) or not Capture.FiniteVector(desired) or not finite(maxSpeed) or maxSpeed<=0 then return desired end
 local p=profiles[l.SpeciesId];local a=(e.Seed or 0)*2.399963
 -- Keep a little individualized space rather than stacking fish at one
 -- point. The ordinary movement sampler still clips against water/terrain.
 local offset=V.new(math.cos(a)*1.55,math.sin(a*.61)*.40,math.sin(a)*1.55)
 local delta=l.Position+offset-e.Position
 local speed=math.min(maxSpeed,delta.Magnitude)
 local interest=delta.Magnitude>.001 and delta.Unit*speed or V.zero
 local result=desired:Lerp(interest,p.Interest)
 if result.Magnitude>maxSpeed then result=result.Unit*maxSpeed end
 return result
end
return L
