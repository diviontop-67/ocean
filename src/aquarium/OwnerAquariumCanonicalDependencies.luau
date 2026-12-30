--!strict
-- A single typed server boundary for the existing authoritative shared
-- aquarium data modules. Resolve the actual native ModuleScript instances
-- by exact names/classes, then validate their shape. No boot or mutation.
export type TankDefinition={RoomId:string,Name:string?,DisplayName:string?}
export type DecorDefinition={Name:string}
export type SpeciesDefinition={Rarity:string}
export type OccupancyPlan={Ids:{string},FishCount:number}
export type CanonicalCatalog={
 SchemaVersion:number,ConstructionSchemaVersion:number,
 Tanks:{[string]:TankDefinition},Species:{[string]:SpeciesDefinition},
 Decorations:{[string]:DecorDefinition},DecorationSockets:{[string]:string},
 Occupancy:{Plan:(string,any,{[string]:any},any)->(OccupancyPlan?,string?)},
}
export type CanonicalProfileReader={
 Validate:(any,number,any?)->(boolean,string?),Id:(any)->boolean,
}
local nativeRequire:(ModuleScript)->unknown=require
local offlineRequire:any=require -- local Lune source harness only
local function countMap(t:{[string]:unknown}):number
 local n=0
 for _ in pairs(t)do n+=1 end
 return n
end
local function uniqueNamedChild(parent:Instance,name:string):Instance?
 local match:Instance?=nil
 for _,child in parent:GetChildren()do
  if child.Name==name then
   assert(match==nil,"AmbiguousCanonicalAquariumChild:"..name)
   match=child
  end
 end
 return match
end
local function moduleAt(folder:Instance,name:string):ModuleScript
 local child=uniqueNamedChild(folder,name)
 assert(child and child:IsA("ModuleScript") and child.Parent==folder and child.Name==name,"MissingExactCanonicalAquariumModule:"..name)
 return child
end
local function catalogShape(value:unknown):CanonicalCatalog
 assert(type(value)=="table","InvalidCanonicalAquariumCatalog")
 local v=value::{[string]:unknown}
 assert(v.SchemaVersion==3 and v.ConstructionSchemaVersion==4,"UnexpectedCanonicalAquariumSchema")
 assert(type(v.Tanks)=="table" and countMap(v.Tanks::{[string]:unknown})==10,"UnexpectedCanonicalTankIdentityCount")
 assert(type(v.DecorationSockets)=="table" and countMap(v.DecorationSockets::{[string]:unknown})==24,"UnexpectedCanonicalDecorationSocketCount")
 assert(type(v.Species)=="table" and type(v.Decorations)=="table" and type(v.Occupancy)=="table","InvalidCanonicalAquariumCatalog")
 local o=v.Occupancy::{[string]:unknown}
 assert(type(o.Plan)=="function","MissingCanonicalOccupancyReader")
 return value::CanonicalCatalog
end
local function profileShape(value:unknown):CanonicalProfileReader
 assert(type(value)=="table","InvalidCanonicalAquariumProfileReader")
 local v=value::{[string]:unknown}
 assert(type(v.Validate)=="function" and type(v.Id)=="function","InvalidCanonicalAquariumProfileReader")
 return value::CanonicalProfileReader
end
local catalogValue:unknown
local profileValue:unknown
if script and script.Parent then
 local replicated=game:GetService("ReplicatedStorage")
 local shared=uniqueNamedChild(replicated,"AquariumShared")
 assert(shared and shared:IsA("Folder") and shared.Name=="AquariumShared" and shared.Parent==replicated,"MissingExactAquariumSharedFolder")
 catalogValue=nativeRequire(moduleAt(shared,"AquariumCatalog"))
 profileValue=nativeRequire(moduleAt(shared,"AquariumProfile"))
else
 catalogValue=offlineRequire("./AquariumCatalog")
 profileValue=offlineRequire("./AquariumProfile")
end
return table.freeze({Catalog=catalogShape(catalogValue),Profile=profileShape(profileValue)})
