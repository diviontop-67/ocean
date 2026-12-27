--!nonstrict
-- Optional private Studio Edit tool. Does NOT import, upload, assign an
-- asset ID, publish, invoke a game action or modify any historical template.
-- Requires an independently recorded actual native import receipt; source
-- attestation does not establish a native binary digest. Install only a
-- verified inert clone at the separate optional art name.
local V={}
local function unique(p,name)
 if not p then return nil end
 local found=nil
 for _,o in ipairs(p:GetChildren())do if o.Name==name then if found then return nil end;found=o end end
 return found
end
local function folder(p,n)local f=unique(p,n);return if f and f:IsA('Folder')then f else nil end
local function operatorContext()
 -- Even an authorized Studio Edit session must be an unsaved 0/0 private
 -- QA copy. Never inspect or stage imports in a linked historic/published place.
 if game.PlaceId~=0 or game.GameId~=0 then return nil,'PrivateUnpublishedQAOnly'end
 local run=game:GetService('RunService');local space=game:GetService('Workspace')
 if not run:IsStudio()or run:IsRunning()or space:GetAttribute('TT_SubmarineQA')~=true then return nil,'PrivateStudioEditOnly' end
 local rs=game:GetService('ReplicatedStorage')
 local shared=folder(rs,'SubmarineShared');local rig=unique(shared,'SubmarineModuleRig')
 local templates=folder(folder(folder(folder(rs,'TempestTide'),'V12'),'Templates'),'Modules')
 if not templates or not rig or not rig:IsA('ModuleScript')then return nil,'MissingExactQAPaths' end
 return {Rig=require(rig),Templates=templates}
end
function V.Verify(model,receipt,axis)
 local context,why=operatorContext();if not context then return false,why end
 return context.Rig.VerifyNativeCandidate(model,receipt and receipt.ItemId,receipt,axis)
end
function V.InstallClone(model,receipt,axis,confirmation)
 local context,why=operatorContext();if not context then return false,why end
 if confirmation~='INSTALL VERIFIED STYLIZED MODULE PREVIEW' then return false,'ExplicitLocalConfirmationRequired'end
 local valid,report=context.Rig.VerifyNativeCandidate(model,receipt and receipt.ItemId,receipt,axis)
 if not valid then return false,report end
 -- Never replace existing candidate names, including ambiguous duplicates.
 for _,o in ipairs(context.Templates:GetChildren())do if o.Name==report.TemplateName then return false,'OptionalCandidateNameAlreadyExists'end end
 local copy=model:Clone();if not copy then return false,'SourceNotCloneable'end
 copy.Name=report.TemplateName;copy:SetAttribute('TT_SubAxis',axis)
 copy:SetAttribute('TT_ModuleArtVariant',report.Variant);copy:SetAttribute('TT_ModuleArtAssetSHA256',report.AssetSHA256);copy:SetAttribute('TT_ModuleArtRigSHA256',report.RigSHA256)
 copy:SetAttribute('TT_ModuleArtSourceImportRecord',receipt.SourceImportRecord);copy:SetAttribute('TT_ModuleArtImportVerified',true)
 for _,o in ipairs(copy:GetDescendants())do if o:IsA('MeshPart')then o:SetAttribute('TT_ModuleArtNativeMeshId',receipt.MeshIds[o.Name])end end
 local ok,reason=context.Rig.ValidateTemplate(copy,receipt.ItemId)
 if not ok then copy:Destroy();return false,reason end
 copy.Parent=context.Templates
 return true,copy
end
return V
