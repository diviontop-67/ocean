-- Source-only comparative geometric fit. No new source or runtime authority.
local fs=require("@lune/fs");local serde=require("@lune/serde")
local R=require("../../../ocean_v12_multifish_candidate/src/overhaul_world/AquariumExhibitRules")
local B="ocean_art_work/aquarium_planning/"
local data=serde.decode("json",fs.readFile(B.."EXHIBIT_SUPPLEMENT_RESULT.json"))
local manifest=serde.decode("json",fs.readFile("ocean_art_work/aquarium_exhibits_modern/apex_semicircular_expansion/models/TankApexA/TankApexA_ARTIST_MANIFEST.json"))
assert(manifest.ProposedExpandedWetSize[1]==20 and manifest.ProposedExpandedWetSize[2]==11 and manifest.ProposedExpandedWetSize[3]==28.8)
assert(manifest.ExpandedMarkerSourceOnlyUnapprovedRuntime and manifest.PriorCanonicalWetUnchanged)
local rows={}
for _,wet in ipairs({{18.9,9.5,27.4},manifest.ProposedExpandedWetSize})do
 local lo={math.huge,math.huge,math.huge}
 local case={WetXYZ=wet,ActualThreeApprovedMiremawLODs={}}
 for _,q in ipairs(data.Variants)do if q.Key:find("Miremaw")then
  local body={X=q.RestSize[1],Y=q.RestSize[2],Z=q.RestSize[3]}
  local f=R.Fit(body,{X=wet[1],Y=wet[2],Z=wet[3]},"MIREMAW","Large")
  assert(f and f.Boss)
  local support=q.CertifiedBossYawSupports["0.1"]
  local m={wet[1]*.5-f.RadiusX-support[1]*f.Scale,wet[2]*.5-f.RadiusY-q.CertifiedVerticalHalf*f.Scale,wet[3]*.5-f.RadiusZ-support[2]*f.Scale}
  for i=1,3 do lo[i]=math.min(lo[i],m[i])end
  table.insert(case.ActualThreeApprovedMiremawLODs,{Variant=q.Key,Fit=f,ExactContinuousWeightedSourceMarginXYZ=m})
 end end
 case.MinAcrossActualThreeLODs=lo;case.PassAllIndependentContinuousOrbitAndYaw=lo[1]>0 and lo[2]>0 and lo[3]>0
 assert(#case.ActualThreeApprovedMiremawLODs==3 and case.PassAllIndependentContinuousOrbitAndYaw)
 case.CenterPlotXYZ=if wet==manifest.ProposedExpandedWetSize then manifest.ProposedExpandedWetMarkerPlotXYZ else {0,12.42,13}
 table.insert(rows,case)
end
local out={SourceOnly=true,NativeStudioVerified=false,NoLiveMarkerOrCapacityChange=true,Cases=rows,ManifestSHA256="58700a13a0fbf23af66ad59635e9d1b1761fe4422e8a058e51b9a6dd5d8a2606",ActualGeometryProofSHA256="3f38597841b1f41f1a5e41e5602039266cbca692b4888188708112a3864a8e2c",RulesSHA256="6e4550e485d67e91438e00011dab113733ee35794d497306a2c04473d4aff29f",WeightedGeometryCertificateSHA256="f449246b73471276a1bb92010a10ea3c635feb5d4d720c039a2a3596f8018777"}
fs.writeFile(B.."multifish_independent_qa/APEX_FINAL_OLD_AND_EXPANDED_MIREMAW_CONTINUOUS_FIT.json",serde.encode("json",out,true))
for _,q in ipairs(rows)do print(table.concat(q.WetXYZ,","),table.concat(q.MinAcrossActualThreeLODs,","))end
