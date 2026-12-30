--!nonstrict
-- Source-only native visitor roster admission and bounded appearance-plan seam.
-- This never constructs, downloads, clones, reparents, animates or activates a model.
-- Existing genuine R15 VisitorAvatarFactory/VisitorPresentation and stationary merchants stay unchanged.
local D=if script~=nil and script.Parent then require((script.Parent :: any).VisitorNativeRosterSourceData) else require('./VisitorNativeRosterSourceData')
local M={SourceOnly=true,NativeActivationAllowed=false}
local verified=setmetatable({},{__mode='k'});local admitted=setmetatable({},{__mode='k'});local plans=setmetatable({},{__mode='k'})
local rowByKey={};local fallbackSet={};local assetMap={}
for _,r in ipairs(D.Rows)do rowByKey[r.StableRosterKey]=r end
for _,n in ipairs(D.LegacyFallbackR15Names)do fallbackSet[n]=true end
for _,a in ipairs(D.AssetReceipts)do assetMap[a.AssetId]=a end
local colors={'HeadColor','TorsoColor','LeftArmColor','RightArmColor','LeftLegColor','RightLegColor'}
local MAXSAFE=9007199254740991
local function isint(n,lo,hi)return type(n)=='number' and n==n and n%1==0 and n>=lo and n<=hi end
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function hash(x)return type(x)=='string' and #x==64 and x:match('^[a-f0-9]+$')~=nil end
local function plain(x)return type(x)=='table' and getmetatable(x)==nil end
local function dense(x,lo,hi)
 if not plain(x) or #x<lo or #x>hi then return false end
 local n=0;for k in pairs(x)do if not isint(k,1,#x)then return false end;n+=1 end;return n==#x
end
local function equalsFlat(a,b)
 if not plain(a) or not plain(b)then return false end
 for k,v in pairs(a)do if b[k]~=v then return false end end
 for k,v in pairs(b)do if a[k]~=v then return false end end;return true
end
local function equalsIds(a,b)
 if not dense(a,0,36)or #a~=#b then return false end
 for i,v in ipairs(b)do if a[i]~=v then return false end end;return true
end
-- Trusted commissioning readers and JSON decoding are synchronous, local and read-only.
-- A yielding reader cannot leave a stale result pending across an admission decision.
local function read(fn,...)
 if type(fn)~='function'then return nil end
 local co=coroutine.create(fn);local ok,v=coroutine.resume(co,...)
 if not ok or coroutine.status(co)~='dead'then
  if coroutine.status(co)~='dead'then pcall(coroutine.close,co)end
  return nil
 end
 return v
end
local function unique(parent,name,class)
 local value=nil
 for _,x in ipairs(parent:GetChildren())do if x.Name==name then if value then return nil end;value=x end end
 return value and value.ClassName==class and value or nil
end
local function exactColor(c,rgb)
 return typeof(c)=='Color3' and math.abs(c.R-rgb[1]/255)<1e-6 and math.abs(c.G-rgb[2]/255)<1e-6 and math.abs(c.B-rgb[3]/255)<1e-6
end
local function scalar(folder,name,class,expected)
 local v=unique(folder,name,class);return v~=nil and v.Value==expected and #v:GetChildren()==0
end
local function packetFolders(root)
 if typeof(root)~='Instance' or root.ClassName~='Folder' or root.Name~='TidelightNativeVisitorDescriptions_TEST_ONLY' or #root:GetChildren()~=4 then return nil,nil,'WrongExactTypedSourceRoot' end
 if not scalar(root,'SourceOnly','BoolValue',true)or not scalar(root,'NativeActivationAllowed','BoolValue',false)then return nil,nil,'SourcePacketNotInert'end
 local r6=unique(root,'R6_ActualNativeDescriptionData_NotAvatarModels','Folder');local r15=unique(root,'R15_OfficialFreeBundleRecipeData_NotAvatarModels','Folder')
 if not r6 or not r15 or #r6:GetChildren()~=36 or #r15:GetChildren()~=36 then return nil,nil,'Exact36TypedRecipesRequired'end
 return r6,r15
end
local function provePacket(root,decodeJSON)
 local _,initialR15,initialWhy=packetFolders(root);if not initialR15 then return false,initialWhy end
 -- Complete all decoder callbacks first. No caller callbacks occur during
 -- final verification of all actual typed rows, so a late decoder cannot
 -- mutate a previously accepted native description or recipe undetected.
 local decoded={}
 for _,row in ipairs(D.Rows)do
  local q=unique(initialR15,row.R15SourceId,'Folder');if not q then return false,'InvalidR15OfficialRecipe:'..row.R15SourceId end
  local ov=unique(q,'NativeWardrobeOverridesJSON','StringValue')
  if not ov or #ov:GetChildren()~=0 or #ov.Value>2048 then return false,'R15OfficialRecipeOverrideMismatch:'..row.R15SourceId end
  local raw=ov.Value;local value=read(decodeJSON,raw)
  if not equalsFlat(value,row.R15.WardrobeOverrides)then return false,'R15OfficialRecipeOverrideMismatch:'..row.R15SourceId end
  decoded[row.R15SourceId]={Raw=raw,Value=value}
 end
 local r6,r15,why=packetFolders(root);if not r6 then return false,why end
 for _,row in ipairs(D.Rows)do
  local h=unique(r6,row.R6SourceId,'HumanoidDescription');if not h or #h:GetChildren()~=0 then return false,'InvalidNativeR6Description:'..row.R6SourceId end
  -- Read the actual typed native packet, not a JSON-only synthetic catalog.
  -- No instance is cloned or returned for creation. Later Studio commissioning
  -- must build an official fresh description from this canonical approved recipe,
  -- explicitly ignoring any hidden unreviewed properties or avatar settings.
  for k,v in pairs(row.R6.DescriptionFields)do if h[k]~=v then return false,'NativeR6DescriptionFieldMismatch:'..row.R6SourceId..':'..k end end
  for _,k in ipairs(colors)do if not exactColor(h[k],row.R6.BodyColorRGB)then return false,'NativeR6BodyColorMismatch:'..row.R6SourceId end end
  local q=unique(r15,row.R15SourceId,'Folder');if not q or #q:GetChildren()~=6 then return false,'InvalidR15OfficialRecipe:'..row.R15SourceId end
  local d=row.R15
  if not scalar(q,'OfficialFreeBundleId','IntValue',d.OfficialFreeBundleId)or not scalar(q,'OfficialFreeOutfitId','IntValue',d.OfficialFreeOutfitId)or not scalar(q,'RequestedNativeRigType','StringValue','R15')or not scalar(q,'FullOfficialOutfitCoverageVerified','BoolValue',d.CompleteKnownOfficialOutfitCoverage)or not scalar(q,'NativeStudioVerified','BoolValue',false)then return false,'R15OfficialRecipeFieldMismatch:'..row.R15SourceId end
  local ov=unique(q,'NativeWardrobeOverridesJSON','StringValue');local snapshot=decoded[row.R15SourceId]
  if not ov or #ov:GetChildren()~=0 or ov.Value~=snapshot.Raw or not equalsFlat(snapshot.Value,d.WardrobeOverrides)then return false,'R15OfficialRecipeOverrideMismatch:'..row.R15SourceId end
 end
 return true
end
function M.VerifyTypedSourcePacket(root,decodeJSON)
 local ok,v,why=pcall(provePacket,root,decodeJSON);if not ok then return nil,'TypedSourceReadFailed' end;if not v then return nil,why end
 local handle=table.freeze({SourceOnly=true,NativeActivationAllowed=false,RosterSHA256=D.RosterSHA256,CatalogReceiptSHA256=D.CatalogReceiptSHA256,BundleReceiptSHA256=D.BundleReceiptSHA256,TypedPacketSHA256=D.TypedPacketSHA256,R6RecipeCount=36,R15RecipeCount=36,CompleteKnownR15CoverageRows=6,NativeStudioVerified=false})
 verified[handle]=true;return handle
end
function M.SourceRecipe(handle,stableKey,rig)
 if not verified[handle]then return nil,'VerifiedTypedSourceRequired'end
 local p=rowByKey[stableKey];if not p or (rig~='R6'and rig~='R15')then return nil,'UnknownRosterRecipe'end
 local r=if rig=='R6' then p.R6 else p.R15
 return table.freeze({StableRosterKey=stableKey,SourceId=if rig=='R6'then p.R6SourceId else p.R15SourceId,RigType=rig,DisplayStyleName=p.DisplayStyleName,ExactRecipe=r,RecipeSHA256=r.ExactRecipeSHA256,HistoricalSourceCatalogVerified=true,CurrentCatalogRecheckRequired=true,CompleteKnownSourceCoverage=rig=='R6'or p.R15.CompleteKnownOfficialOutfitCoverage,FreshOfficialNativeModelAndRigMotionFitRequired=true,UseNativeAvatarSettings=false,SourceOnly=true,NativeActivationAllowed=false,NativeStudioVerified=false,NoPurchaseOrPrivatePlayerAvatarFetch=true})
end
function M.CatalogSourceReceipt(handle,id)
 if not verified[handle]then return nil end;return assetMap[id]
end
local r6Names={'HumanoidRootPart','Head','Torso','Left Arm','Right Arm','Left Leg','Right Leg'}
local r15Names={'HumanoidRootPart','Head','UpperTorso','LowerTorso','LeftUpperArm','LeftLowerArm','LeftHand','RightUpperArm','RightLowerArm','RightHand','LeftUpperLeg','LeftLowerLeg','LeftFoot','RightUpperLeg','RightLowerLeg','RightFoot'}
local r6Motors={RootJoint={'HumanoidRootPart','Torso'},Neck={'Torso','Head'},['Left Shoulder']={'Torso','Left Arm'},['Right Shoulder']={'Torso','Right Arm'},['Left Hip']={'Torso','Left Leg'},['Right Hip']={'Torso','Right Leg'}}
local allowed={Model=true,Folder=true,Humanoid=true,Animator=true,Part=true,MeshPart=true,Motor6D=true,AnimationConstraint=true,Weld=true,WeldConstraint=true,Attachment=true,Accessory=true,Accoutrement=true,SpecialMesh=true,CharacterMesh=true,BodyColors=true,Shirt=true,Pants=true,ShirtGraphic=true,Decal=true,Texture=true,SurfaceAppearance=true,NumberValue=true,StringValue=true,BoolValue=true,IntValue=true,WrapLayer=true,WrapTarget=true,FaceControls=true,Bone=true,HumanoidDescription=true}
local function validSize(v)return typeof(v)=='Vector3' and finite(v.X)and finite(v.Y)and finite(v.Z)and v.X>0 and v.Y>0 and v.Z>0 and math.max(v.X,v.Y,v.Z)<=12 end
local function nativeStructure(model,rig,sourceId)
 if typeof(model)~='Instance'or not model:IsA('Model')or model.Name~=sourceId or model.Archivable~=true or model.Parent~=nil then return false,'DetachedExactNativeCandidateRequired'end
 local names=if rig=='R6' then r6Names else r15Names;local expected={};for _,k in ipairs(names)do expected[k]=true end
 local body,bodyByObject,hum={},{},nil
 for _,x in ipairs(model:GetChildren())do
  if expected[x.Name]then if body[x.Name]or not x:IsA('BasePart')then return false,'DuplicateOrWrongBodyPart'end;body[x.Name]=x;bodyByObject[x]=x.Name
  elseif x:IsA('Humanoid')then if hum then return false,'DuplicateNativeHumanoid'end;hum=x
  elseif x:IsA('BasePart')then return false,'UnapprovedExtraRootPart'end
 end
 if not hum or hum.RigType~=(if rig=='R6' then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15) or not finite(hum.Health)or hum.Health<=0 or hum.AutoRotate or hum.WalkSpeed~=0 then return false,'WrongNativeRigOrUnsafeHumanoid'end
 for _,k in ipairs(names)do if not body[k]then return false,'MissingNativeBodyPart:'..k end end
 local root=body.HumanoidRootPart;if model.PrimaryPart~=root or root.Transparency<.99 then return false,'InvalidNativeRoot'end
 local descendants=model:GetDescendants();if #descendants>(if rig=='R6'then 192 else 384)then return false,'NativeRigComplexityExceeded'end
 local joints,accessories,parts,meshBody=0,0,0,0;local motorSeen={};local graph={};for _,k in ipairs(names)do graph[k]={}end
 for _,x in ipairs(descendants)do
  if not allowed[x.ClassName]or x.Archivable~=true then return false,'UnapprovedNativeDescendant:'..x.ClassName end
  if x:IsA('BasePart')then
   parts+=1
   if parts>(if rig=='R6'then 24 else 40)or not validSize(x.Size)or x.CanCollide or x.CanTouch or x.CanQuery or not x.Massless or x.Anchored~=(x==root)then return false,'UnsafeNativeCosmeticPart'end
   if not bodyByObject[x]then
    local parent=x:FindFirstAncestorWhichIsA('Accessory')
    if not parent or not parent:IsDescendantOf(model)then return false,'ExtraPartNotNativeAccessory'end
   elseif x~=root and (x:IsA('MeshPart') or x:FindFirstChildOfClass('SpecialMesh'))then meshBody+=1 end
  elseif x:IsA('Motor6D')or x.ClassName=='AnimationConstraint'then
   local a,b
   if x:IsA('Motor6D')then a=x.Part0;b=x.Part1 else
    if rig~='R15'then return false,'WrongMotionJointFamily'end
    local at0,at1=x.Attachment0,x.Attachment1;a=at0 and at0.Parent;b=at1 and at1.Parent
   end
   local na,nb=bodyByObject[a],bodyByObject[b]
   if not na or not nb or na==nb or graph[na][nb]then return false,'UntrustedNativeJointEndpoints'end
   if rig=='R6'then local p=r6Motors[x.Name];if not p or motorSeen[x.Name]or p[1]~=na or p[2]~=nb or x.Parent~=a then return false,'WrongR6MotorHierarchy'end;motorSeen[x.Name]=true end
   graph[na][nb]=true;graph[nb][na]=true;joints+=1
  elseif x:IsA('Weld')or x:IsA('WeldConstraint')then
   local a,b=x.Part0,x.Part1
   if not a or not b or not a:IsDescendantOf(model)or not b:IsDescendantOf(model)or (bodyByObject[a]and bodyByObject[b])then return false,'InvalidNativeAccessoryAttachment'end
  elseif x:IsA('Accessory')then accessories+=1;if accessories>8 then return false,'NativeAccessoryBudgetExceeded'end
  elseif x:IsA('HumanoidDescription')then if #x:GetChildren()~=0 then return false,'UnexpectedNativeDescriptionChildren'end end
 end
 if rig=='R6' then for k in pairs(r6Motors)do if not motorSeen[k]then return false,'MissingR6Motor:'..k end end
 elseif meshBody<12 or joints<13 then return false,'ExistingR15GenuineRigMinimumNotMet'end
 -- Require a complete connected native skeleton rather than unrelated joints.
 if joints~=#names-1 then return false,'IncompleteOrCyclicNativeSkeleton'end
 local seen={HumanoidRootPart=true};local queue={'HumanoidRootPart'};local k=1
 while k<=#queue do local n=queue[k];k+=1;for b in pairs(graph[n])do if not seen[b]then seen[b]=true;queue[#queue+1]=b end end end
 if #queue~=#names then return false,'DisconnectedNativeSkeleton'end
 return true
end
local function evidenceMatches(e,recipe,model,generation)
 if not plain(e) or e.Model~=model or e.StableRosterKey~=recipe.StableRosterKey or e.SourceId~=recipe.SourceId or e.RigType~=recipe.RigType or e.Generation~=generation or e.RosterSHA256~=D.RosterSHA256 or e.CatalogReceiptSHA256~=D.CatalogReceiptSHA256 or e.TypedPacketSHA256~=D.TypedPacketSHA256 or e.RecipeSHA256~=recipe.RecipeSHA256 or not hash(e.CatalogRecheckSHA256)or not hash(e.ObservedNativeAppearanceSHA256)or not hash(e.NativeMotionFitSHA256) then return false end
 if e.ActualStudioNativeModelVerified~=true or e.CreatedThroughOfficialNativeAvatarAPI~=true or e.CurrentCatalogEligibilityVerified~=true or e.ActualNativeWardrobeAndBodyVerified~=true or e.ActualNativeAttachmentAndFitVerified~=true or e.ActualWalkingAndIdleMotionVerified~=true or e.MotionRigFamily~=recipe.RigType or e.NoPurchaseOrPrivateAvatarCapture~=true then return false end
 if recipe.RigType=='R6' then return equalsIds(e.ObservedApprovedWardrobeAssetIds,recipe.ExactRecipe.ApprovedNativeWardrobeAssetIds) and e.NativeClassicBodyAndDefaultFaceVerified==true and e.NoLayeredOrUnexpectedAccessoriesVerified==true end
 return recipe.CompleteKnownSourceCoverage and e.ObservedOfficialFreeBundleId==recipe.ExactRecipe.OfficialFreeBundleId and e.ObservedOfficialFreeOutfitId==recipe.ExactRecipe.OfficialFreeOutfitId and e.SourceOfficialOutfitResponseSHA256==recipe.ExactRecipe.ExactOfficialBaseReceipt.OfficialOutfitResponseSHA256 and equalsIds(e.ObservedApprovedOverrideAssetIds,recipe.ExactRecipe.ApprovedOverrideAssetIds) and e.ExactOfficialBaseCoverageRevalidated==true
end
-- Snapshot independent observed evidence digests, not just a mutable table
-- identity. All other receipt fields are matched against canonical recipe,
-- exact model and generation by evidenceMatches on every admission/recheck.
local function evidenceSnapshot(e)
 return table.freeze({CatalogRecheckSHA256=e.CatalogRecheckSHA256,ObservedNativeAppearanceSHA256=e.ObservedNativeAppearanceSHA256,NativeMotionFitSHA256=e.NativeMotionFitSHA256})
end
local function sameObservedEvidence(e,s)
 return e.CatalogRecheckSHA256==s.CatalogRecheckSHA256 and e.ObservedNativeAppearanceSHA256==s.ObservedNativeAppearanceSHA256 and e.NativeMotionFitSHA256==s.NativeMotionFitSHA256
end
-- REQUIRE an independently measured, trusted native commissioning registry;
-- caller boolean/attributes on the model cannot prove it. Still returns only
-- a source candidate token and cannot activate, publish or clone any actor.
function M.VerifyNativeCandidate(handle,stableKey,rig,model,generation,readTrustedNativeEvidence)
 local recipe,why=M.SourceRecipe(handle,stableKey,rig);if not recipe then return nil,why end
 if not recipe.CompleteKnownSourceCoverage then return nil,'R15OfficialOutfitDetailCoveragePendingSourceRevision'end
 if not isint(generation,1,MAXSAFE)then return nil,'InvalidNativeCommissioningGeneration'end
 local e=read(readTrustedNativeEvidence,stableKey,rig,model,generation)
 if not evidenceMatches(e,recipe,model,generation)then return nil,'TrustedActualNativeAppearanceAndMotionReceiptRequired'end
 local snapshot=evidenceSnapshot(e)
 local ok,v,msg=pcall(nativeStructure,model,rig,recipe.SourceId);if not ok then return nil,'NativeStructureReadFailed'end;if not v then return nil,msg end
 local again=read(readTrustedNativeEvidence,stableKey,rig,model,generation)
 if again~=e or not evidenceMatches(again,recipe,model,generation)or not sameObservedEvidence(again,snapshot)then return nil,'NativeCommissioningChangedDuringRead'end
 -- The second registry read can change model properties even if it returns
 -- the same receipt. Recheck the actual detached structure after this final
 -- callback; there are no callbacks or yields before issuing the source token.
 local finalOk,finalValid,finalReason=pcall(nativeStructure,model,rig,recipe.SourceId)
 if not finalOk then return nil,'NativeStructureReadFailed'end;if not finalValid then return nil,finalReason end
 local token=table.freeze({StableRosterKey=stableKey,SourceId=recipe.SourceId,RigType=rig,Generation=generation,RosterSHA256=D.RosterSHA256,SourceOnly=true,NativeActivationAllowed=false})
 admitted[token]={Handle=handle,Receipt=e,EvidenceSnapshot=snapshot,Model=model,Recipe=recipe,Reader=readTrustedNativeEvidence};return token
end
local function cap(target,mobile,near)
 if not near then return 0 end
 local n=tonumber(target)or 0;if not finite(n)then return 0 end
 return math.clamp(math.floor(n),0,if mobile then 6 else 8)
end
-- Single trusted atomic cohort reader, registered by the future server-side
-- native commissioning registry, NOT a per-token callback or client DTO.
-- It must return a frozen, plain snapshot of the currently verified receipts
-- for the requested tokens and exact rig/generation, with actual motion
-- readiness. No asynchronous work or callbacks after that snapshot.
local function currentCohort(handle,rig,generation,tokens,readTrustedNativeCohort)
 local wanted={};local requested={}
 for _,t in ipairs(tokens)do
  local a=admitted[t]
  if a and a.Handle==handle and t.Generation==generation and t.RigType==rig and a.Model.Parent==nil then wanted[t.StableRosterKey]=t;requested[#requested+1]=t end
 end
 if #requested==0 then return {},0 end
 local snapshot=read(readTrustedNativeCohort,D.RosterSHA256,rig,generation,table.freeze(requested))
 if not plain(snapshot)or not table.isfrozen(snapshot)or snapshot.RosterSHA256~=D.RosterSHA256 or snapshot.RigType~=rig or snapshot.Generation~=generation or snapshot.CurrentRigMotionVerified~=true then return {},0 end
 local receipts=snapshot.ReceiptsByStableRosterKey
 if not plain(receipts)or not table.isfrozen(receipts)then return {},0 end
 local n=0;for k in pairs(receipts)do n+=1;if not wanted[k]or n>#requested then return {},0 end end
 -- All actual model and exact evidence checks happen AFTER the sole trusted
 -- callback. A later token cannot revoke a previously accepted token while
 -- this loop is running. Plain snapshot tables cannot execute metamethods.
 local valid={};local count=0
 for _,t in ipairs(requested)do
  local a=admitted[t];local e=receipts[t.StableRosterKey]
  if e==a.Receipt and evidenceMatches(e,a.Recipe,a.Model,generation)and sameObservedEvidence(e,a.EvidenceSnapshot)then
   local ok,v=pcall(nativeStructure,a.Model,rig,t.SourceId)
   if ok and v==true then valid[t.StableRosterKey]=t;count+=1 end
  end
 end
 return valid,count
end
-- Bounded current visit plan; only run on a trusted visit boundary or changed
-- commissioning revision, never per frame/per actor. A full native selection
-- occurs only if enough exact independently commissioned variants of THAT rig
-- exist (never silently animate R6 through the current R15 factory/controller).
-- Until actual commissioning, exact legacy R15 names remain the existing same
-- index order, no new template creation or changes to stationary merchants.
function M.PlanVisit(handle,request,tokens,readTrustedNativeCohort)
 if not verified[handle]or not plain(request)or (request.RequestedRigType~='R6'and request.RequestedRigType~='R15')or not isint(request.VisitOrdinal,1,MAXSAFE)or type(request.Mobile)~='boolean'or type(request.Near)~='boolean'or not isint(request.Generation,1,MAXSAFE)or not dense(tokens,0,36)then return nil,'MalformedVerifiedVisitRequest'end
 -- Copy request primitives and token references before invoking any trusted
 -- provider. The provider cannot alter visit ordinal, rig, generation or
 -- target by mutating caller-owned tables during its callback.
 local rig,ordinal,generation,mobile,near,target,motion=request.RequestedRigType,request.VisitOrdinal,request.Generation,request.Mobile,request.Near,request.Target,request.NativeMotionAdapterVerifiedForRequestedRig==true
 local wanted=cap(target,mobile,near);local limit=if mobile then 6 else 8
 local seen={};local tokenSnapshot={};for _,token in ipairs(tokens)do
  if not admitted[token]or seen[token.StableRosterKey]then return nil,'UnknownOrDuplicateNativeAdmission'end;seen[token.StableRosterKey]=true;tokenSnapshot[#tokenSnapshot+1]=token
 end
 local valid={};local count=0
 if wanted>0 and motion then valid,count=currentCohort(handle,rig,generation,table.freeze(tokenSnapshot),readTrustedNativeCohort)end
 local chosen={};local selected={};local useNative=wanted>0 and count>=wanted and motion
 if useNative then
  local available={};for _,r in ipairs(D.Rows)do if valid[r.StableRosterKey]then available[#available+1]=valid[r.StableRosterKey]end end
  local first=(ordinal-1)%#available
  for i=1,wanted do local t=available[((first+i-1)%#available)+1];selected[i]=t;chosen[i]=table.freeze({AppearanceId=t.SourceId,StableRosterKey=t.StableRosterKey,RigType=t.RigType,SourceOnly=true,NativeActivationAllowed=false})end
 else
  for i=1,wanted do chosen[i]=table.freeze({AppearanceId=D.LegacyFallbackR15Names[i],RigType='R15',ExistingLegacyFallback=true,SourceOnly=true,NativeActivationAllowed=false})end
 end
 local plan=table.freeze({SourceOnly=true,NativeActivationAllowed=false,RosterSHA256=D.RosterSHA256,RequestedRigType=rig,ActualPlannedRigType=if useNative then rig else 'R15',NativeCandidatePlanOnly=useNative,ExactLegacyFallback=not useNative,Reason=if wanted==0 then 'NoVisibleVisitorTarget' elseif useNative then 'IndependentlyVerifiedNativeCandidatePlanOnly' else 'NativeRosterOrMotionNotCommissionedForCurrentVisit',CurrentAdmittedAppearanceCount=count,VisibleCap=limit,VisitOrdinal=ordinal,Generation=generation,Items=table.freeze(chosen)})
 plans[plan]={Handle=handle,Selected=table.freeze(selected),Reader=readTrustedNativeCohort};return plan
end
function M.PlanPoolDelta(handle,plan,oldIds)
 local binding=plans[plan]
 if not verified[handle]or not binding or binding.Handle~=handle or not dense(oldIds,0,8)then return nil,'InvalidVerifiedPoolPlan'end
 local allowedIds={};for name in pairs(fallbackSet)do allowedIds[name]=true end
 for _,r in ipairs(D.Rows)do allowedIds[r.R6SourceId]=true;allowedIds[r.R15SourceId]=true end
 local old,desired,release,keep,create={},{},{},{},{};local oldSnapshot={}
 for _,id in ipairs(oldIds)do if type(id)~='string'or not allowedIds[id]or old[id]then return nil,'UnknownOrDuplicatePreviousAppearance'end;old[id]=true;oldSnapshot[#oldSnapshot+1]=id end
 if plan.NativeCandidatePlanOnly then
  -- Never use an old selected create list after a current cohort revocation.
  -- Caller must ask for a new visit plan if any selected candidate changed.
  local _,current=currentCohort(handle,plan.ActualPlannedRigType,plan.Generation,binding.Selected,binding.Reader)
  if current~=#plan.Items then return nil,'NativePlanAdmissionChanged'end
  if not equalsIds(oldIds,oldSnapshot)then return nil,'PreviousPoolChangedDuringCohortRead'end
 end
 for _,item in ipairs(plan.Items)do desired[item.AppearanceId]=true end
 for _,id in ipairs(oldSnapshot)do if not desired[id]then release[#release+1]=id end end
 for _,item in ipairs(plan.Items)do if old[item.AppearanceId]then keep[#keep+1]=item.AppearanceId else create[#create+1]=item end end
 return table.freeze({ReleaseBeforeCreate=table.freeze(release),Retain=table.freeze(keep),Create=table.freeze(create),FinalActiveCount=#keep+#create,Cap=plan.VisibleCap,SourceOnly=true,NativeActivationAllowed=false})
end
function M.BindNative()return nil,'NativeSourceOnlyUntilActualPrivateStudioRegistryAndRigSpecificMotionCommissioned'end
return table.freeze(M)
