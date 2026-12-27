local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local serde=require("@lune/serde")
local manifest=serde.decode("json",fs.readFile("local_studio_tool_package_manifest.json"))
local objects=rb.deserializeModel(fs.readFile(manifest.File))
assert(#objects==1 and objects[1]:IsA("Folder") and objects[1].Name=="TempestTideSubmarineImportTool")
local folder=objects[1];local seen={}
for _,row in ipairs(manifest.ModuleSources)do
 local m=folder:FindFirstChild(row.Name);assert(m and m:IsA("ModuleScript") and not seen[row.Name]);seen[row.Name]=true
 assert(m.Source==fs.readFile(row.Name..".luau"),row.Name.." exact readback")
end
assert(#folder:GetDescendants()==10 and #folder:GetChildren()==10)
for _,m in ipairs(folder:GetDescendants())do assert(m:IsA("ModuleScript") and #m:GetChildren()==0)end
print("Actual local RBXMX Lune reimport exact 10 inert ModuleScript source readbacks; no live Studio")
