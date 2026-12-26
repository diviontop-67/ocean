-- Exact title loader functions evaluated using native-shaped template objects.
-- Tests only the actual dependency lookup, not a claim of Studio title rendering.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local src=fs.readFile("src/menu/MenuBootLoader.luau")
local start=assert(string.find(src,"MenuBootLoader.TemplateNames = {",1,true))
local stop=assert(string.find(src,"local BlueStatusLines",start,true))
local a=assert(string.find(src,"local function appendTemplateContent(",1,true))
local b=assert(string.find(src,"function MenuBootLoader.collectTemplateContent(",a,true))
local c=assert(string.find(src,"-- Collects Lighting/Sky content",b,true))
local function node(name,children)
 local o={Name=name,children=children or {}}
 function o:FindFirstChild(k)return self.children[k]end
 return o
end
local pier=node("MenuPierModel");local frame=node("MenuFrameModel")
local guppy=node("MenuGuppyModel");local aquarium=node("MenuAquariumModel")
local rs=node("ReplicatedStorage",{MenuPierModel=pier,MenuFrameModel=frame,
 MenuShipModel=node("obsoleteShip"),MenuHutModel=node("obsoleteHut"),MenuLighthouseModel=node("obsoleteLighthouse"),
 TempestTide=node("TempestTide",{V12=node("V12",{Templates=node("Templates",{MenuGuppyModel=guppy,MenuAquariumModel=aquarium})})})})
local loader={collectContent=function(x,out,seen)table.insert(out,x)end}
local f=luau.load(string.sub(src,start,stop-1).."\n"..string.sub(src,a,c-1).."\nreturn MenuBootLoader",{environment={MenuBootLoader=loader,ReplicatedStorage=rs}})
local actual=f();local models=actual.collectTemplateContent()
assert(#models==4 and models[1]==pier and models[2]==frame and models[3]==guppy and models[4]==aquarium,"exact four active title imports")
rs.children.TempestTide.children.V12.children.Templates.children.MenuGuppyModel=nil
assert(#actual.collectTemplateContent()==3,"missing new hero is not silently replaced by old ship")
print("PASS actual V1.2 title preload includes nested Guppy+Aquarium, preserved frame/pier, no inactive legacy hero")
