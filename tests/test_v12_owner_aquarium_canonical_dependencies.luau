--!nonstrict
-- Native-shaped dependency inspection using the sole actual existing
-- Catalog/Profile modules. No fake authority or arbitrary module names.
local fs=require("@lune/fs")
local C=require("../src/aquarium/AquariumCatalog")
local P=require("../src/aquarium/AquariumProfile")
local headless=require("../src/aquarium/OwnerAquariumCanonicalDependencies")
local n=0;local function ck(v,m)n+=1;assert(v,m or ("check "..n))end;local function eq(a,b)ck(a==b,tostring(a).." != "..tostring(b))end
eq(headless.Catalog,C);eq(headless.Profile,P);ck(table.isfrozen(headless))
local text=fs.readFile("src/aquarium/OwnerAquariumCanonicalDependencies.luau")
local function instance(name,class,parent)
 local i={Name=name,ClassName=class,Parent=parent,Children={}}
 function i:IsA(c)return self.ClassName==c end
 function i:GetChildren()local result={};for _,child in pairs(self.Children)do result[#result+1]=child end;return result end
 if parent then parent.Children[name]=i end
 return i
end
local function scene()
 local replicated=instance("ReplicatedStorage","ReplicatedStorage",nil)
 local folder=instance("AquariumShared","Folder",replicated)
 local catalog=instance("AquariumCatalog","ModuleScript",folder)
 local profile=instance("AquariumProfile","ModuleScript",folder)
 return replicated,folder,catalog,profile
end
local function loadNative(edit)
 local replicated,folder,catalog,profile=scene()
 local values={[catalog]=C,[profile]=P};if edit then edit(replicated,folder,catalog,profile,values)end
 local seen={}
 local run=assert(loadstring(text));local env:{[string]:any}={script={Parent={}},game={GetService=function(_,name)eq(name,"ReplicatedStorage");return replicated end},require=function(obj)
  ck(obj==catalog or obj==profile,"only exact canonical ModuleScript identities selected")
  seen[#seen+1]=obj;return values[obj]
 end}
 local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(run,dynamicEnvironment)
 local ok,value=pcall(run);return ok,value,seen
end
local ok,out,seen=loadNative();ck(ok,tostring(out));eq(out.Catalog,C);eq(out.Profile,P);eq(#seen,2)
local function denied(edit,reason)
 local pass,out=loadNative(edit);eq(pass,false);ck(tostring(out):find(reason,1,true)~=nil,tostring(out))
end
denied(function(r,f)f.ClassName="Model"end,"MissingExactAquariumSharedFolder")
denied(function(r,f,c,p)c.ClassName="Folder"end,"MissingExactCanonicalAquariumModule:AquariumCatalog")
denied(function(r,f,c,p)f.Children.AquariumProfile=nil end,"MissingExactCanonicalAquariumModule:AquariumProfile")
denied(function(r,f,c,p,values)values[c]={SchemaVersion=99}end,"UnexpectedCanonicalAquariumSchema")
denied(function(r,f,c,p,values)values[p]={Validate=function()return true end}end,"InvalidCanonicalAquariumProfileReader")
denied(function(r,f,c,p,values)c.Parent=nil end,"MissingExactCanonicalAquariumModule:AquariumCatalog")
denied(function(r,f,c,p)c.Name="UnrelatedCatalog"end,"MissingExactCanonicalAquariumModule:AquariumCatalog")
denied(function(r,f,c,p,values)local invalid={};for k,v in pairs(C)do invalid[k]=v end;invalid.Tanks={};values[c]=invalid end,"UnexpectedCanonicalTankIdentityCount")
denied(function(r,f,c,p,values)local invalid={};for k,v in pairs(C)do invalid[k]=v end;invalid.DecorationSockets={};values[c]=invalid end,"UnexpectedCanonicalDecorationSocketCount")
denied(function(r,f,c,p,values)local invalid={};for k,v in pairs(C)do invalid[k]=v end;invalid.Occupancy={};values[c]=invalid end,"MissingCanonicalOccupancyReader")
denied(function(r,f,c,p)r.Children.HiddenDuplicate={Name="AquariumShared",ClassName="Folder",Parent=r}end,"AmbiguousCanonicalAquariumChild:AquariumShared")
denied(function(r,f,c,p)f.Children.HiddenDuplicate={Name="AquariumCatalog",ClassName="ModuleScript",Parent=f}end,"AmbiguousCanonicalAquariumChild:AquariumCatalog")
denied(function(r,f,c,p)f.Children.HiddenDuplicate={Name="AquariumProfile",ClassName="Folder",Parent=f}end,"AmbiguousCanonicalAquariumChild:AquariumProfile")
print("Shared canonical owner dependency boundary "..n.." assertions; actual existing module identity, fail-closed native-shaped loader, no mutation.")
