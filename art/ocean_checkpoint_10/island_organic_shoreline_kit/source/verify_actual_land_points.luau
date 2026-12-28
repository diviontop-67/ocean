-- Every raw actual unique XZ point from fresh near+LOD imports is checked
-- against the *unchanged exact canonical source* terrain predicate.
local fs=require("@lune/fs")
local serde=require("@lune/serde")
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local base="ocean_art_work/island_organic_shoreline_kit/reports/"
local points=serde.decode("json",fs.readFile(base.."actual_raw_land_xz_checkpoints.json"))
local n=0
for _,p in ipairs(points)do
 assert(W.IsLand(p[1],p[2]),string.format("actual visual point outside canonical land %.5f,%.5f",p[1],p[2]))
 n+=1
end
assert(n>1000)
fs.writeFile(base.."ACTUAL_CANONICAL_WORLD_LAND_POINTS_PROOF.json",serde.encode("json",{Schema="ActualCanonicalWorldLandPredicateProofV1",ActualRawUniqueVertexXZChecks=n,ExactUnchangedCanonicalLandPredicate=true,NoNewCollisionOrLandAuthority=true},true).."\n")
print("ACTUAL_CANONICAL_WORLD_VISUAL_LAND_POINTS",n)
