--!nonstrict
-- Presentation only: canonical ordinary specimen dimensions select the
-- measured flexible net visual. Never changes reach, skill, capacity, mass,
-- capture eligibility, receipts or any other gameplay state.
-- Offline path is intentionally a runtime-local fallback. Native imports
-- resolve only the exact declarative ReplicatedStorage module.
local function offlineCatalog()
 local loadOffline: any = require
 return loadOffline("../subcapture/CreatureCatalog")
end
local Catalog=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureCatalog"))else offlineCatalog()
local R={}
local V=if script then Vector3 else require("@lune/roblox").Vector3
local CENTER=.425
local SECTIONS={{-.70,.12},{-.60,.42},{-.30,.80},{.15,1.11},{.65,1.30},{1.10,1.41},{1.55,1.46}}
local legal={PEBBLEFIN=true,DARTFIN=true,BRISTLEBACK=true,ANCHORJAW=true}
local compact=V.new(.29,.29,.24)
R.Compact=compact
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e12 end
local function id(n)return type(n)=="string"and #n>=1 and #n<=128 end
local function radiusAt(x)
 for i=1,#SECTIONS-1 do
  local a,b=SECTIONS[i],SECTIONS[i+1]
  if a[1]<=x and x<=b[1]then return a[2]+(b[2]-a[2])*(x-a[1])/(b[1]-a[1])end
 end
 return 0
end
function R.Fit(species,size)
 if type(species)~="string"or not legal[species]or not Catalog.ValidSize(size)then return nil end
 local d=Catalog.Get(species);if not d or d.Boss or d.WaterType~="Freshwater"or not finite(d.Length)or not finite(d.Radius)then return nil end
 local f=Catalog.Scale(size);local L,r=d.Length*f,d.Radius*f
 local axial=(L+.60)/2.25;local radial=.67
 for i=0,200 do
  local t=-1+i/100
  local inside=radiusAt(CENTER+t*L/(2*axial))*.92
  if inside<=0 then return nil end
  radial=math.max(radial,(r*math.sqrt(math.max(0,1-t*t))+.10)/inside)
 end
 if axial<1.30 or axial>2.70 or radial<.65 or radial>1.60 then return nil end
 -- Source +X length maps to runtime -Z. Radial dimensions X/Y.
 return V.new(radial,radial,axial)
end
function R.Shift(scale)return math.max(0,(scale.Z-1.45)*1.42)+math.max(0,(scale.X-.80)*.50)end
local allowed={}
for species in pairs(legal)do for _,size in ipairs({"Small","Standard","Large"})do
 local v=R.Fit(species,size);if v then allowed[#allowed+1]=v end
end end
function R.VerifiedScale(v)
 if typeof(v)~="Vector3" or not finite(v.X) or not finite(v.Y) or not finite(v.Z)then return nil end
 for _,s in ipairs(allowed)do if (s-v).Magnitude<.0001 then return s end end
 return nil
end
-- Server snapshot originates in actual CaptureService/Encounter registry.
-- Public carrier receives only a bounded fit vector and accepted claim
-- clock, not hidden species/identity or a client-chosen model size.
function R.ForClaim(model,snapshot,now)
 if not model or type(snapshot)~="table"or snapshot.Phase~="RETRIEVING"or snapshot.FrameId~="GUPPY-01"
  or model:GetAttribute("TT_V12FrameId")~="GUPPY-01"or not id(snapshot.ExpeditionId)or not finite(now)
  or snapshot.BossMode~=nil then return nil end
 local owner=model:GetAttribute("TT_V12OwnerUserId");local vehicle=model:GetAttribute("TT_V12VehicleId")
 if not finite(owner)or owner<=0 or owner%1~=0 or not id(vehicle)then return nil end
 local e=snapshot.Target;local at,ending=snapshot.PhaseStartedAt,snapshot.PhaseEndsAt
 if type(e)~="table"or not id(e.Id)or e.Claimed~=true or e.ClaimStage~="Retrieving"
  or e.ClaimOwner~=owner or e.ClaimVehicleId~=vehicle
  or e.ClaimExpeditionId~=snapshot.ExpeditionId or e.ClaimFrameId~="GUPPY-01"
  or not finite(at)or not finite(ending)or not finite(e.ClaimAt)or not finite(e.ClaimEndsAt)
  or at<0 or ending-at<.045 or ending-at>2.5 or now<at-.20 or now>ending+.10
  or math.abs(e.ClaimAt-at)>.002 or math.abs(e.ClaimEndsAt-ending)>.002 then return nil end
 if e.WaterType~="Freshwater"then return nil end
 local fit=R.Fit(e.SpeciesId,e.SizeClass);local def=Catalog.Get(e.SpeciesId)
 if not fit or not def or not finite(e.Length)or math.abs(e.Length-def.Length*Catalog.Scale(e.SizeClass))>.005 then return nil end
 return fit,at,ending
end
return R
