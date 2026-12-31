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
local themeSource=fs.readFile("src/menu/MenuTheme.luau")
local theme: any={}
local h=themeSource:find("function MenuTheme.resolveTitleHero(",1,true)
if h then
 local he=assert(themeSource:find("\nend",h,true))
 theme=luau.load("local MenuTheme={}\n"..themeSource:sub(h,he+3).."\nreturn MenuTheme")()
end
local function node(name,children,class)
 local o={Name=name,children=children or {},class=class or "Folder"}
 function o:FindFirstChild(k)return self.children[k]end
 function o:GetChildren()local list={};for _,v in pairs(self.children)do table.insert(list,v)end;return list end
 function o:IsA(c)return self.class==c or self.class=="MeshPart"and c=="BasePart"end
 return o
end
local pier=node("MenuPierModel",nil,"Model");local frame=node("MenuFrameModel",nil,"Model")
local guppy=node("MenuGuppyModel",nil,"Model");local aquarium=node("MenuAquariumModel",nil,"MeshPart")
local templates=node("Templates",{MenuGuppyModel=guppy,MenuAquariumModel=aquarium})
local v12=node("V12",{Templates=templates,Misplaced=node("Misplaced",{MenuGuppyModel=node("MenuGuppyModel",nil,"Model")})})
local rs=node("ReplicatedStorage",{MenuPierModel=pier,MenuFrameModel=frame,
 MenuGuppyModel=node("MenuGuppyModel",nil,"Model"),MenuAquariumModel=node("MenuAquariumModel",nil,"MeshPart"),
 MenuShipModel=node("obsoleteShip"),MenuHutModel=node("obsoleteHut"),MenuLighthouseModel=node("obsoleteLighthouse"),
 TempestTide=node("TempestTide",{V12=v12})})
local loader={collectContent=function(x,out,seen)table.insert(out,x)end}
local f=luau.load(string.sub(src,start,stop-1).."\n"..string.sub(src,a,c-1).."\nreturn MenuBootLoader",{environment={MenuBootLoader=loader,ReplicatedStorage=rs,Theme=theme}})
local actual=f();local models=actual.collectTemplateContent()
assert(#models==4 and models[1]==pier and models[2]==frame and models[3]==guppy and models[4]==aquarium,"exact four active title imports")
rs.children.TempestTide.children.V12.children.Templates.children.MenuGuppyModel=nil
assert(#actual.collectTemplateContent()==3,"missing new hero is not silently replaced by old ship")
templates.children.MenuGuppyModel=guppy
templates.children.duplicate=node("MenuGuppyModel",nil,"Model")
assert(#actual.collectTemplateContent()==3 and theme.resolveTitleHero(rs,"MenuGuppyModel")==nil,"ambiguous canonical sibling fails closed")
templates.children.duplicate=nil;templates.children.MenuGuppyModel=node("MenuGuppyModel",nil,"Script")
assert(#actual.collectTemplateContent()==3,"wrong class not substituted from root")
templates.children.MenuGuppyModel=guppy;v12.children.dupe=node("Templates")
assert(#actual.collectTemplateContent()==2,"ambiguous registry may not preload a hero")
v12.children.dupe=nil
local mode="SubmarineV12"
local withScope=luau.load(string.sub(src,start,stop-1).."\n"..string.sub(src,a,c-1).."\nreturn MenuBootLoader",{environment={MenuBootLoader=loader,ReplicatedStorage=rs,Theme=theme,Workspace={GetAttribute=function()return mode end}}})()
assert(#withScope.collectTemplateContent()==4,"explicit V1.2 excludes old ship and hut")
mode="Legacy"
local legacy=withScope.collectTemplateContent()
assert(#legacy==6 and legacy[5]==rs.children.MenuShipModel and legacy[6]==rs.children.MenuHutModel,"legacy title includes actual ship/hut assets")
local scene=fs.readFile("src/menu/MenuSceneBuilder.luau")
assert(scene:find("local template = MenuTheme.resolveTitleHero(ReplicatedStorage, cfg.ModelName)",1,true),"builder and preload share selection")
print("PASS actual V1.2 title preload includes nested Guppy+Aquarium, preserved frame/pier, no inactive legacy hero")
