--!nonstrict
-- Existing canonical profiles remain unchanged, no inferred current HP.
local P=require("../src/aquarium/AquariumProfile")
local C=require("../src/aquarium/AquariumCatalog")
local D=require("../src/aquarium/AquariumConstructionDomain")
local M=require("../src/aquarium/AquariumConservationCareHealth")
local n=0;local function ck(v,m)n+=1;assert(v,m or ("check "..n))end
local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~="table"then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local rank={Common=1,Uncommon=2,Rare=3,Apex=4}
local ids,seen,caps={},{},{}
for id,row in pairs(C.Species)do
 ids[#ids+1]=id;local v,e=M.GetProposedCapacity(id);ck(v,tostring(e));eq(v.Rarity,row.Rarity);eq(v.SourceOnly,true);eq(v.NativeActivationAllowed,false);eq(v.CurrentHealthVerified,false);eq(v.CurrentHP,nil);ck(not seen[v.ProposedCareMaxHP]);seen[v.ProposedCareMaxHP]=true;caps[id]=v.ProposedCareMaxHP
end
table.sort(ids);eq(#ids,8);for _,a in ipairs(ids)do for _,b in ipairs(ids)do if rank[C.Species[a].Rarity]<rank[C.Species[b].Rarity]then ck(caps[a]<caps[b],"rarity capacity tiers do not overlap")end end end
local _,why=M.GetProposedCapacity("ArtOnlyUnregisteredFish");eq(why,"SpeciesCareCapUnconfigured")
local domain=D.new({PricingApprovalSHA256=D.SourceSHA256});local at=1700500100;local p=P.New(700,at)
for i,id in ipairs(ids)do
 local sid=("Specimen_700_%d"):format(i);local size=if id=="MIREMAW"then "Large"else "Standard"
 p.Specimens[sid]={Id=sid,SpeciesId=id,SizeClass=size,Count=1,Quality="Secure",CapturedAt=at,Location="Stored",MassGrams=C.SpecimenMassGrams(id,size,1,nil)}
 p.FishIndex[id]={FirstAt=at,BestSize=size,Count=1}
end
p.SpecimenHighWater=#ids;p.NextSpecimen=#ids+1;ck(P.Validate(p,700))
local old=P.Copy(p);local granular=P.Reconcile(p,700,at,domain);ck(granular and P.Validate(granular,700,domain));local saved=P.Copy(granular)
local function fixture(profile,d,sid,record)
 local before=P.Copy(profile);local out,why=M.ValidateCareRecord(profile,d,sid,record);ck(same(profile,before),"conservation reader never rewrites canonical profile");return out,why
end
for i,id in ipairs(ids)do
 local sid=("Specimen_700_%d"):format(i)
 local v=fixture(p,nil,sid,nil);eq(v.Status,"Untracked");eq(v.CurrentHP,nil);eq(v.CandidateCurrentHP,nil);eq(v.ProposedCareMaxHP,caps[id])
 local q=fixture(granular,domain,sid,nil);eq(q.Status,"Untracked");eq(q.CurrentHealthVerified,false)
 local r={Version=M.CareRecordVersion,CareCatalogVersion=M.CareCatalogVersion,OwnerUserId=700,SpecimenId=sid,SpeciesId=id,CurrentHP=math.floor(caps[id]/2),CareRevision=2}
 local before=P.Copy(r);local q2=fixture(granular,domain,sid,r);eq(q2.Status,"SourceRecordValidated");eq(q2.CandidateCurrentHP,r.CurrentHP);eq(q2.CurrentHP,nil);eq(q2.CurrentHealthVerified,false);eq(q2.NativeActivationAllowed,false);ck(same(r,before))
 for _,hp in ipairs({0,caps[id]})do local edge=P.Copy(r);edge.CurrentHP=hp;local a=fixture(granular,domain,sid,edge);eq(a.CandidateCurrentHP,hp)end
 for _,bad in ipairs({-1,caps[id]+1,caps[id]+.5,0/0,math.huge})do local edge=P.Copy(r);edge.CurrentHP=bad;local rejected,reason=fixture(granular,domain,sid,edge);eq(rejected,nil);eq(reason,"InvalidCareRecordBounds")end
 local function reject(edit,reason)local x=P.Copy(r);edit(x);local got,err=fixture(granular,domain,sid,x);eq(got,nil);eq(err,reason)end
 reject(function(x)x.Version+=1 end,"InvalidCareRecordVersionOrShape")
 reject(function(x)x.OwnerUserId=701 end,"CareRecordIdentityMismatch")
 reject(function(x)x.SpecimenId="Specimen_700_999"end,"CareRecordIdentityMismatch")
 reject(function(x)x.SpeciesId="ArtOnlyUnregisteredFish"end,"CareRecordIdentityMismatch")
 reject(function(x)x.Coins=0 end,"InvalidCareRecordVersionOrShape")
 reject(function(x)x.CareRevision=-1 end,"InvalidCareRecordBounds")
end
ck(same(p,old));ck(same(granular,saved))
local unknown,err=fixture(granular,domain,"Specimen_700_999",nil);eq(unknown,nil);eq(err,"SpecimenNotOwned")
local school=P.New(800,at);local sid="Specimen_800_1"
school.Specimens[sid]={Id=sid,SpeciesId="PEBBLEFIN",SizeClass="Small",Count=2,Quality="Secure",CapturedAt=at,Location="Stored",MassGrams=C.SpecimenMassGrams("PEBBLEFIN","Small",2,nil)}
school.SpecimenHighWater=1;school.NextSpecimen=2;school.FishIndex.PEBBLEFIN={FirstAt=at,BestSize="Small",Count=2}
ck(P.Validate(school,800));local a=fixture(school,nil,sid,nil);eq(a.Status,"Untracked")
local b,reason=fixture(school,nil,sid,{Version=M.CareRecordVersion,CareCatalogVersion=M.CareCatalogVersion,OwnerUserId=800,SpecimenId=sid,SpeciesId="PEBBLEFIN",CurrentHP=21,CareRevision=0});eq(b,nil);eq(reason,"PerIndividualSchoolIdentityUnavailable")
local live,reason=M.ProjectNativeHealth();eq(live,nil);eq(reason,"NativeCareHealthAuthorityUnavailable");local yes,reason2=M.Commit();eq(yes,false);eq(reason2,"NativeCareHealthAuthorityUnavailable")
print("Aquarium conservation care cap source-only: "..n.." checks; 8 distinct species capacities and strict rarity; existing profiles unchanged; no inferred current HP, writer or activation.")
