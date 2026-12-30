--!nonstrict
-- Source-only, opt-in future aquarium conservation care metadata.
-- This is a separate, versioned noncombat domain. No existing specimen,
-- economy, receipt, capture or damage state is rewritten or inferred.
-- No automatic current health, health drain/recovery, store, remotes or boot.
local offlineRequire:any=require -- local Lune source harness only
local Canonical=if script and script.Parent then require(script.Parent:WaitForChild("OwnerAquariumCanonicalDependencies"))else offlineRequire("./OwnerAquariumCanonicalDependencies")
local C=Canonical.Catalog
local P=Canonical.Profile
local M={CareCatalogVersion="AquariumConservationCareCapsV1",CareRecordVersion=1,NativeActivationAllowed=false}
-- Proposed per-individual conservation capacity, deliberately not borrowed
-- from any encounter mechanic. Distinct species, separated rarity tiers.
local caps=table.freeze({
 PEBBLEFIN=table.freeze({Rarity="Common",MaxHP=42}),
 ZEBRAANGELFISH=table.freeze({Rarity="Uncommon",MaxHP=67}),
 DARTFIN=table.freeze({Rarity="Uncommon",MaxHP=78}),
 GLOWGILL=table.freeze({Rarity="Rare",MaxHP=113}),
 NEEDLEFIN=table.freeze({Rarity="Rare",MaxHP=131}),
 BRISTLEBACK=table.freeze({Rarity="Rare",MaxHP=143}),
 ANCHORJAW=table.freeze({Rarity="Rare",MaxHP=169}),
 MIREMAW=table.freeze({Rarity="Apex",MaxHP=487}),
})
local function plain(v)return type(v)=="table"and getmetatable(v)==nil end
local function int(v,lo,hi)return type(v)=="number"and v>=lo and v<=hi and v==math.floor(v)end
local function exact(v,fields,max)
 if not plain(v)then return false end;local n=0;for k in pairs(v)do n+=1;if n>max or not fields[k]then return false end end;return n==max
end
local recordFields={Version=true,CareCatalogVersion=true,OwnerUserId=true,SpecimenId=true,SpeciesId=true,CurrentHP=true,CareRevision=true}
function M.GetProposedCapacity(speciesId)
 if type(speciesId)~="string"then return nil,"SpeciesCareCapUnconfigured"end
 local cap=caps[speciesId];local species=C.Species[speciesId]
 if not cap or not species or cap.Rarity~=species.Rarity then return nil,"SpeciesCareCapUnconfigured"end
 return {SpeciesId=speciesId,Rarity=species.Rarity,CareCatalogVersion=M.CareCatalogVersion,ProposedCareMaxHP=cap.MaxHP,
  PerIndividual=true,CurrentHealthVerified=false,SourceOnly=true,NativeActivationAllowed=false},nil
end
-- A trusted future reader/writer can validate a separate care record. Existing
-- profile data remains canonical; old missing care rows are UNKNOWN, never
-- silently initialized to full or zero. Per-school individual states require
-- a future independently approved stable member-ID scheme.
function M.ValidateCareRecord(profile,domain,specimenId,record)
 if not plain(profile)or not int(profile.OwnerUserId,1,9007199254740991)or not P.Id(specimenId)or not plain(profile.Specimens)then return nil,"InvalidCanonicalProfile"end
 local valid,ok=pcall(P.Validate,profile,profile.OwnerUserId,domain)
 if not valid or not ok then return nil,"InvalidCanonicalProfile"end
 local sp=profile.Specimens[specimenId]
 if not sp or sp.Id~=specimenId then return nil,"SpecimenNotOwned"end
 local cap,why=M.GetProposedCapacity(sp.SpeciesId);if not cap then return nil,why end
 if record==nil then
  return {SpeciesId=sp.SpeciesId,Rarity=cap.Rarity,CareCatalogVersion=M.CareCatalogVersion,ProposedCareMaxHP=cap.ProposedCareMaxHP,Status="Untracked",CurrentHealthVerified=false,SourceOnly=true,NativeActivationAllowed=false},nil
 end
 if sp.Count~=1 then return nil,"PerIndividualSchoolIdentityUnavailable"end
 if not exact(record,recordFields,7)or record.Version~=M.CareRecordVersion or record.CareCatalogVersion~=M.CareCatalogVersion then return nil,"InvalidCareRecordVersionOrShape"end
 if record.OwnerUserId~=profile.OwnerUserId or record.SpecimenId~=specimenId or record.SpeciesId~=sp.SpeciesId then return nil,"CareRecordIdentityMismatch"end
 if not int(record.CurrentHP,0,cap.ProposedCareMaxHP)or not int(record.CareRevision,0,1e12)then return nil,"InvalidCareRecordBounds"end
 -- Even a syntactically valid record is not a live authoritative health
 -- projection. The future server writer and reader-first migration need
 -- separate commissioning; keep candidate fields clearly distinct from HP.
 return {SpeciesId=sp.SpeciesId,Rarity=cap.Rarity,CareCatalogVersion=M.CareCatalogVersion,ProposedCareMaxHP=cap.ProposedCareMaxHP,Status="SourceRecordValidated",
  CandidateCurrentHP=record.CurrentHP,CareRevision=record.CareRevision,CurrentHealthVerified=false,SourceOnly=true,NativeActivationAllowed=false},nil
end
function M.ProjectNativeHealth()return nil,"NativeCareHealthAuthorityUnavailable"end
function M.Commit()return false,"NativeCareHealthAuthorityUnavailable"end
return table.freeze(M)
