-- Real boot entry options + actual loader collectors, with counted native-shaped
-- instances. Verify stable ordering, identity dedup and no redundant traversal.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local function clip(src,a,b)
 local p=assert(src:find(a,1,true));return src:sub(p,assert(src:find(b,p+#a,true))-1)
end
local source=fs.readFile("src/menu/MenuBootLoader.luau")
local themeSource=fs.readFile("src/menu/MenuTheme.luau")
local theme=luau.load("local MenuTheme={}\n"..clip(themeSource,"function MenuTheme.resolveTitleHero(","-- Palette").."\nreturn MenuTheme")()
local names=clip(source,"MenuBootLoader.TemplateNames = {","local BlueStatusLines")
local funcs=clip(source,"local CONTENT_CLASSES:","local function create(")..clip(source,"function MenuBootLoader.buildPreloadList(","-- BootScreen construction")
local visits,fullNames=0,0
local function node(n,cl,parent)
 local x={Name=n,ClassName=cl,children={},map={},path=if parent then parent.path.."."..n else n}
 if parent then table.insert(parent.children,x);parent.map[n]=x end
 function x:GetChildren()visits+=1;return self.children end
 function x:GetFullName()fullNames+=1;return self.path end
 function x:FindFirstChild(k)return self.map[k]end
 function x:IsA(k)return self.ClassName==k end
 return x
end
local rs=node("ReplicatedStorage","ReplicatedStorage")
local templates=node("Templates","Folder",node("V12","Folder",node("TempestTide","Folder",rs)))
local ordered={}
for i,n in ipairs({"MenuPierModel","MenuFrameModel","MenuGuppyModel","MenuAquariumModel"})do
 local model=node(n,"Model",if i<=2 then rs else templates)
 for j=1,64 do local mesh=node("Mesh"..j,"MeshPart",model);table.insert(ordered,mesh);table.insert(ordered,node("Color","SurfaceAppearance",mesh))end
end
local lighting=node("Lighting","Lighting");table.insert(ordered,node("Dusk","Sky",lighting))
local function nativeType(v)return if type(v)=="table" and v.ClassName then "Instance"else typeof(v)end
local wsAttrs:any={TT_GameplayExperience="SubmarineV12"};local playerAttrs:any={}
local ws={GetAttribute=function(_,k)return wsAttrs[k]end}
local player={GetAttribute=function(_,k)return playerAttrs[k]end,GetJoinData=function()return {TeleportData={mode="Solo"}}end}
local loader=luau.load("local MenuBootLoader={}\n"..names..funcs.."\nreturn MenuBootLoader",{environment={
 ReplicatedStorage=rs,Lighting=lighting,Theme=theme,typeof=nativeType,Workspace=ws,
}})()
local checks=0
local function check(v,msg)checks+=1;assert(v,msg)end
local actual,opts
local assets={z="rbxassetid://2",a="rbxassetid://1"}
loader.start=function(o)opts=o;actual=loader.buildPreloadList(o.assets,o)end
loader.detectArrivalMode=function()return "Game"end -- deliberately untrusted compatibility fallback in V1.2
local menu={WaitForChild=function(_,name)return name end}
local services={Players={LocalPlayer=player},ReplicatedFirst={WaitForChild=function()return menu end},Workspace=ws}
local exec=luau.load(fs.readFile("src/boot/MenuBoot.client.luau"),{environment={
 game={GetService=function(_,k)return services[k]end},
 require=function(key)return if key=="MenuBootLoader"then loader else {menu=assets}end,
}});exec()
local bootVisits,bootNames=visits,fullNames
check(#actual==#ordered+2,"every intended preload")
check(actual[1]==assets.a and actual[2]==assets.z,"stable sorted image prefix")
for i,obj in ipairs(ordered)do check(actual[i+2]==obj,"same ordered template and Lighting content")end
check(opts.variant=="blue"and opts.arrivalMode==nil and opts.routeText==nil,"title has blue variant without forged arrival")
check(opts.maxWait==150 and opts.preloadTimeout==90 and opts.minDisplayTime==1 and opts.overlayBranding==false,"original loading timing/brand")
-- Names are not identities: two sibling meshes can have different content.
local a=node("Twin","MeshPart",templates.map.MenuGuppyModel)
local b=node("Twin","MeshPart",templates.map.MenuGuppyModel)
local c=node("Color","SurfaceAppearance",a);local d=node("Color","SurfaceAppearance",b)
local uri="rbxassetid://12"
local gathered=loader.buildPreloadList({one=12,two=uri},{templates=true,lighting=true,preloadList={a,a,uri},contentRoots={templates.map.MenuGuppyModel,a}})
local seen={}
for _,v in ipairs(gathered)do seen[v]=(seen[v]or 0)+1 end
print("BOOT OPS",#actual,bootVisits,bootNames,"duplicate-name mesh coverage",tostring(seen[a]),tostring(seen[b]))
check(seen[a]==1 and seen[b]==1 and seen[c]==1 and seen[d]==1,"retain exact distinct sibling Instances once")
check(seen[uri]==1,"same content URI still deduplicated after numeric normalization")
check(gathered[1]==uri and gathered[2]==a,"explicit preloads retain original order")
local reused=loader.collectTemplateContent({a});loader.collectLightingContent(reused);loader.collectTemplateContent(reused);loader.collectContent(a,reused)
local reuseCounts={};for _,v in ipairs(reused)do reuseCounts[v]=(reuseCounts[v]or 0)+1 end
check(reuseCounts[a]==1 and reuseCounts[b]==1 and reuseCounts[c]==1 and reuseCounts[d]==1,"direct collectors also dedupe caller list by identity")
check(bootVisits==526 and bootNames==0,"one traversal of title hierarchy, zero path strings")
local titleVisits=visits
playerAttrs.VoyageMode="Game";exec()
check(opts.variant=="blue"and opts.arrivalMode=="Game"and opts.routeText=="PREPARING THE VOYAGE","confirmed original arrival variant")
check(#actual==0 and visits==titleVisits and opts.templates==false and opts.lighting==false,"confirmed gameplay skips all title collection")
check(opts.maxWait==150 and opts.preloadTimeout==90 and opts.minDisplayTime==1 and opts.overlayBranding==false,"original gameplay timing/brand")
playerAttrs.VoyageMode=nil;wsAttrs.VoyageRuntimeMode="Game";playerAttrs.VoyageError="Rejected";exec()
check(opts.arrivalMode==nil and opts.routeText==nil and opts.templates==true and opts.lighting==true,"rejected player plus unrelated server role cannot promote")
playerAttrs.VoyageError=nil;playerAttrs.VoyageMode="Lobby";exec()
check(opts.arrivalMode=="Lobby"and opts.routeText=="ENTERING THE CREW LOBBY"and opts.templates==true and opts.lighting==true,"confirmed lobby retains title collection")
print("PASS boot perf + preload continuity",checks,"assertions")
