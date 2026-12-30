-- Actual typed source packet and exact source module; synthetic detached rigs only.
-- No Roblox Studio, avatar API, native asset generation, live models, game activation or mutation.
local fs=require('@lune/fs');local rb=require('@lune/roblox');local serde=require('@lune/serde');local luau=require('@lune/luau')
local D=require('../src/overhaul_world/VisitorNativeRosterSourceData')
local source=fs.readFile('src/overhaul_world/VisitorNativeRosterAdmission.luau');assert(luau.compile(source))
local f=assert(loadstring(source));local env: {[string]: any}=setmetatable({Enum=rb.Enum,require=function(path)assert(path=='./VisitorNativeRosterSourceData');return D end},{__index=getfenv()}) :: any;setfenv(f,env);local M=f()
local Rules=require('../src/overhaul_world/VisitorRouteRules')
local raw=fs.readFile('art/visitor_native_roster_source_v1/NATIVE_VISITOR_ROSTER_36_INERT_DESCRIPTION_DATA_TEST_ONLY.rbxmx')
assert(serde.hash('sha256',raw)==D.TypedPacketSHA256)
assert(serde.hash('sha256',fs.readFile('art/visitor_native_roster_source_v1/ACTUAL_FREE_NATIVE_VISITOR_ROSTER_SOURCE_ONLY.json'))==D.RosterSHA256)
assert(serde.hash('sha256',fs.readFile('art/visitor_native_roster_source_v1/OFFICIAL_PUBLIC_NATIVE_ROSTER_CATALOG_RECEIPTS.json'))==D.CatalogReceiptSHA256)
assert(serde.hash('sha256',fs.readFile('art/visitor_native_roster_source_v1/OFFICIAL_FREE_BUNDLE_REFERENCE_PREVIEW_RECEIPTS.json'))==D.BundleReceiptSHA256)
local sourceModel=rb.deserializeModel(raw)[1]
local function decode(s)return serde.decode('json',s)end
local n=0;local function ck(v,msg)n+=1;assert(v,msg or ('assertion '..n))end
local function deny(v,reason,expected)ck(v==nil and (not expected or reason==expected),tostring(v)..' '..tostring(reason)..' expected '..tostring(expected))end
local h,why=M.VerifyTypedSourcePacket(sourceModel,decode);ck(h~=nil,tostring(why));ck(h.R6RecipeCount==36 and h.R15RecipeCount==36 and h.CompleteKnownR15CoverageRows==6 and not h.NativeActivationAllowed and not h.NativeStudioVerified)
local source6=sourceModel.R6_ActualNativeDescriptionData_NotAvatarModels;local source15=sourceModel.R15_OfficialFreeBundleRecipeData_NotAvatarModels
local a=source6.Visitor_R6_01;local originalShirt=a.Shirt;a.Shirt=123;deny(M.VerifyTypedSourcePacket(sourceModel,decode));a.Shirt=originalShirt
local originalHead=a.Head;a.Head=987;deny(M.VerifyTypedSourcePacket(sourceModel,decode));a.Head=originalHead
local originalColor=a.HeadColor;a.HeadColor=rb.Color3.fromRGB(23,31,12);deny(M.VerifyTypedSourcePacket(sourceModel,decode));a.HeadColor=originalColor
local dup=rb.Instance.new('HumanoidDescription');dup.Name=a.Name;dup.Parent=source6;deny(M.VerifyTypedSourcePacket(sourceModel,decode));dup:Destroy()
local unexpected=rb.Instance.new('Folder');unexpected.Name='UnexpectedNativeDescription';unexpected.Parent=a;deny(M.VerifyTypedSourcePacket(sourceModel,decode));unexpected:Destroy()
local rf=source15.Visitor_R15_01;local old=rf.OfficialFreeOutfitId.Value;rf.OfficialFreeOutfitId.Value=old+1;deny(M.VerifyTypedSourcePacket(sourceModel,decode));rf.OfficialFreeOutfitId.Value=old
local oldJson=rf.NativeWardrobeOverridesJSON.Value;rf.NativeWardrobeOverridesJSON.Value='{"HatAccessory":"123"}';deny(M.VerifyTypedSourcePacket(sourceModel,decode));rf.NativeWardrobeOverridesJSON.Value=oldJson
sourceModel.NativeActivationAllowed.Value=true;deny(M.VerifyTypedSourcePacket(sourceModel,decode));sourceModel.NativeActivationAllowed.Value=false
deny(M.VerifyTypedSourcePacket(sourceModel,function()coroutine.yield()end));deny(M.VerifyTypedSourcePacket(sourceModel,function()error('unavailable')end))
local decoderCalls=0;local latePacket,latePacketReason=M.VerifyTypedSourcePacket(sourceModel,function(text)decoderCalls+=1;if decoderCalls==35 then a.Shirt=123 end;return decode(text)end);a.Shirt=originalShirt;deny(latePacket,latePacketReason);ck(decoderCalls==36)
decoderCalls=0;local earlierMap=nil;local lateMap,lateMapReason=M.VerifyTypedSourcePacket(sourceModel,function(text)local parsed=decode(text);decoderCalls+=1;if decoderCalls==1 then earlierMap=parsed elseif decoderCalls==35 then earlierMap.HatAccessory='123' end;return parsed end);deny(lateMap,lateMapReason);ck(decoderCalls==36)
ck(M.VerifyTypedSourcePacket(sourceModel,decode)~=nil)
local ids={};local coverage=0
for i=1,36 do
 local key=string.format('Visitor_%02d',i);local r=M.SourceRecipe(h,key,'R6');local q=M.SourceRecipe(h,key,'R15')
 ck(r~=nil and q~=nil and r.SourceId==string.format('Visitor_R6_%02d',i) and q.SourceId==string.format('Visitor_R15_%02d',i));ck(r.RigType=='R6' and q.RigType=='R15' and r.CompleteKnownSourceCoverage and not r.NativeStudioVerified and r.UseNativeAvatarSettings==false)
 ck(r.CurrentCatalogRecheckRequired and r.FreshOfficialNativeModelAndRigMotionFitRequired and r.NoPurchaseOrPrivatePlayerAvatarFetch)
 if q.CompleteKnownSourceCoverage then coverage+=1 end
 for _,id in ipairs(r.ExactRecipe.ApprovedNativeWardrobeAssetIds)do local z=M.CatalogSourceReceipt(h,id);ck(z and z.PriceInRobux==0 and z.CreatorId==1 and z.IsForSale and z.SaleLocationType==5);ids[id]=true end
end
local idCount=0;for _ in pairs(ids)do idCount+=1 end;ck(idCount==36 and coverage==6)
deny(M.SourceRecipe({},'Visitor_01','R6'));deny(M.SourceRecipe(h,'Visitor_37','R6'));deny(M.SourceRecipe(h,'Visitor_01','Unknown'));ck(M.CatalogSourceReceipt(h,0)==nil);deny(M.BindNative())
local function req(t,m,near,ordinal,rig,generation,ok)
 return {Target=t,Mobile=m,Near=near,VisitOrdinal=ordinal or 1,RequestedRigType=rig or 'R6',Generation=generation or 1,NativeMotionAdapterVerifiedForRequestedRig=ok==true}
end
-- Actual previous verified route cap parity, zero-target/distant, exact old fallback names/order.
local targetFixtures:{any}={-999,-1,0,.5,1,5,6,7,8,9,10000,'8',false,math.huge,-math.huge,0/0}
for _,mobile in ipairs({false,true})do for _,near in ipairs({false,true})do for _,target in ipairs(targetFixtures)do
 for _,requested in ipairs({'R6','R15'})do
  local q=M.PlanVisit(h,req(target,mobile,near,17,requested,1,false),{});local expected=Rules.VisibleCount(target,mobile,near)
  ck(q~=nil and #q.Items==expected and q.VisibleCap==(if mobile then 6 else 8));ck(q.ExactLegacyFallback and q.ActualPlannedRigType=='R15' and not q.NativeCandidatePlanOnly and not q.NativeActivationAllowed)
  for i,x in ipairs(q.Items)do ck(x.AppearanceId==D.LegacyFallbackR15Names[i] and x.RigType=='R15' and x.ExistingLegacyFallback)end
 end
end end end
deny(M.PlanVisit({},req(8,false,true),{}));deny(M.PlanVisit(h,req(8,false,true,0),{}));deny(M.PlanVisit(h,req(8,false,true),{{}}));deny(M.PlanVisit(h,req(8,false,true),{[1]={},[3]={}}))
local r6names={'HumanoidRootPart','Head','Torso','Left Arm','Right Arm','Left Leg','Right Leg'}
local r15names={'HumanoidRootPart','Head','UpperTorso','LowerTorso','LeftUpperArm','LeftLowerArm','LeftHand','RightUpperArm','RightLowerArm','RightHand','LeftUpperLeg','LeftLowerLeg','LeftFoot','RightUpperLeg','RightLowerLeg','RightFoot'}
local r6j={{'RootJoint','HumanoidRootPart','Torso'},{'Neck','Torso','Head'},{'Left Shoulder','Torso','Left Arm'},{'Right Shoulder','Torso','Right Arm'},{'Left Hip','Torso','Left Leg'},{'Right Hip','Torso','Right Leg'}}
local r15j={{'Root','HumanoidRootPart','LowerTorso'},{'Waist','LowerTorso','UpperTorso'},{'Neck','UpperTorso','Head'},{'LeftShoulder','UpperTorso','LeftUpperArm'},{'LeftElbow','LeftUpperArm','LeftLowerArm'},{'LeftWrist','LeftLowerArm','LeftHand'},{'RightShoulder','UpperTorso','RightUpperArm'},{'RightElbow','RightUpperArm','RightLowerArm'},{'RightWrist','RightLowerArm','RightHand'},{'LeftHip','LowerTorso','LeftUpperLeg'},{'LeftKnee','LeftUpperLeg','LeftLowerLeg'},{'LeftAnkle','LeftLowerLeg','LeftFoot'},{'RightHip','LowerTorso','RightUpperLeg'},{'RightKnee','RightUpperLeg','RightLowerLeg'},{'RightAnkle','RightLowerLeg','RightFoot'}}
local function rig(sourceId,which)
 local m=rb.Instance.new('Model');m.Name=sourceId;m.Archivable=true
 local hum=rb.Instance.new('Humanoid');hum.Name='Humanoid';hum.RigType=if which=='R6' then rb.Enum.HumanoidRigType.R6 else rb.Enum.HumanoidRigType.R15;hum.Health=100;hum.AutoRotate=false;hum.WalkSpeed=0;hum.Parent=m
 local names=if which=='R6'then r6names else r15names;local b={}
 for _,k in ipairs(names)do local p=rb.Instance.new(if which=='R15'and k~='HumanoidRootPart'then 'MeshPart'else 'Part');p.Name=k;p.Size=rb.Vector3.new(1,1,1);p.Anchored=k=='HumanoidRootPart';p.Transparency=if p.Anchored then 1 else 0;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.Massless=true;p.Parent=m;b[k]=p end
 m.PrimaryPart=b.HumanoidRootPart
 for _,j in ipairs(if which=='R6'then r6j else r15j)do local x=rb.Instance.new('Motor6D');x.Name=j[1];x.Part0=b[j[2]];x.Part1=b[j[3]];x.Parent=b[j[2]]end
 return m
end
local function evidence(recipe,m,g)
 local e={Model=m,StableRosterKey=recipe.StableRosterKey,SourceId=recipe.SourceId,RigType=recipe.RigType,Generation=g or 1,RosterSHA256=D.RosterSHA256,CatalogReceiptSHA256=D.CatalogReceiptSHA256,TypedPacketSHA256=D.TypedPacketSHA256,RecipeSHA256=recipe.RecipeSHA256,CatalogRecheckSHA256=string.rep('a',64),ObservedNativeAppearanceSHA256=string.rep('b',64),NativeMotionFitSHA256=string.rep('c',64),ActualStudioNativeModelVerified=true,CreatedThroughOfficialNativeAvatarAPI=true,CurrentCatalogEligibilityVerified=true,ActualNativeWardrobeAndBodyVerified=true,ActualNativeAttachmentAndFitVerified=true,ActualWalkingAndIdleMotionVerified=true,MotionRigFamily=recipe.RigType,NoPurchaseOrPrivateAvatarCapture=true}
 if recipe.RigType=='R6' then e.ObservedApprovedWardrobeAssetIds=recipe.ExactRecipe.ApprovedNativeWardrobeAssetIds;e.NativeClassicBodyAndDefaultFaceVerified=true;e.NoLayeredOrUnexpectedAccessoriesVerified=true
 else e.ObservedOfficialFreeBundleId=recipe.ExactRecipe.OfficialFreeBundleId;e.ObservedOfficialFreeOutfitId=recipe.ExactRecipe.OfficialFreeOutfitId;e.SourceOfficialOutfitResponseSHA256=recipe.ExactRecipe.ExactOfficialBaseReceipt.OfficialOutfitResponseSHA256;e.ObservedApprovedOverrideAssetIds=recipe.ExactRecipe.ApprovedOverrideAssetIds;e.ExactOfficialBaseCoverageRevalidated=true end
 return e
end
local key='Visitor_01';local recipe=M.SourceRecipe(h,key,'R6');local m=rig(recipe.SourceId,'R6');local e=evidence(recipe,m)
local reader=function()return e end
local token,err=M.VerifyNativeCandidate(h,key,'R6',m,1,reader);ck(token~=nil,tostring(err));ck(token.NativeActivationAllowed==false)
-- All success candidates are explicitly synthetic detached fixture objects; they are never saved or published.
deny(M.VerifyNativeCandidate(h,key,'R6',m,1,nil));deny(M.VerifyNativeCandidate(h,key,'R6',m,1,function()return true end));deny(M.VerifyNativeCandidate(h,key,'R6',m,1,function()coroutine.yield()end))
for _,field in ipairs({'ActualStudioNativeModelVerified','CreatedThroughOfficialNativeAvatarAPI','CurrentCatalogEligibilityVerified','ActualNativeWardrobeAndBodyVerified','ActualNativeAttachmentAndFitVerified','ActualWalkingAndIdleMotionVerified','NativeClassicBodyAndDefaultFaceVerified','NoLayeredOrUnexpectedAccessoriesVerified'})do
 local oldv=e[field];e[field]=false;deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));e[field]=oldv
end
local prev=e.MotionRigFamily;e.MotionRigFamily='R15';deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));e.MotionRigFamily=prev
local prevIds=e.ObservedApprovedWardrobeAssetIds;e.ObservedApprovedWardrobeAssetIds={1,2};deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));e.ObservedApprovedWardrobeAssetIds=prevIds
m.Head.CanCollide=true;deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));m.Head.CanCollide=false
local ext=rb.Instance.new('Part');local weld=rb.Instance.new('WeldConstraint');weld.Part0=m.Head;weld.Part1=ext;weld.Parent=m.Head;deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));weld:Destroy();ext:Destroy()
local bogus=rb.Instance.new('Sound');bogus.Parent=m;deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));bogus:Destroy()
local holder=rb.Instance.new('Folder');m.Parent=holder;deny(M.VerifyNativeCandidate(h,key,'R6',m,1,reader));m.Parent=nil;holder:Destroy()
-- Actual TOCTOU reproducer: a trusted reader returning the same receipt table may mutate model at second read.
local calls=0
local late= function()calls+=1;if calls==2 then m.Head.CanTouch=true end;return e end
local lateToken,lateReason=M.VerifyNativeCandidate(h,key,'R6',m,1,late);m.Head.CanTouch=false
deny(lateToken,lateReason)
-- A mutable evidence table is not a stable generation proof.
calls=0;local oldhash=e.ObservedNativeAppearanceSHA256
local lateReceipt=function()calls+=1;if calls==2 then e.ObservedNativeAppearanceSHA256=string.rep('d',64)end;return e end
local er1,er2=M.VerifyNativeCandidate(h,key,'R6',m,1,lateReceipt);e.ObservedNativeAppearanceSHA256=oldhash;deny(er1,er2)
-- More rig fit and planner checks after stale receipt regression.
local r15=M.SourceRecipe(h,'Visitor_01','R15');local rm=rig(r15.SourceId,'R15');local re=evidence(r15,rm)
local rt,why2=M.VerifyNativeCandidate(h,'Visitor_01','R15',rm,1,function()return re end);ck(rt~=nil,tostring(why2))
local pending=M.SourceRecipe(h,'Visitor_02','R15');ck(not pending.CompleteKnownSourceCoverage)
local tried=0;local pt,pr=M.VerifyNativeCandidate(h,'Visitor_02','R15',rm,1,function()tried+=1;return re end);deny(pt,pr,'R15OfficialOutfitDetailCoveragePendingSourceRevision');ck(tried==0)
-- Create synthetic native-shaped inventory only to prove deterministic 36-entry planner/cap behavior.
local tokens={};local receiptBy={};local modelBy={}
for i=1,36 do local k=string.format('Visitor_%02d',i);local q=M.SourceRecipe(h,k,'R6');local model=rig(q.SourceId,'R6');local ev=evidence(q,model);receiptBy[k]=ev;modelBy[k]=model
 local t,r=M.VerifyNativeCandidate(h,k,'R6',model,1,function(id)return receiptBy[id]end);ck(t~=nil,tostring(r));tokens[i]=t
end
local function cohort(rosterSha,requestedRig,generation,requested)
 local out={};for _,t in ipairs(requested)do local e=if requestedRig=='R6' then receiptBy[t.StableRosterKey] else (if t.StableRosterKey=='Visitor_01'then re else nil);if e and e.Generation==generation then out[t.StableRosterKey]=e end end
 return table.freeze({RosterSHA256=rosterSha,RigType=requestedRig,Generation=generation,CurrentRigMotionVerified=true,ReceiptsByStableRosterKey=table.freeze(out)})
end
local seen={}
for i=1,36 do local p=M.PlanVisit(h,req(8,false,true,i,'R6',1,true),tokens,cohort);ck(p.NativeCandidatePlanOnly and p.ActualPlannedRigType=='R6'and #p.Items==8 and p.CurrentAdmittedAppearanceCount==36 and not p.NativeActivationAllowed);ck(p.Items[1].AppearanceId==string.format('Visitor_R6_%02d',i));seen[p.Items[1].AppearanceId]=true end
local seenCount=0;for _ in pairs(seen)do seenCount+=1 end;ck(seenCount==36)
local p1=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,cohort);local p2=M.PlanVisit(h,req(8,false,true,2,'R6',1,true),tokens,cohort)
local withoutCohort=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens);ck(withoutCohort.ExactLegacyFallback and withoutCohort.CurrentAdmittedAppearanceCount==0)
local unfrozen=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,function(a,b,c,d)local frozen=cohort(a,b,c,d);return table.clone(frozen)end);ck(unfrozen.ExactLegacyFallback)
local yielded=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,function()coroutine.yield()end);ck(yielded.ExactLegacyFallback)
local crossCalls=0;local unsafeCohort=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,function(...)crossCalls+=1;local snap=cohort(...);modelBy.Visitor_01.Head.CanTouch=true;return snap end);modelBy.Visitor_01.Head.CanTouch=false;ck(crossCalls==1 and unsafeCohort.CurrentAdmittedAppearanceCount==35 and unsafeCohort.Items[1].AppearanceId=='Visitor_R6_02')
local originalA=receiptBy.Visitor_01;local revokedCohort=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,function(...)receiptBy.Visitor_01=nil;return cohort(...)end);receiptBy.Visitor_01=originalA;ck(revokedCohort.CurrentAdmittedAppearanceCount==35 and revokedCohort.Items[1].AppearanceId=='Visitor_R6_02')
local mutableRequest=req(8,false,true,1,'R6',1,true);local mutableTokens=table.clone(tokens)
local originalSnapshot=M.PlanVisit(h,mutableRequest,mutableTokens,function(...)mutableRequest.Generation=2;mutableRequest.RequestedRigType='R15';mutableRequest.VisitOrdinal=36;mutableRequest.Mobile=true;table.clear(mutableTokens);return cohort(...)end)
ck(originalSnapshot.NativeCandidatePlanOnly and originalSnapshot.Generation==1 and originalSnapshot.VisitOrdinal==1 and originalSnapshot.ActualPlannedRigType=='R6'and #originalSnapshot.Items==8)

local oldIds={};for _,r in ipairs(p1.Items)do oldIds[#oldIds+1]=r.AppearanceId end
local delta=M.PlanPoolDelta(h,p2,oldIds);ck(#delta.ReleaseBeforeCreate==1 and #delta.Retain==7 and #delta.Create==1 and delta.FinalActiveCount==8)
local mutablePool=nil;local mutablePoolPlan=M.PlanVisit(h,req(8,false,true,2,'R6',1,true),tokens,function(...)if mutablePool then table.clear(mutablePool)end;return cohort(...)end);mutablePool=table.clone(oldIds);local invalidDelta,invalidReason=M.PlanPoolDelta(h,mutablePoolPlan,mutablePool);deny(invalidDelta,invalidReason,'PreviousPoolChangedDuringCohortRead')
local pm=M.PlanVisit(h,req(8,true,true,1,'R6',1,true),tokens,cohort);local md=M.PlanPoolDelta(h,pm,oldIds);ck(#pm.Items==6 and pm.VisibleCap==6 and #md.ReleaseBeforeCreate==2 and md.FinalActiveCount==6)
local fallback=M.PlanVisit(h,req(8,false,true,1,'R6',1,false),tokens);ck(fallback.ExactLegacyFallback and fallback.CurrentAdmittedAppearanceCount==0)
local stale=M.PlanVisit(h,req(8,false,true,1,'R6',2,true),tokens,cohort);ck(stale.ExactLegacyFallback and stale.CurrentAdmittedAppearanceCount==0)
receiptBy.Visitor_01=nil;local revoke=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,cohort);ck(revoke.CurrentAdmittedAppearanceCount==35 and revoke.Items[1].AppearanceId=='Visitor_R6_02')
local revokedDelta,revokedReason=M.PlanPoolDelta(h,p1,oldIds);deny(revokedDelta,revokedReason,'NativePlanAdmissionChanged')
modelBy.Visitor_02.Head.CanQuery=true;local unsafe=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),tokens,cohort);ck(unsafe.CurrentAdmittedAppearanceCount==34 and unsafe.Items[1].AppearanceId=='Visitor_R6_03');modelBy.Visitor_02.Head.CanQuery=false
local originalDigest=receiptBy.Visitor_03.NativeMotionFitSHA256;receiptBy.Visitor_03.NativeMotionFitSHA256=string.rep('d',64);local mutated=M.PlanVisit(h,req(8,false,true,3,'R6',1,true),tokens,cohort);ck(mutated.CurrentAdmittedAppearanceCount==34);receiptBy.Visitor_03.NativeMotionFitSHA256=originalDigest
local empty=M.PlanVisit(h,req(8,false,false,1,'R6',1,true),tokens,cohort);ck(#empty.Items==0 and empty.CurrentAdmittedAppearanceCount==0)
local partial=M.PlanVisit(h,req(8,false,true,1,'R6',1,true),{tokens[3]},cohort);ck(partial.ExactLegacyFallback and partial.ActualPlannedRigType=='R15'and #partial.Items==8)
local r15plan=M.PlanVisit(h,req(1,false,true,1,'R15',1,true),{rt},cohort);ck(r15plan.NativeCandidatePlanOnly and r15plan.Items[1].RigType=='R15' and r15plan.Items[1].AppearanceId=='Visitor_R15_01')
deny(M.PlanVisit(h,req(8,false,true,1,'R6',1,true),{tokens[3],tokens[3]}));deny(M.PlanPoolDelta(h,p1,{'Visitor_R6_01','Visitor_R6_01'}));deny(M.PlanPoolDelta(h,p1,{'untrusted'}));deny(M.PlanPoolDelta(h,{},{}))
print('PASS actual typed source/native-shaped synthetic fallback and admission',n,'checks; REAL NATIVE STUDIO/AVATARS NOT CREATED/VERIFIED, no activation')
fs.writeFile('ACTUAL_ROSTER_ADMISSION_SOURCE_TEST_PROOF.json',serde.encode('json',{SourceOnly=true,NativeStudioVerified=false,NativeActivationAllowed=false,ActualTypedSourceRecipes=36,ExactFreeCatalogAssetReceipts=36,CompleteKnownR15CoverageRows=6,ActualNativeModelsCreatedOrActivated=0,SyntheticDetachedFixtureRigObjectsOnly=true,OldLegacyCapParity=true,ActualNativeRegistryStillRequired=true,Checks=n},true))
