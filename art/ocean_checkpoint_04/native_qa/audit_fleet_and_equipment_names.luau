-- Read-only source compatibility comparison. No gameplay/source writes.
local fs=require("@lune/fs");local serde=require("@lune/serde")
local old=require("../../ocean_v12_ambient_integrated/src/submarine/SubmarineRigManifest")
local index=require("./submarine/SubmarineImportIndex")
local oldGear=require("../../ocean_v12_ambient_integrated/src/submarine/SubmarineModuleRigManifest")
local newGear=require("../submarine_equipment_stylized/delivery/SubmarineModuleRigManifest_CANDIDATE_REVIEW_ONLY")
local function compare(oldNames,newNames)
 local onlyOld,onlyNew,oldCount,newCount={}, {},0,0
 for k in pairs(oldNames)do oldCount+=1;if not newNames[k]then table.insert(onlyOld,k)end end
 for k in pairs(newNames)do newCount+=1;if not oldNames[k]then table.insert(onlyNew,k)end end
 table.sort(onlyOld);table.sort(onlyNew)
 return {LegacyCount=oldCount,NewCount=newCount,MissingLegacyLeaves=#onlyOld,NewOnlyLeaves=#onlyNew,MissingNames=onlyOld,NewOnlyNames=onlyNew,DirectlyCompatibleByNames=#onlyOld==0 and #onlyNew==0}
end
local result={Fleet={},Equipment={}}
for key,row in pairs(index.Items)do
 local names={};for _,name in ipairs(row.MeshNames)do names[name]=true end
 result.Fleet[key]=compare(old[row.FrameId].Meshes,names)
end
for k,row in pairs(newGear)do result.Equipment[k]=compare(oldGear[k].Meshes,row.Meshes)end
fs.writeFile("fleet_equipment_legacy_name_audit.json",serde.encode("json",result,true))
for k,row in pairs(result.Fleet)do print(k,row.LegacyCount,row.NewCount,row.MissingLegacyLeaves,row.NewOnlyLeaves,row.DirectlyCompatibleByNames)end
for k,row in pairs(result.Equipment)do print(k,row.LegacyCount,row.NewCount,row.MissingLegacyLeaves,row.NewOnlyLeaves,row.DirectlyCompatibleByNames)end
