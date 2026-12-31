--!nonstrict
-- New v1.2-only shared home island and connected underwater habitat.
-- This module is invoked by the central overhaul bootstrap (no automatic script).
-- Runtime imports are optional, exact named templates; until imported the native
-- stylized geometry is an honest working fallback, not a claimed model asset.
local Config=require(script.Parent.WorldConfig)

local Builder={}
local live=setmetatable({}, {__mode="k"})
local Palette={
	Pearl=Color3.fromRGB(243,248,230), Cream=Color3.fromRGB(255,233,186),
	Sand=Color3.fromRGB(224,184,118), SandLight=Color3.fromRGB(249,217,149),
	Navy=Color3.fromRGB(17,59,83), DeepTeal=Color3.fromRGB(7,88,107),Teal=Color3.fromRGB(17,154,165),
	Aqua=Color3.fromRGB(72,213,210),Mint=Color3.fromRGB(169,234,200),Moss=Color3.fromRGB(73,126,92),
	Grass=Color3.fromRGB(130,190,120),GrassDark=Color3.fromRGB(89,154,99),Coral=Color3.fromRGB(242,129,88),
	Golden=Color3.fromRGB(249,197,83),Violet=Color3.fromRGB(115,106,179),Blue=Color3.fromRGB(57,120,180),
	Rock=Color3.fromRGB(120,142,130),RockDark=Color3.fromRGB(78,113,107),Stone=Color3.fromRGB(188,210,198),
	Timber=Color3.fromRGB(185,136,93),WarmLight=Color3.fromRGB(255,208,113),CyanLight=Color3.fromRGB(108,245,225),
	Glass=Color3.fromRGB(161,232,230),Water=Color3.fromRGB(130,221,216),-- Bed-only neutral colors; keep vegetation/coral palette and water separate.
 SeabedShelf=Color3.fromRGB(196,186,162),SeabedRootmaze=Color3.fromRGB(173,166,149),
 SeabedDeep=Color3.fromRGB(100,113,124),SeabedSalt=Color3.fromRGB(210,199,179),
 PinkCoral=Color3.fromRGB(245,161,166),
	PurpleCoral=Color3.fromRGB(166,151,222),White=Color3.new(1,1,1)
}
local function rgb(key) return Palette[key] or Palette.Teal end
local function v(x,y,z) return Vector3.new(x,y,z) end

local function folder(parent,name)
	local f=Instance.new("Folder");f.Name=name;f.Parent=parent;return f
end
local function model(parent,name,atomic)
	local m=Instance.new("Model");m.Name=name
	if atomic then pcall(function() m.ModelStreamingMode=Enum.ModelStreamingMode.Atomic end) end
	m.Parent=parent;return m
end
local function shape(parent,name,cf,size,key,opts)
	opts=opts or {};local p=Instance.new(opts.ClassName or "Part")
	p.Name=name;p.Size=size;p.CFrame=cf;p.Anchored=true;p.Color=rgb(key);p.Material=opts.Material or Enum.Material.SmoothPlastic
	p.CastShadow=opts.Shadow~=false;p.Transparency=opts.Transparency or 0;p.CanCollide=opts.Collide==true;p.CanTouch=false;p.CanQuery=opts.Query==true or p.CanCollide
	if p:IsA("Part") and opts.Shape then p.Shape=opts.Shape end
	p.TopSurface=Enum.SurfaceType.Smooth;p.BottomSurface=Enum.SurfaceType.Smooth
	p.Parent=parent;return p
end
local function block(parent,name,base,x,y,z,sx,sy,sz,key,opts)
	return shape(parent,name,base*CFrame.new(x,y,z),v(sx,sy,sz),key,opts)
end
local function proxy(parent,name,cf,size)
	local p=shape(parent,name,cf,size,"Navy",{Transparency=1,Collide=true,Query=true,Shadow=false})
	p:SetAttribute("TT_WorldCollisionProxy",true);return p
end
local function marker(parent,name,cf,attrs)
	local p=shape(parent,name,cf,v(.5,.5,.5),"Aqua",{Transparency=1,Shadow=false})
	for k,x in pairs(attrs or {}) do p:SetAttribute(k,x) end
	p:SetAttribute("TT_WorldMarker",true)
	return p
end
local function label(part,text,face,scale)
	local gui=Instance.new("SurfaceGui");gui.Name="TT_Sign";gui.Face=face or Enum.NormalId.Front;gui.LightInfluence=.2
	gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud;gui.PixelsPerStud=scale or 30;gui.MaxDistance=125
	local t=Instance.new("TextLabel");t.Name="Text";t.BackgroundTransparency=1;t.Size=UDim2.fromScale(.95,.84)
	t.Position=UDim2.fromScale(.025,.08);t.Text=tostring(text);t.TextScaled=true;t.Font=Enum.Font.GothamBold;t.TextColor3=Palette.Pearl;t.TextWrapped=true
	t.Parent=gui;gui.Parent=part;return t
end
local function sign(parent,name,cf,size,text,accent)
	local backing=shape(parent,name,cf,size,accent or "DeepTeal",{Shadow=true})
	label(backing,text);return backing
end
local function findRegistry(options)
	if options and options.templates then return options.templates end
	local rs=game:GetService("ReplicatedStorage")
	local tt=rs:FindFirstChild("TempestTide")
	local v12=tt and tt:FindFirstChild("V12")
	local templates=v12 and v12:FindFirstChild("Templates")
	return templates and templates:FindFirstChild("World") or nil
end

local function findCatalog(options)
	if options and options.catalog then return options.catalog end
	local rs=game:GetService("ReplicatedStorage");local shared=rs:FindFirstChild("AquariumShared");local m=shared and shared:FindFirstChild("AquariumCatalog")
	if m then local ok,c=pcall(require,m);if ok then return c end end
	return nil
end
local function priceText(cost)
	if type(cost)~="number" or cost<0 or cost%1~=0 then return "LOCKED" end
	if cost==0 then return "FREE" end
	local text=tostring(cost);local formatted=text:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
	return formatted.." COINS"
end

-- Authored model bounds relative to exact floor origin in GLB. Runtime anchors
-- use an explicit authored-origin marker if importer retained it, or align
-- imported model bounding-box center to this offset (not arbitrary max-axis scaling).
local ArtMetadata=require(script.Parent.WorldArtBounds)
local Bounds=ArtMetadata.Bounds
Builder.AuthoredBounds=Bounds

local function runtimeTemplateBounds(src)
	if src:IsA("BasePart") then return src.Size end
	if src:IsA("Model") and src:FindFirstChildWhichIsA("BasePart",true) then
		local _,size=src:GetBoundingBox();return size
	end
	return nil
end
local function cloneable(x)
	local ok,value=pcall(function()return x.Archivable end)
	return ok and value==true
end
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function positiveSize(size)
	return typeof(size)=="Vector3" and finite(size.X) and finite(size.Y) and finite(size.Z)
		and math.min(size.X,size.Y,size.Z)>0
end
local function meshReference(id)
	return type(id)=="string" and #id<=40 and id:match("^rbxassetid://[1-9]%d*$")~=nil
end
local function meshEvidence(x)
	if x:IsA("MeshPart")then
		local ok,result=pcall(function()return meshReference(x.MeshId) and positiveSize(x.MeshSize)end)
		return ok and result==true
	end
	if x:IsA("SpecialMesh")then
		local ok,result=pcall(function()return x.MeshType==Enum.MeshType.FileMesh and meshReference(x.MeshId)end)
		return ok and result==true
	end
	return false
end
local function authoredTemplate(src)
	if not cloneable(src) or not (src:IsA("Model")or src:IsA("BasePart"))then return false end
	local hasMesh=meshEvidence(src)
	if src:IsA("MeshPart")and not hasMesh then return false end
	for _,d in ipairs(src:GetDescendants())do
		-- Clone silently omits unarchivable descendant hierarchies.
		if not cloneable(d)then return false end
		local evidence=meshEvidence(d)
		if d:IsA("MeshPart")and not evidence then return false end
		hasMesh=hasMesh or evidence
	end
	-- Neither dimensions nor a blank MeshPart authenticate imported geometry.
	-- Actual Studio import/content permissions still require a separate witness.
	return hasMesh
end
local function validateTemplate(registry,key)
	local src=registry and registry:FindFirstChild(key)
	local expected=Bounds[key]
	if not src or not expected then return false,"Missing:"..key end
	if not authoredTemplate(src)then return false,"MissingAuthoredMesh:"..key end
	local ok,size=pcall(runtimeTemplateBounds,src)
	if not ok or not positiveSize(size) then return false,"InvalidModel:"..key end
	local req=expected[2]-expected[1]
	local sx,sy,sz=req.X/size.X,req.Y/size.Y,req.Z/size.Z;local ratio=(sx+sy+sz)/3
	if math.abs(sx-ratio)>ratio*.12 or math.abs(sy-ratio)>ratio*.12 or math.abs(sz-ratio)>ratio*.12 then return false,"BoundsMismatch:"..key end
	return true,ratio
end
-- These four retained archived rectangular floor assets cannot fit the
-- new radial terrain. The actual canonical bed is always native below;
-- no other imported asset, mesh evidence or deployment guard is relaxed.
local obsoleteFloor={HabitatFloor_SunlitShelf=true,HabitatFloor_Rootmaze=true,HabitatFloor_DeepGrotto=true,HabitatFloor_SaltglassReach=true}
function Builder.ValidateTemplates(registry)
	local missing={}
	for key in pairs(ArtMetadata.Required) do
		if not obsoleteFloor[key] then
			local ok,reason=validateTemplate(registry,key)
			if not ok then table.insert(missing,reason) end
		end
	end
	table.sort(missing);return #missing==0,missing
end

local function safeTemplateClone(registry,key,parent,cf,scale,skipWorldTag)
	if not registry then return nil end
	local src=registry:FindFirstChild(key)
	local expected=Bounds[key]
	if not src or not expected or not validateTemplate(registry,key) then return nil end
	local cloned,clone=pcall(function()return src:Clone()end)
	if not cloned or not clone or not authoredTemplate(clone)then if cloned and clone then clone:Destroy() end;return nil end
	local art=model(nil,"Visual",true);clone.Parent=art
	for _,x in ipairs(art:GetDescendants()) do
		if x:IsA("Script") or x:IsA("LocalScript") or x:IsA("ModuleScript") then x:Destroy()
		elseif x:IsA("BasePart") then
			x.Anchored=true;x.CanCollide=false;x.CanTouch=false;x.CanQuery=false
			if x:IsA("MeshPart") then pcall(function() x.RenderFidelity=Enum.RenderFidelity.Performance end) end
		end
	end
	local success=pcall(function()
		local box,size=art:GetBoundingBox()
		local req=expected[2]-expected[1]
		if size.X<=0 or size.Y<=0 or size.Z<=0 then error("empty imported art") end
		-- Normalize uniform importer scale only. Reversed axis/shape discrepancies remain a reject.
		local sx,sy,sz=req.X/size.X,req.Y/size.Y,req.Z/size.Z
		local ratio=(sx+sy+sz)/3
		if math.abs(sx-ratio)>ratio*.12 or math.abs(sy-ratio)>ratio*.12 or math.abs(sz-ratio)>ratio*.12 then error("import bounds mismatch") end
		art:ScaleTo(art:GetScale()*ratio*(scale or 1))
		local pivot=art:GetPivot();box=art:GetBoundingBox()
		local center=(expected[1]+expected[2])*.5*(scale or 1)
		local actualRelative=pivot:ToObjectSpace(box).Position
		art:PivotTo(cf*CFrame.new(center-actualRelative))
	end)
	if not success then art:Destroy();return nil end
	art:SetAttribute("TT_ArtKey",key);art:SetAttribute("TT_AuthoredArt",true)
	art:SetAttribute("TT_AssetOrigin",cf);art:SetAttribute("TT_AssetScale",scale or 1)
	art.Parent=parent
 if not skipWorldTag then pcall(function() game:GetService("CollectionService"):AddTag(art,"TT_V12WorldArt") end)end
	return art
end

function Builder.CloneVisualTemplate(registry,key,parent,cf,scale)
 return safeTemplateClone(registry,key,parent,cf,scale,true)
end
Builder.ArtStatistics=ArtMetadata.Stats

local function addPlant(parent,cf,sc)
	block(parent,"PlantPot",cf,0,.25*sc,0,1.5*sc,.5*sc,1.5*sc,"Teal")
	for j=0,4 do
		local a=j*math.pi*2/5
		local lean=CFrame.Angles(0,a,0)*CFrame.Angles(0,0,.34)
		local lf=cf*CFrame.new(math.cos(a)*.35*sc,.9*sc,math.sin(a)*.35*sc)*lean
		shape(parent,"BroadLeaf",lf,v(.42*sc,1.75*sc,.44*sc),j%2==0 and "Mint" or "Moss",{Shape=Enum.PartType.Ball})
	end
end
local function palm(parent,cf,s)
	for i=1,4 do
		local p=cf*CFrame.new((i-1)*.18*s,(i-.5)*2.10*s,0)*CFrame.Angles(0,0,-.08)
		shape(parent,"PalmTrunk",p,v(.82*s,2.18*s,.82*s),"Timber")
	end
	for j=0,6 do
		local a=j*math.pi*2/7
		local frond=cf*CFrame.new(.55*s,8.1*s,0)*CFrame.Angles(0,a,0)*CFrame.new(0,-.30*s,-1.65*s)*CFrame.Angles(-.25,0,0)
		shape(parent,"PalmFrond",frond,v(1.30*s,.39*s,4.4*s),j%2==0 and "Grass" or "GrassDark",{Shape=Enum.PartType.Ball})
	end
end
local function fallbackRoom(parent,r,cf)
	local w,d=r.Size.X,r.Size.Z;local height=(r.Label=="Apex Hall" and 12.2 or (r.Label=="Deep Dome" and 9.6 or 7.8));local accent=r.Accent
	block(parent,"Foundation",cf,0,-.28,0,w,.56,d,"Stone")
	block(parent,"Floor",cf,0,.04,0,w-.40,.10,d-.40,"Pearl")
	block(parent,"Aisle",cf,0,.105,0,7.3,.045,d-.5,"Mint")
	for _,side in ipairs({"Front","Back","Left","Right"}) do
		local along=(side=="Front" or side=="Back") and w or d
		local gap=r.Doors[side];local spans=gap~=nil and {{-along/2,gap-2.8},{gap+2.8,along/2}} or {{-along/2,along/2}}
		local function wallPart(tag,u,h,span,tall,thick,color,transparent)
			local x,z,sx,sz
			if side=="Front" then x,z,sx,sz=u,-d/2+.15,span,thick
			elseif side=="Back" then x,z,sx,sz=u,d/2-.15,span,thick
			elseif side=="Left" then x,z,sx,sz=-w/2+.15,-u,thick,span
			else x,z,sx,sz=w/2-.15,-u,thick,span end
			block(parent,tag,cf,x,h,z,sx,tall,sz,color,{Transparency=transparent or 0,Shadow=(not transparent)})
		end
		for _,s in ipairs(spans) do
			local span=s[2]-s[1];local u=(s[1]+s[2])/2
			if span>.15 then
				wallPart("WallBase",u,.95,span,1.9,.42,"Pearl")
				wallPart("Window",u,height*.49,span-.16,height*.48,.09,"Glass",.77)
				wallPart("RoofRibbon",u,height-.45,span,.9,.5,accent)
				for _,at in ipairs({s[1]+.15,s[2]-.15}) do wallPart("Post",at,height*.50,.34,height,.45,"DeepTeal") end
			end
		end
		if gap~=nil then
			wallPart("DoorJamb",gap-2.8,3.1,.52,6.2,.59,accent)
			wallPart("DoorJamb",gap+2.8,3.1,.52,6.2,.59,accent)
			wallPart("DoorLintel",gap,6.55,6.05,.60,.68,accent)
		end
	end
	for _,x in ipairs({-w*.5+.42,w*.5-.42}) do
		block(parent,"RoofEdge",cf,x,height,0,.90,.39,d+.2,"Navy")
	end
	for _,z in ipairs({-d*.5+.42,d*.5-.42}) do
		block(parent,"RoofEdge",cf,0,height,z,w+.2,.39,.90,"Navy")
	end
	sign(parent,"RoomName",cf*CFrame.new(0,height-.42,-d/2-.30),v(math.min(w*.72,15),1.1,.3),string.upper(r.Label),accent)
	if r.Label=="Starter Hall" then
		block(parent,"Reception",cf,10.4,.74,-10.1,5.0,1.45,1.60,"Teal")
		block(parent,"ReceptionTop",cf,10.4,1.5,-10.1,5.25,.24,1.82,"Pearl")
		block(parent,"Register",cf,10.4,2.1,-10.1,1.18,.83,.28,"Navy")
		block(parent,"RegisterGlow",cf,10.4,2.1,-10.26,.95,.6,.09,"CyanLight",{Material=Enum.Material.Neon,Shadow=false})
		sign(parent,"FishIndex",cf*CFrame.new(-10,3.15,-12.12)*CFrame.Angles(0,math.pi,0),v(5.6,2.75,.32),"FISH INDEX","DeepTeal")
	end
end
local function fallbackTank(parent,t,cf)
	local w,h,d=t.Size.X,t.Size.Y,t.Size.Z;local accent=t.WaterType=="Saltwater" and "Blue" or (t.ApexOnly==true and "Violet" or "Teal")
	block(parent,"TankBase",cf,0,.6,0,w+.35,1.2,d+.30,"Navy")
	block(parent,"TankTrim",cf,0,1.08,0,w+.52,.27,d+.47,accent)
	block(parent,"SandBed",cf,0,1.24,0,w-.58,.20,d-.58,"SandLight")
	block(parent,"TankCrown",cf,0,h-.26,0,w+.45,.55,d+.45,accent)
	block(parent,"CrownHighlight",cf,0,h+.05,0,w+.24,.13,d+.22,"Pearl")
	for _,x in ipairs({-w*.5,w*.5}) do
		block(parent,"GlassSide",cf,x,(h+1.1)*.5,0,.06,h-1.35,d-.25,"Glass",{Transparency=.82,Shadow=false})
		for _,z in ipairs({-d*.5,d*.5}) do block(parent,"TankPost",cf,x,(h+1.1)*.5,z,.28,h-1.1,.28,accent) end
	end
	for _,z in ipairs({-d*.5,d*.5}) do
		block(parent,"GlassFace",cf,0,(h+1.1)*.5,z,w-.28,h-1.35,.06,"Glass",{Transparency=.87,Shadow=false})
	end
	block(parent,"WaterTop",cf,0,h-.64,0,w-.45,.05,d-.45,"Water",{Transparency=.65,Shadow=false})
	for _,side in ipairs({-1,1}) do
		addPlant(parent,cf*CFrame.new(side*w*.32,1.30,d*.23),math.min(h,d)*.32)
		shape(parent,"BedStone",cf*CFrame.new(side*w*.29,1.45,d*.15),v(1.3,.65,1.25),"Stone",{Shape=Enum.PartType.Ball})
	end
end
local function roomCollision(parent,r,cf)
	local w,d=r.Size.X,r.Size.Z;local height=r.Label=="Apex Hall" and 12.2 or 7.8
	proxy(parent,"FloorCollision",cf*CFrame.new(0,-.12,0),v(w,.44,d))
	for _,side in ipairs({"Front","Back","Left","Right"}) do
		local along=(side=="Front" or side=="Back") and w or d;local gap=r.Doors[side]
		local spans=gap~=nil and {{-along/2,gap-2.8},{gap+2.8,along/2}} or {{-along/2,along/2}}
		for _,s in ipairs(spans) do
			local span=s[2]-s[1];local u=(s[1]+s[2])/2
			if span>.12 then
				local x,z,sx,sz
				if side=="Front" then x,z,sx,sz=u,-d/2+.15,span,.35
				elseif side=="Back" then x,z,sx,sz=u,d/2-.15,span,.35
				elseif side=="Left" then x,z,sx,sz=-w/2+.15,-u,.35,span
				else x,z,sx,sz=w/2-.15,-u,.35,span end
				proxy(parent,"WallCollision",cf*CFrame.new(x,height*.5,z),v(sx,height,sz))
			end
		end
	end
	if r.Label=="Starter Hall" then proxy(parent,"ReceptionCollision",cf*CFrame.new(10.4,.75,-10.1),v(5.25,1.5,1.82)) end
end

local function worldCF(slot)
	return CFrame.new(slot.Position)*CFrame.Angles(0,math.rad(slot.Yaw),0)
end
local function artOrFallback(ctx,parent,key,cf,scale,fn)
	local imported=safeTemplateClone(ctx.registry,key,parent,cf,scale)
	if imported then ctx.imported+=1;ctx.visualKinds[imported]=true;return imported end
	if not ctx.allowFallback then error("AuthoredWorldAssetUnavailable:"..key) end
	local m=model(parent,"Visual",false);m:SetAttribute("TT_ArtKey",key);m:SetAttribute("TT_AuthoredArt",false)
	-- Keep actual planned placement metadata even in explicit native QA mode;
	-- it is never marked imported or registered with the runtime LOD pool.
	m:SetAttribute("TT_AssetOrigin",cf);m:SetAttribute("TT_AssetScale",scale or 1)
	ctx.fallback+=1;ctx.visualKinds[m]=false;fn(m)
	return m
end
local function visitorPath(parent,rid,cf)
	-- Route waypoints are local, deterministic and nonphysical. Short standalone
	-- room routes connect via aligned door sockets. Start/end nodes use the valid aisle.
	local paths={
		StarterHall={{0,-12.2},{0,-8.3},{3.0,-8.3},{3.0,4.0},{4.5,6.2},{0,8.1},{-4.5,6.2},{-3.0,0},{0,-8.3},{0,-12.2}},
		ReefWing={{7.7,0},{0,0},{0,2.4},{0,0},{0,-2.4},{0,0},{7.7,0}},
		BrineGallery={{-7.7,0},{0,0},{0,2.4},{0,0},{0,-2.4},{0,0},{-7.7,0}},
		RiverGallery={{0,-17},{-4.8,-10},{0,-7.0},{4.8,-10},{0,-17}},
		DeepDome={{0,-17},{-4.8,-10},{0,-7.0},{4.8,-10},{0,-17}},
		ApexHall={{0,-17.4},{-6.9,-15.1},{0,-14.9},{6.9,-15.1},{0,-17.4}}
	}
	local f=folder(parent,"VisitorPath")
	for i,point in ipairs(paths[rid] or {}) do
		local inspect=(rid=="StarterHall" and (i==5 or i==7)) or ((rid=="ReefWing" or rid=="BrineGallery") and (i==3 or i==5)) or (rid=="ApexHall" and (i==2 or i==3 or i==4))
		marker(f,string.format("Point%02d",i),cf*CFrame.new(point[1],.16,point[2]),{Index=i,Inspect=inspect==true})
	end
end

local function buildTank(ctx,rm,tid,cf)

	local t=Config.Tanks[tid];local tc=cf*CFrame.new(t.Position)*CFrame.Angles(0,math.rad(t.Yaw),0)
	local tank=model(rm,tid,true);tank:SetAttribute("TankId",tid);tank:SetAttribute("RoomId",t.RoomId)
	tank:SetAttribute("WaterType",t.WaterType);tank:SetAttribute("SizeClass",t.SizeClass);tank:SetAttribute("Capacity",ctx.catalog and ctx.catalog.TankCapacity and ctx.catalog.TankCapacity(tid)or t.Capacity);tank:SetAttribute("ApexOnly",t.ApexOnly==true);tank:SetAttribute("DeepOnly",t.DeepOnly==true);tank:SetAttribute("SelectableWater",t.SelectableWater==true)
	artOrFallback(ctx,tank,t.Template,tc,1,function(a) fallbackTank(a,t,tc) end)
	local cfBody=tc*CFrame.new(0,t.Size.Y*.5,0)
	proxy(tank,"TankCollision",cfBody,v(t.Size.X+.35,t.Size.Y,t.Size.Z+.30))
	marker(tank,"FishBounds",tc*CFrame.new(0,(t.Size.Y+1.2)*.5,0),{BoundsX=t.Size.X-.9,BoundsY=t.Size.Y-1.7,BoundsZ=t.Size.Z-.8,
		ExhibitMaxBodyLength=t.ExhibitMaxBodyLength or 0,ExhibitMaxBodyWidth=t.ExhibitMaxBodyWidth or 0,ExhibitMaxBodyHeight=t.ExhibitMaxBodyHeight or 0})
	marker(tank,"Interact",tc*CFrame.new(0,.18,-(t.Size.Z*.5+2.1)),{TankId=tid})
	if t.SelectableWater then
		sign(tank,"WaterTypePlaque",tc*CFrame.new(0,.62,-t.Size.Z*.5-.19),v(math.min(5.4,t.Size.X*.56),.54,.16),"DEEP FRESHWATER","DeepTeal")
	end
	return tank
end
local function optionalPad(ctx,room,tid,cf)
	local t=Config.Tanks[tid]
	local pp=model(room,"OptionalTankPad_"..tid,true)
	local tc=cf*CFrame.new(t.Position)*CFrame.Angles(0,math.rad(t.Yaw),0)
	local pad=shape(pp,"SnapPad",tc*CFrame.new(0,.025,0),v(t.Size.X+.2,.055,t.Size.Z+.2),"SandLight",{Transparency=.3,Shadow=false})
	pad:SetAttribute("TankId",tid);pad:SetAttribute("OptionalTankPad",true);pad:SetAttribute("IsExpansionPad",true)
	local option=ctx.catalog and ctx.catalog.OptionalTanks and ctx.catalog.OptionalTanks[tid]
	if option then pad:SetAttribute("Cost",option.Cost);pad:SetAttribute("RequiredLevel",option.Level) end
	label(pad,"NEW TANK\n"..priceText(option and option.Cost),Enum.NormalId.Top,28)
	for _,x in ipairs({-(t.Size.X*.5),t.Size.X*.5}) do block(pp,"PadInlay",tc,x,.065,0,.12,.035,t.Size.Z+.18,"Teal",{Shadow=false}) end
	marker(pp,"Interact",tc*CFrame.new(0,.18,-(t.Size.Z*.5+2.1)),{TankId=tid,OptionalTankPad=true})
	return pp
end

local function spawnRoom(ctx,entry,rid,unlocked)
	local r=Config.Rooms[rid];local cf=entry.cf*CFrame.new(r.Center)
	local rm=model(entry.rooms,rid,true);rm:SetAttribute("RoomId",rid);rm:SetAttribute("Unlocked",unlocked)
	local collision=folder(rm,"Collision")
	if not unlocked then
		artOrFallback(ctx,rm,"AquariumLocked_"..rid,cf,1,function(a)
			block(a,"Foundation",cf,0,.04,0,r.Size.X-.4,.12,r.Size.Z-.4,"Cream")
			for _,x in ipairs({-r.Size.X*.43,r.Size.X*.43}) do for _,z in ipairs({-r.Size.Z*.43,r.Size.Z*.43}) do
				block(a,"Socket",cf,x,.25,z,.83,.45,.83,r.Accent)
			end end
			sign(a,"ExpansionPreview",cf*CFrame.new(0,2.4,r.Size.Z*.36),v(math.min(r.Size.X*.8,9),1.1,.32),string.upper(r.Label).." • LOCKED","Navy")
		end)
		proxy(collision,"LockedFloor",cf*CFrame.new(0,-.04,0),v(r.Size.X,.24,r.Size.Z))
		return rm
	end
	artOrFallback(ctx,rm,"AquariumRoom_"..rid,cf,1,function(a) fallbackRoom(a,r,cf) end)
	roomCollision(collision,r,cf)
	local markers=folder(rm,"Markers")
	for _,socket in ipairs(Config.DecorationSockets(rid)) do
		marker(markers,socket.Id,cf*CFrame.new(socket.Position),{SocketId=socket.Id,MaxRadius=socket.MaxRadius})
	end
	visitorPath(rm,rid,cf)
	if rid=="StarterHall" then marker(markers,"Register",cf*CFrame.new(10.4,.18,-8.3)) end
	for _,tid in ipairs(r.Tanks) do
		if Config.Tanks[tid].Optional==true then optionalPad(ctx,rm,tid,cf)
		else buildTank(ctx,rm,tid,cf) end
	end
	return rm
end

local function lockPortal(parent,name,cf,caption)
	local p=shape(parent,name,cf,v(5.42,5.80,.32),"Navy",{Collide=true,Transparency=.19})
	label(p,caption);return p
end
local function updateLocks(ctx,entry,rooms)
	entry.locks:ClearAllChildren()
	-- Doors are physically present as short portal panels only until target unlocked.
	for _,rm in pairs(entry.roomModels) do
		local old=rm:FindFirstChild("ExpansionPad");if old then old:Destroy() end
	end
	local links={
		{A="StarterHall",B="ReefWing",P=v(-15,3.1,-19),Yaw=90,Pad=v(-11.6,.205,-19),PadYaw=90},
		{A="StarterHall",B="BrineGallery",P=v(15,3.1,-19),Yaw=-90,Pad=v(11.6,.205,-19),PadYaw=-90},
		{A="StarterHall",B="ApexHall",P=v(0,3.1,-5),Yaw=180,Pad=v(0,.205,-8.4),PadYaw=180},
		{A="ReefWing",B="RiverGallery",P=v(-24,3.1,-5),Yaw=180,Pad=v(-24,.205,-6.45),PadYaw=180},
		{A="BrineGallery",B="DeepDome",P=v(24,3.1,-5),Yaw=180,Pad=v(24,.205,-6.45),PadYaw=180}
	}
	for _,l in ipairs(links) do
		if rooms[l.A]==true and rooms[l.B]~=true then
			local definition=ctx.catalog and ctx.catalog.Rooms and ctx.catalog.Rooms[l.B]
			local caption=priceText(definition and definition.Cost)
			lockPortal(entry.locks,"Portal_"..l.B,entry.cf*CFrame.new(l.P)*CFrame.Angles(0,math.rad(l.Yaw),0),Config.Rooms[l.B].Label.."\n"..caption)
			local locked=entry.roomModels[l.B]
			if locked then
				local pc=entry.cf*CFrame.new(l.Pad)*CFrame.Angles(0,math.rad(l.PadYaw),0)
				-- Visible price pad near the actual predecessor entrance. A marker
				-- and confirmation only; no Touched economy transaction.
				local pad=shape(locked,"ExpansionPad",pc,v(4.5,.085,2.35),"DeepTeal",{Query=true,Shadow=false})
				pad:SetAttribute("RoomId",l.B);pad:SetAttribute("RequiresRoom",l.A);pad:SetAttribute("IsExpansionPad",true);pad:SetAttribute("Locked",true)
				if definition then
					pad:SetAttribute("Cost",definition.Cost);pad:SetAttribute("RequiredLevel",definition.Level)
					if definition.Survey then pad:SetAttribute("RequiredSurvey",definition.Survey) end
					if definition.Boss then pad:SetAttribute("BossRequired",true) end
				end
				local costLine=definition and definition.Boss and "FREE • BOSS REWARD" or caption
				label(pad,string.upper(Config.Rooms[l.B].Label).."\n"..costLine,Enum.NormalId.Top,34)
			end
		end
	end
end

local function plotBase(ctx,slot,plots)
	local p=model(plots,slot.Id,false);local cf=worldCF(slot)
	p:SetAttribute("PlotId",slot.Id);p:SetAttribute("OwnerUserId",0);p:SetAttribute("PlotGeneration",0);p:SetAttribute("PlotRevision",-1);p:SetAttribute("Occupied",false)
	p:SetAttribute("VisitorTarget",0);p:SetAttribute("VisitorsPerMin",0);p:SetAttribute("Prestige",0)
 if ctx.constructionRuntime then
  -- Free underlying island soil only, not a bought floor, room, fixture
  -- or expansion pad. Exact same conservative existing floor collider.
  p:SetAttribute("TT_GranularConstruction",true)
  block(p,"UnderlyingConstructionSoil",cf,0,-.13,0,72,.34,82,"Sand")
 else
	artOrFallback(ctx,p,"AquariumPlotPad",cf,1,function(a)
		block(a,"Foundation",cf,0,-.07,0,72,.33,82,"Stone")
		block(a,"PlotSurface",cf,0,.13,0,71.45,.12,81.45,"Pearl")
		block(a,"EntranceApron",cf,0,.20,-37.25,17.5,.10,6.0,"Cream")
		for _,x in ipairs({-35.52,35.52}) do block(a,"PlotEdge",cf,x,.22,0,.28,.16,81.6,"Teal") end
		for _,x in ipairs({-7.6,7.6}) do block(a,"EntryPost",cf,x,1.77,-39.1,.43,3.2,.52,"DeepTeal") end
		for _,x in ipairs({-24,24}) do addPlant(a,cf*CFrame.new(x,.23,-38.55),1.5) end
	end)
 end
	proxy(p,"PlotFloorCollision",cf*CFrame.new(0,-.13,0),v(72,.34,82))
	-- Independent per-owner plaque to avoid recoloring shared imported asset instances.
	local badge=block(p,"PlotBadge",cf,0,if ctx.constructionRuntime then 7.05 else 3.36,-39.56,14.32,1.04,.24,slot.Accent)
	local namelabel=label(badge,slot.Id.." • AVAILABLE")
	local markers=folder(p,"Markers")
	marker(markers,"Entrance",cf*CFrame.new(0,.18,-40.2))
	marker(markers,"PlotSpawn",cf*CFrame.new(0,3.16,-36.1))
 if not ctx.constructionRuntime then
	marker(markers,"BuildTerminal",cf*CFrame.new(-9.25,.18,-30.75))
	marker(markers,"Register",cf*CFrame.new(10.4,.18,-19-8.3))
 end
	marker(markers,"VisitExit",cf*CFrame.new(0,.18,-39.6))
 local contractor=Config.Contractor
 local cpos=cf:PointToWorldSpace(contractor.Interact);local stand=cf:PointToWorldSpace(contractor.Stand)
 marker(markers,"AquariumContractor",CFrame.new(cpos),{MerchantId=contractor.Id,PlotId=slot.Id,MerchantLabel=contractor.Label,MerchantOutfit=contractor.Outfit,MerchantStand=stand})

	-- Optional tastefully placed Build terminal in front apron; visual source native.
 if not ctx.constructionRuntime then
	local terminal=block(p,"BuildCounter",cf,-9.25,1.0,-31.3,2.25,2.0,1.15,"DeepTeal")
	block(p,"BuildDisplay",cf,-9.25,1.65,-31.94,1.72,.68,.14,"Aqua")
	label(terminal,"BUILD",Enum.NormalId.Front,24)
 end
	local entry={model=p,cf=cf,rooms=folder(p,"Rooms"),decor=folder(p,"Decorations"),locks=folder(p,"LockedPortals"),namelabel=namelabel,activeRooms={},roomModels={},decorModels={},generation=0,revision=-1}
 if ctx.constructionRuntime then return entry end
	for _,rid in ipairs(Config.RoomOrder) do
		local on=rid=="StarterHall";entry.activeRooms[rid]=on
		entry.roomModels[rid]=spawnRoom(ctx,entry,rid,on)
	end
	updateLocks(ctx,entry,entry.activeRooms)
	return entry
end

local function island(ctx,world)
	local land=model(world,"HomeIsland",false);local base=CFrame.new(0,Config.GroundY,0)
	artOrFallback(ctx,land,"StormglassIslandBase",base,1,function(a)
		block(a,"IslandCore",base,0,-1.22,0,250,2.44,202,"Grass")
		block(a,"SandShore",base,0,-2.2,0,262,.72,212,"Sand")
		block(a,"Promenade",base,0,.06,0,244,.15,26.3,"Pearl")
		for x=-112,112,14 do block(a,"PathInlay",base,x,.15,0,6.2,.05,.33,"Aqua") end
	end)
	proxy(land,"IslandCollision",base*CFrame.new(0,-1.4,0),v(250,2.8,202))
	-- Docks connect from the east promenade (one safe boarded route).
	local harbor=model(world,"LaunchHarbor",true)
	block(harbor,"HangarPeninsula",base,149,-.15,0,40,.5,36,"Stone",{Collide=true})
	block(harbor,"LaunchApproach",base,132,.12,0,26,.26,19,"Pearl",{Collide=true})
	local hangarCF=CFrame.new(Config.HangarCenter)*CFrame.Angles(0,math.pi/2,0)
	artOrFallback(ctx,harbor,"AquaForgeHangar",hangarCF,1,function(a)
		for _,x in ipairs({-11.7,11.7}) do
			for _,z in ipairs({-5.7,7.4}) do block(a,"GantryPost",hangarCF,x,4.2,z,1.8,8.4,1.8,"DeepTeal") end
		end
		block(a,"GantryBeam",hangarCF,0,8.55,-5.7,26.2,1.35,2.2,"Pearl")
		sign(a,"AquaForge",hangarCF*CFrame.new(0,8.6,-6.92),v(13.1,1.35,.35),"AQUAFORGE","Teal")
	end)
	for i=0,3 do
		local cf=CFrame.new(172+i*12,Config.GroundY,0)*CFrame.Angles(0,math.pi/2,0)
		local dm=model(harbor,"Pontoon"..i,true)
		artOrFallback(ctx,dm,"LaunchDockSegment",cf,1,function(a)
			block(a,"PontoonTop",cf,0,.10,0,11.9,.23,16.9,"Pearl")
			block(a,"PontoonFloat",cf,0,-.4,0,12,.80,17,"DeepTeal")
		end)
		proxy(dm,"WalkableDock",cf*CFrame.new(0,.035,0),v(12,.4,17))
	end
	local merchants=folder(world,"Merchants")
 for _,item in ipairs(Config.Merchants)do
  local m=model(merchants,item.Id,true);m:SetAttribute("MerchantId",item.Id)
  marker(m,"Interact",CFrame.new(item.Interact),{MerchantId=item.Id,MerchantLabel=item.Label,MerchantOutfit=item.Outfit,MerchantStand=item.Stand})
 end
 local shared=model(world,"SharedServices",false)
	for _,item in ipairs({{"IslandResearchKiosk",-120,-9,"RESEARCH"},{"IslandServiceKiosk",-120,9,"SERVICES"}}) do
		local cf=CFrame.new(item[2],Config.GroundY,item[3])*CFrame.Angles(0,-math.pi/2,0)
		local station=model(shared,item[1],true)
		artOrFallback(ctx,station,item[1],cf,1,function(a)
			block(a,"KioskCounter",cf,0,1.1,-3.38,13.5,2.2,1.7,"Teal")
			block(a,"KioskRoof",cf,0,6.78,0,16.75,.95,11.75,"Teal")
			for _,x in ipairs({-7,7}) do block(a,"KioskPillar",cf,x,3.35,-4.7,.65,6.7,.65,"DeepTeal") end
			sign(a,"KioskSign",cf*CFrame.new(0,6.55,-5.46),v(12,1.2,.32),item[4],"DeepTeal")
		end)
		proxy(station,"CounterCollision",cf*CFrame.new(0,1.1,-3.38),v(13.5,2.2,1.7))
	end
	local landscape=model(world,"CoastalFoliage",false)
	for i,x in ipairs({-112,-78,-39,0,39,78,112}) do for _,z in ipairs({-102,102}) do
		local cf=CFrame.new(x,Config.GroundY,z)*CFrame.Angles(0,i*.65,0)
		local s=.9+(i%3)*.1
		local grouping=model(landscape,"Palm_"..i.."_"..tostring(z),true)
		artOrFallback(ctx,grouping,"IslandPalm_A",cf,s,function(a) palm(a,cf,s) end)
		local sf=CFrame.new(x+3,Config.GroundY,z+(z>0 and -2 or 2))
		local shrub=model(landscape,"Shrub_"..i.."_"..tostring(z),true)
		artOrFallback(ctx,shrub,"IslandShrub_A",sf,1.2,function(a)
			for j=0,4 do shape(a,"Foliage",sf*CFrame.new(math.cos(j*1.26)*.8,.8,math.sin(j*1.26)*.8),v(1.8,1.5,1.7),"Grass",{Shape=Enum.PartType.Ball}) end
		end)
	end end
	for i,x in ipairs({-102,-64,-25,25,64,102}) do for _,z in ipairs({-11.8,11.8}) do
		local cf=CFrame.new(x,Config.GroundY,z)*CFrame.Angles(0,z>0 and math.pi or 0,0)
		local lamp=model(landscape,"Lamp_"..i.."_"..tostring(z),true)
		artOrFallback(ctx,lamp,"IslandLamp_A",cf,1,function(a)
			block(a,"LampMast",cf,0,2.45,0,.38,4.9,.38,"DeepTeal")
			block(a,"LampShade",cf,0,5.30,-.78,1.14,.38,1.14,"Pearl")
			block(a,"LampLens",cf,0,5.03,-.78,.79,.24,.79,"WarmLight",{Material=Enum.Material.Neon})
		end)
	end end
	-- Shared seating, no collision to obstruct central lane.
	for _,z in ipairs({-8.4,8.4}) do
		local cf=CFrame.new(-104,Config.GroundY,z)*CFrame.Angles(0,z>0 and math.pi or 0,0)
		local bench=model(landscape,"Bench_"..z,true)
		artOrFallback(ctx,bench,"IslandBench_A",cf,1,function(a)
			block(a,"Seat",cf,0,.82,0,5.1,.23,1.60,"Timber");block(a,"Back",cf,0,1.57,.72,5.1,1.1,.23,"Pearl")
			for _,x in ipairs({-1.7,1.7}) do block(a,"Leg",cf,x,.4,0,.61,.8,1.23,"Navy") end
		end)
	end
	local buoys=folder(world,"HarborBuoys")
	for _,z in ipairs({-12,12}) do for _,x in ipairs({182,202}) do
		local cf=CFrame.new(x,0,z);local b=model(buoys,string.format("Buoy_%d_%d",x,z),true)
		artOrFallback(ctx,b,"HarborBuoy_A",cf,1,function(a)
			shape(a,"BuoyFloat",cf*CFrame.new(0,.18,0),v(1.78,.48,1.78),"Coral",{Shape=Enum.PartType.Ball})
			block(a,"BuoyPole",cf,0,.85,0,.18,.80,.18,"Navy")
			shape(a,"BuoyLight",cf*CFrame.new(0,1.48,0),v(.35,.35,.35),"Golden",{Shape=Enum.PartType.Ball,Material=Enum.Material.Neon})
		end)
		b:SetAttribute("TT_OriginalCFrame",cf)
	end end
end

local function fallbackHabitat(parent,site,cf)
	local name=site.Template;local s=site.Scale
	if name=="Habitat_FreshRootArch_A" or name=="Habitat_GrottoArch_A" or name=="Habitat_SeaArch_A" then
		local wide=name=="Habitat_GrottoArch_A" and 8 or 5.7;local top=name=="Habitat_GrottoArch_A" and 12 or 8
		for _,dir in ipairs({-1,1}) do
			for i=1,3 do
				shape(parent,"ArchStone",cf*CFrame.new(dir*(wide-(i-1)*.6)*s,(i-.35)*(top/3)*s,0),v(3.8*s,top/2.4*s,3.2*s),name=="Habitat_FreshRootArch_A" and "Timber" or "Rock",{Shape=Enum.PartType.Ball})
			end
		end
		shape(parent,"ArchCrown",cf*CFrame.new(0,top*s,0),v(wide*1.6*s,2.7*s,3.4*s),"RockDark",{Shape=Enum.PartType.Ball})
	elseif name=="Habitat_FreshReeds_A" or name=="Habitat_SeaKelp_A" or name=="Habitat_GrottoGlow_A" or string.find(name,"Garden",1,true) or name=="Habitat_RootBed_A" then
		addPlant(parent,cf,s*2.05)
	elseif name=="Habitat_FreshLog_A" then
		shape(parent,"FallenLog",cf*CFrame.new(0,1.1*s,0),v(12.4*s,2.0*s,2.0*s),"Timber",{Shape=Enum.PartType.Cylinder})
	elseif name=="Habitat_ResearchMarker_A" then
		block(parent,"StudyPole",cf,0,2*s,0,.5*s,4*s,.5*s,"Navy")
		sign(parent,"Research",cf*CFrame.new(0,3.55*s,0),v(2.4*s,1.5*s,.9*s),"SURVEY","Blue")
	else
		for i=1,3 do shape(parent,"Rock",cf*CFrame.new((i-2)*2.5*s,.9*s,0),v(4*s,2.6*s,3.4*s),"Rock",{Shape=Enum.PartType.Ball}) end
		if name=="Habitat_ReefHead_A" then
			for i=1,4 do
				local a=cf*CFrame.new((i-2.5)*1.2*s,2*s,.2*s)*CFrame.Angles(0,0,(i-2.5)*.14)
				shape(parent,"CoralFan",a,v(.75*s,2.8*s,.62*s),i%2==0 and "Coral" or "PurpleCoral",{Shape=Enum.PartType.Ball})
			end
		end
	end
end
-- A visible, compact runway of light marks the actual aligned underwater
-- dock. It is navigation VFX, never a new collider or return authority.
-- The widest frame is 12 studs and 20 long; guides sit beneath/beside it.
local function dockingGuide(parent,id,water,cf)
	local bay=model(parent,id.."_"..water,true)
	bay:SetAttribute("PlotId",id);bay:SetAttribute("WaterType",water)
	bay:SetAttribute("DockPose",cf);bay:SetAttribute("TT_DockingGuide",true)
	local color=water=="Freshwater" and "Mint" or "CyanLight"
	local options={Material=Enum.Material.Neon,Transparency=.28,Shadow=false}
	for _,x in ipairs({-7.35,7.35}) do
		block(bay,"ApproachRail",cf,x,-4.85,0,.17,.11,20.6,color,options)
	end
	block(bay,"StopLine",cf,0,-4.85,9.8,14.8,.11,.17,color,options)
	for _,side in ipairs({-1,1}) do
		shape(bay,"EntryChevron",cf*CFrame.new(side*1.26,-4.85,-11.05)*CFrame.Angles(0,math.rad(side*52),0),
			v(.16,.11,3.15),color,options)
	end
	local plate=shape(bay,"DockNumber",cf*CFrame.new(8.25,-2.7,7),v(3.2,1.25,.13),
		water=="Freshwater" and "DeepTeal" or "Blue",{Shadow=false,Transparency=.15})
	label(plate,"PLOT "..string.sub(id,5).."\n"..(water=="Freshwater" and "FRESH DOCK" or "SALT DOCK"),Enum.NormalId.Front,28)
	return bay
end

-- Code-native collision/bed/surface facets. Each part exposes its actual
-- planar top polygon and face, so the optics controller never assumes an
-- axis-aligned water rectangle. No imported placeholder is passed as a
-- radial terrain mesh. WedgePart triangles are right prisms (local ±X
-- faces); the top face lies on the provided vertices exactly.
local function facetsAttrs(p,points,top,bottom,kind,water)
 p:SetAttribute("TT_SurfaceVertexCount",#points)
 for i,q in ipairs(points)do p:SetAttribute("TT_SurfaceV"..i,q)end
 p:SetAttribute("TT_SurfaceTopFace",top);p:SetAttribute("TT_SurfaceBottomFace",bottom)
 if kind=="Floor"then
  p:SetAttribute("TT_V12RadialFloor",true);p:SetAttribute("TT_RadialNativeFloor",true)
  p:SetAttribute("TT_WorldCollisionProxy",true)
 elseif kind=="Water"then
  p:SetAttribute("TT_RadialWaterTile",true);p:SetAttribute("WaterType",water)
 elseif kind=="Land"then
  p:SetAttribute("TT_V12LandFoundation",true);p:SetAttribute("TT_WorldCollisionProxy",true)
 end
end
local function facetOptions(kind,water,class)
 return {ClassName=class,Collide=kind~="Water",Query=kind~="Water",Shadow=kind~="Water",
  Transparency=if kind=="Water"then (if water=="Saltwater"then .38 else .40)else 0}
end
local function nextFacet(parent,kind)
 local index=(parent:GetAttribute("TT_FacetCount")or 0)+1;parent:SetAttribute("TT_FacetCount",index)
 if kind=="Water"then return "WaterSurface_"..string.format("%03d",index)end
 return kind.."Facet_"..string.format("%04d",index)
end
local function planePart(parent,a,b,c,d,hue,thickness,kind,water)
 local ab,ad=b-a,d-a
 if ab.Magnitude<.05 or ad.Magnitude<.05 then return nil end
 local right,back=ab.Unit,ad.Unit
 if math.abs(right:Dot(back))>1e-4 or (a+c-b-d).Magnitude>.001 then return nil end
 local up=back:Cross(right).Unit
 if up.Y<0 then right=-right;up=-up end
 local cf=CFrame.fromMatrix((a+c)*.5-up*thickness*.5,right,up,back)
 local p=shape(parent,nextFacet(parent,kind),cf,v(ab.Magnitude,thickness,ad.Magnitude),hue,facetOptions(kind,water))
 facetsAttrs(p,{a,b,c,d},"Top","Bottom",kind,water);return p
end
local function rightFacet(parent,a,b,c,hue,thickness,kind,water)
 -- b is the right-angle point. The local wedge vertices on either side
 -- are (-Y,+Z), (+Y,+Z), (-Y,-Z); rotate its extruded X axis into the
 -- upward-facing normal, then lower it half a thickness.
 local ab,bc=a-b,c-b
 local height,length=ab.Magnitude,bc.Magnitude
 if height<.05 or length<.05 then return nil end
 local up,back=ab.Unit,-bc.Unit
 if math.abs(up:Dot(back))>1e-4 then return nil end
 local right=up:Cross(back).Unit
 local positive=right.Y>0;local normal=if positive then right else -right
 local cf=CFrame.fromMatrix(b+(ab+bc)*.5-normal*thickness*.5,right,up,back)
 local p=shape(parent,nextFacet(parent,kind),cf,v(thickness,height,length),hue,facetOptions(kind,water,"WedgePart"))
 facetsAttrs(p,{a,b,c},positive and "Right"or "Left",positive and "Left"or "Right",kind,water)
 return p
end
local function triangle(parent,a,b,c,hue,thickness,kind,water)
 -- Longest edge as hypotenuse. Split at its perpendicular projection;
 -- this yields two nonoverlapping right triangles with a common seam.
 local ab,ac,bc=(b-a).Magnitude,(c-a).Magnitude,(c-b).Magnitude
 if ab>=ac and ab>=bc then a,b,c=c,a,b
 elseif ac>=ab and ac>=bc then a,b,c=b,a,c end
 local edge=c-b;local len=edge.Magnitude;if len<.05 then return end
 local foot=b+edge*math.clamp((a-b):Dot(edge)/(len*len),0,1)
 if (a-foot).Magnitude<.05 then return end
 rightFacet(parent,a,foot,b,hue,thickness,kind,water)
 rightFacet(parent,a,foot,c,hue,thickness,kind,water)
end
local function quad(parent,a,b,c,d,hue,thickness,kind,water,diagonal)
 if planePart(parent,a,b,c,d,hue,thickness,kind,water)then return end
 if diagonal then
  triangle(parent,a,b,c,hue,thickness,kind,water);triangle(parent,a,c,d,hue,thickness,kind,water)
 else
  triangle(parent,a,b,d,hue,thickness,kind,water);triangle(parent,b,c,d,hue,thickness,kind,water)
 end
end
local function floorHue(r)
 return if r>=405 then "SeabedDeep"elseif r>=285 then "SeabedRootmaze"else "SeabedShelf"
end
local function buildRadialBed(habitats)
 local bed=folder(habitats,"RadialSeabed");local radial=Config.Radial
 -- Inscribed angular sectors. The radial slope is monotone, so chord
 -- interpolation lies no higher than the analytic bed. At 64 divisions
 -- the 580-stud outer chord error is <.175 studs; the steepest occupied
 -- ramp's vertical discrepancy is <.25. Native apron/cove use exact
 -- canonical piecewise planar cells, not the old broad rectangular floors.
 local half=math.pi/(2*radial.Segments);local co,si=math.cos(half),math.sin(half)
 local knots=radial.FloorKnots
 -- A flat stratum is a shared inscribed half-disc below any upper beds.
 -- Merge across angular seams into 32 exact horizontal trapezoid strips;
 -- its hidden inner underfill is below the visible shallower floor, not
 -- another rectangle outside the basin. This halves flat-bed instances.
 for j=2,#knots do
  local inner,outer=knots[j-1],knots[j]
  if inner.Y==outer.Y then
   local radius,y=outer.Radius,outer.Y;local hue=floorHue((inner.Radius+radius)*.5)
   for i=1,radial.Segments/2 do
    local a0,a1=(i-1)*2*half,i*2*half
    local z0,z1=radius*math.sin(a0),radius*math.sin(a1)
    local w0,w1=radius*math.cos(a0),radius*math.cos(a1)
    local a,b,c,d=v(-w1,y,z0),v(w1,y,z0),v(w1,y,z1),v(-w1,y,z1)
    local left,right=v(-w0,y,z0),v(w0,y,z0)
    if w1>.05 then planePart(bed,a,b,c,d,hue,1,"Floor")end
    rightFacet(bed,d,a,left,hue,1,"Floor");rightFacet(bed,c,b,right,hue,1,"Floor")
   end
  end
 end
 for i=1,radial.Segments do
  local theta=(i-.5)*2*half
  local axis=v(math.cos(theta),0,math.sin(theta));local tangent=v(-math.sin(theta),0,math.cos(theta))
  for j=2,#knots do
   local inner,outer=knots[j-1],knots[j]
   if inner.Y~=outer.Y then
    local r0,r1=inner.Radius,outer.Radius;local w0,w1=r0*si,r1*si
    local c0=axis*(r0*co)+v(0,inner.Y,0);local c1=axis*(r1*co)+v(0,outer.Y,0)
    local a,b=c0-tangent*w0,c0+tangent*w0
    local d,c=c1-tangent*w0,c1+tangent*w0
    local left,right=c1-tangent*w1,c1+tangent*w1
    local hue=floorHue((r0+r1)*.5)
    if w0>.05 then planePart(bed,a,b,c,d,hue,1,"Floor")end
    rightFacet(bed,a,d,left,hue,1,"Floor");rightFacet(bed,b,c,right,hue,1,"Floor")
   end
  end
 end
 for _,cell in ipairs(radial.NorthFloorCells)do
  quad(bed,cell.A,cell.B,cell.C,cell.D,"SeabedShelf",1,"Floor",nil,cell.AC)
 end
 for _,cell in ipairs(radial.SaltFloorCells)do
  quad(bed,cell.A,cell.B,cell.C,cell.D,"SeabedSalt",1,"Floor",nil,cell.AC)
 end
 bed:SetAttribute("TT_RadialNativeGeometry",true)
 return bed
end
local function buildIslandFoundation(world)
 local island=world:FindFirstChild("HomeIsland")
 if not island then return end
 local foundation=folder(island,"SubmergedFoundation")
 local y=.20;local bottom=Config.Radial.FloorKnots[1].Y;local h=y-bottom
 local core=Config.IslandCollisionFootprint
 local a,b,c,d=v(core.MinX,y,core.MinZ),v(core.MaxX,y,core.MinZ),v(core.MaxX,y,core.MaxZ),v(core.MinX,y,core.MaxZ)
 planePart(foundation,a,b,c,d,"Sand",h,"Land")
 local points=Config.ShorePolygon();local center=v(0,y,0)
 for i,p in ipairs(points)do
  local q=points[i%#points+1]
  triangle(foundation,center,v(p.X,y,p.Z),v(q.X,y,q.Z),"Sand",h,"Land")
 end
end
local function clipPoly(poly,axis,limit,keepGreater)
 local out={};if #poly==0 then return out end
 local function coordinate(p)return if axis=="X"then p.X else p.Z end
 local function inside(p)local k=coordinate(p);return if keepGreater then k>=limit-1e-7 else k<=limit+1e-7 end
 local a=poly[#poly]
 for _,b in ipairs(poly)do
  local ai,bi=inside(a),inside(b)
  if ai~=bi then
   local aa,bb=coordinate(a),coordinate(b)
   if math.abs(bb-aa)>1e-8 then out[#out+1]=a+(b-a)*math.clamp((limit-aa)/(bb-aa),0,1)end
  end
  if bi then out[#out+1]=b end;a=b
 end
 local unique={}
 for _,p in ipairs(out)do if #unique==0 or (p-unique[#unique]).Magnitude>1e-5 then unique[#unique+1]=p end end
 if #unique>1 and (unique[1]-unique[#unique]).Magnitude<=1e-5 then table.remove(unique)end
 return unique
end
local function surfaceGrid(parent,x0,x1,z0,z1,clip,water)
 local hue=water=="Saltwater"and "Blue"or "Aqua"
 -- Local event tint/texture phase cannot paint one 1,000-stud slab.
 -- Fixed 80-stud cells, actual clipped boundary wedges only; all face
 -- coordinates are world-space and the top waterline is exactly Y=0.
 local width=80
 for x=x0,x1-.001,width do for z=z0,z1-.001,width do
  local xx,zz=math.min(x+width,x1),math.min(z+width,z1)
  local a,b,c,d=v(x,0,z),v(xx,0,z),v(xx,0,zz),v(x,0,zz)
  local p=if clip then clipPoly(clipPoly(clipPoly(clipPoly(clip,"X",x,true),"X",xx,false),"Z",z,true),"Z",zz,false)else {a,b,c,d}
  if #p>=3 then
   local area=0;for i,q in ipairs(p)do local n=p[i%#p+1];area+=q.X*n.Z-q.Z*n.X end
   if math.abs(area)>.005 then
    if #p==4 and planePart(parent,p[1],p[2],p[3],p[4],hue,.05,"Water",water)then continue end
    for i=2,#p-1 do triangle(parent,p[1],p[i],p[i+1],hue,.05,"Water",water)end
   end
  end
 end end
end
local function buildWaterSurfaces(world)
 local surfaces=folder(world,"WaterSurfaces");local radial=Config.Radial
 local polygon={}
 for i=0,radial.Segments do
  local a=i*math.pi/radial.Segments
  polygon[#polygon+1]=v(radial.OuterRadius*math.cos(a),0,radial.OuterRadius*math.sin(a))
 end
 surfaceGrid(surfaces,-radial.OuterRadius,radial.OuterRadius,0,radial.OuterRadius,polygon,"Freshwater")
 local apron=radial.NorthApron
 surfaceGrid(surfaces,apron.MinX,apron.MaxX,apron.MinZ,apron.MaxZ,nil,"Freshwater")
 local salt=Config.Regions.Saltwater
 surfaceGrid(surfaces,salt.MinX,salt.MaxX,salt.MinZ,salt.MaxZ,nil,"Saltwater")
 return surfaces
end

local function seabedAndGate(ctx,world)
	local habitats=model(world,"Habitats",false)
	-- All actual zone geometry is derived from shared radial facets.
	for _,zone in ipairs(Config.Zones)do
		local z=model(habitats,zone.Id,true);z:SetAttribute("ZoneId",zone.Id);z:SetAttribute("WaterType",zone.WaterType)
	end
	local bed=buildRadialBed(habitats)
	assert(#bed:GetChildren()>=Config.Radial.Segments*2,"missing native radial bed")
	world:SetAttribute("RadialBedFacetCount",#bed:GetChildren())
	world:SetAttribute("RadialBedSource","CodeNativeCanonical")
	buildIslandFoundation(world)
	for _,site in ipairs(Config.HabitatSites) do
		local z=habitats:FindFirstChild(site.ZoneId) or habitats
		local prop=model(z,site.Id,true)
		local cf=CFrame.new(site.Position)*CFrame.Angles(0,math.rad(site.Yaw),0)
		artOrFallback(ctx,prop,site.Template,cf,site.Scale,function(a) fallbackHabitat(a,site,cf) end)
		-- Deliberately simple solid proxies preserve authored open arch lanes.
		local s=site.Scale;local templateName=tostring(site.Template)
		if site.Decorative~=true and (templateName:find("Arch",1,true)~=nil or templateName=="Habitat_RootOverhang_A") then
			local wide=templateName=="Habitat_GrottoArch_A" and 8 or ((templateName=="Habitat_FreshRootArch_A" or templateName=="Habitat_RootOverhang_A") and 6 or 5.5)
			local tall=templateName=="Habitat_GrottoArch_A" and 12 or (templateName=="Habitat_FreshRootArch_A" and 9 or 8)
			for _,dir in ipairs({-1,1}) do proxy(prop,"ArchLeg",cf*CFrame.new(dir*wide*s,tall*.46*s,0),v(3.2*s,tall*.92*s,3.7*s)) end
			proxy(prop,"ArchTop",cf*CFrame.new(0,tall*s,0),v((wide*2+1)*s,2.2*s,3.6*s))
		elseif site.Template=="Habitat_FreshLog_A" then proxy(prop,"LogCollision",cf*CFrame.new(0,1.1*s,0),v(12*s,2.1*s,2.3*s))
		elseif site.Template=="Habitat_FreshBoulder_A" or site.Template=="Habitat_ReefHead_A" then proxy(prop,"RockCollision",cf*CFrame.new(0,1.15*s,0),v(7.9*s,2.3*s,5.3*s))
		end
	end
	local gates=model(world,"WaterGate",true)
	local g=Config.Gate
	local gateCF=CFrame.new(g.Center.X,g.ArtFloorY,g.Center.Z);local gs=g.ArtScale
	artOrFallback(ctx,gates,"SaltglassGateArch",gateCF,gs,function(a)
		for _,x in ipairs({-15,15}) do block(a,"GatePost",gateCF,x*gs,8.6*gs,0,3.9*gs,16.2*gs,4.5*gs,"DeepTeal") end
		block(a,"GateTop",gateCF,0,17.3*gs,0,33.3*gs,2.05*gs,5.1*gs,"Pearl")
		sign(a,"SaltglassSign",gateCF*CFrame.new(0,17.43*gs,-2.67*gs),v(15.5*gs,1.32*gs,.3*gs),"SALTGLASS REACH","Blue")
	end)
	-- The source art's pillar centers are x±15 and visual gap approx 26.1 studs;
	-- open gameplay interval remains separately validated by WorldConfig and
	-- actual sweep collision. No invisible unrelated denial can kill a sub.
	for _,x in ipairs({-15,15}) do proxy(gates,"GatePillar",gateCF*CFrame.new(x*gs,8.3*gs,0),v(3.9*gs,16.6*gs,4.5*gs)) end
	proxy(gates,"GateLintel",gateCF*CFrame.new(0,17.3*gs,0),v(33.3*gs,2.0*gs,5.1*gs))
	-- Natural solid separating rock shelves outside opening; geometry and region test agree.
	local boundaryZ=g.BoundaryZ
	for _,side in ipairs(g.WallSpans) do
		local lo,hi=side.MinX,side.MaxX
		proxy(gates,"SalinityBoundaryCollision",CFrame.new((lo+hi)/2,-42,boundaryZ),v(hi-lo,84,9))
	end
	-- The gate is set into a visible sculpted rocky channel, not an endless opaque flat wall.
	for _,x in ipairs({160,174,191,205,265,282,300,320,340,360,380,402,417}) do
		for _,depth in ipairs({-30,-14}) do
			local cf=CFrame.new(x,depth,boundaryZ+(depth==-30 and 3 or -2))*CFrame.Angles(0,math.rad(x%90),0)
			local cliff=model(gates,"ChannelRock_"..x.."_"..depth,true)
			artOrFallback(ctx,cliff,"Habitat_FreshBoulder_A",cf,3.1,function(a)
				fallbackHabitat(a,{Template="Habitat_FreshBoulder_A",Scale=3.1},cf)
			end)
		end
	end
	local surfaces=buildWaterSurfaces(world)
	assert(#surfaces:GetChildren()>2,"missing native radial surface")
	world:SetAttribute("RadialSurfaceFacetCount",#surfaces:GetChildren())
	world:SetAttribute("RadialGeometryReady",true)
end

function Builder.Build(parent,options)
	assert(parent~=nil,"World parent required")
	local existing=parent:FindFirstChild(Config.WorldModelName)
	if existing and live[existing] then return existing end
	-- Never delete an imported/manual object with the same name; explicit ownership.
	if existing then return nil,"WorldNameOccupied" end
	local registry=findRegistry(options);local allowFallback=options and options.allowFallback==true
	local catalog=findCatalog(options)
 local constructionRuntime=options and options.constructionRuntime
 if constructionRuntime then
  local ok,ready=pcall(constructionRuntime.IsReady,constructionRuntime)
  if not ok or ready~=true then return nil,"ConstructionWorldUnavailable"end
 end
	local valid,missing=Builder.ValidateTemplates(registry)
	if not valid and not allowFallback then return nil,"WorldAssetsMissing:"..table.concat(missing,",") end
	if not catalog and not allowFallback then return nil,"AquariumCatalogMissing" end
	local world=model(parent,Config.WorldModelName,false)
	world:SetAttribute("TT_OverhaulWorld",true);world:SetAttribute("WorldVersion",Config.Version)
	local ctx={registry=registry,catalog=catalog,allowFallback=allowFallback,imported=0,fallback=0,plots={},visualKinds={},constructionRuntime=constructionRuntime}
	world:SetAttribute("QAVisualFallback",allowFallback==true)
	local ok,buildError=pcall(function()
	live[world]=ctx
	island(ctx,world)
	local plots=folder(world,"Plots")
	local launches=folder(world,"Launches");local saltLaunches=folder(world,"SaltLaunches");local spawns=folder(world,"PlotSpawns")
	local dockGuides=folder(world,"DockingGuides")
	for i=1,Config.MaxPlots do
		local id=string.format("Plot%02d",i);local slot=Config.PlotCenters[id]
		local entry=plotBase(ctx,slot,plots);ctx.plots[id]=entry
		local fresh=Config.Launches[id];local salt=Config.SaltLaunches[id]
		local freshPose=CFrame.lookAt(fresh.Position,fresh.Position+fresh.Forward)
		local saltPose=CFrame.lookAt(salt.Position,salt.Position+salt.Forward)
		marker(launches,id,freshPose,{PlotId=id,WaterType="Freshwater"})
		marker(saltLaunches,id,saltPose,{PlotId=id,WaterType="Saltwater"})
		dockingGuide(dockGuides,id,"Freshwater",freshPose);dockingGuide(dockGuides,id,"Saltwater",saltPose)
		marker(spawns,id,entry.cf*CFrame.new(0,3.16,-36.1),{PlotId=id})
	end
	marker(world,"BoardingPoint",CFrame.new(Config.BoardingPoint));marker(world,"BoardingExit",CFrame.new(Config.BoardingExit))
	marker(world,"ResearchPoint",CFrame.new(Config.ResearchPoint));marker(world,"ServicesPoint",CFrame.new(Config.ServicesPoint))
	marker(world,"DeepSurveyPoint",CFrame.new(Config.DeepSurveyPoint));marker(world,"SaltSurveyPoint",CFrame.new(Config.SaltSurveyPoint));marker(world,"MiremawAnchor",CFrame.new(Config.MiremawAnchor))
	seabedAndGate(ctx,world)
	end)
	if not ok then live[world]=nil;world:Destroy();return nil,"WorldBuildFailed:"..tostring(buildError) end
	world:SetAttribute("AuthoredVisualCount",ctx.imported);world:SetAttribute("NativeFallbackCount",ctx.fallback)
	return world
end

-- Avoid marking unchanged replicated display fields dirty on independent
-- economy revisions. Actual topology/owner/generation checks are unchanged.
local function setAttributeIfChanged(x,k,value)
 if x:GetAttribute(k)~=value then x:SetAttribute(k,value)end
end
-- Keep the legacy one-specimen fields for older presentation fixtures,
-- visitor reactions and a bounded readable featured preview. Multi-fish
-- renderers use the complete sanitized, server-derived roster.
local function applyTankDisplay(tank,row,catalog)
 local entries={}
 if type(row)=="table"then
  if type(row.Specimens)=="table"and row.Specimen==nil then entries=row.Specimens
  elseif type(row.Specimen)=="table"and row.Specimens==nil then entries={row.Specimen}end
 end
 local occupancy=catalog and catalog.Occupancy
 local roster=occupancy and occupancy.EncodeDisplay(entries)
 local specimen=entries[1]
 for _,entry in ipairs(entries)do if entry.Featured==true then specimen=entry;break end end
 setAttributeIfChanged(tank,"TT_ExhibitRoster",roster)
 setAttributeIfChanged(tank,"TankFishCount",type(row)=="table"and row.FishCount or nil)
 setAttributeIfChanged(tank,"TankUsedUnits",type(row)=="table"and row.UsedUnits or nil)
 setAttributeIfChanged(tank,"TankCapacity",type(row)=="table"and row.Capacity or nil)
 setAttributeIfChanged(tank,"SpecimenSpeciesId",type(specimen)=="table"and tostring(specimen.SpeciesId)or nil)
 setAttributeIfChanged(tank,"SpecimenSizeClass",type(specimen)=="table"and tostring(specimen.SizeClass or "Standard")or nil)
 setAttributeIfChanged(tank,"SpecimenCount",type(specimen)=="table"and math.clamp(tonumber(specimen.Count)or 1,1,25)or nil)
 setAttributeIfChanged(tank,"SpecimenFeatured",type(specimen)=="table"and specimen.Featured==true or false)
 setAttributeIfChanged(tank,"TreatActive",type(specimen)=="table"and specimen.TreatActive==true or false)
 setAttributeIfChanged(tank,"TreatEndsAt",type(specimen)=="table"and tonumber(specimen.TreatEndsAt)or nil)
end
-- A native callback receives detached immutable confirmed display state.
-- In particular, accidental writes to a nested PublicTanks map cannot
-- change the original durable server projection after a yielding callback.
local function frozenDisplayCopy(value)
 if type(value)~="table"then return value end
 local out={};for k,v in pairs(value)do out[k]=frozenDisplayCopy(v)end
 return table.freeze(out)
end
local function setPropertyIfChanged(x,k,value)
 if x[k]~=value then x[k]=value end
end
local function buildDecoration(ctx,entry,record,m)
	local d=record.Data
	local cf=entry.cf*CFrame.new(record.Room.Center+record.Socket.Position)*CFrame.Angles(0,math.rad(d.Rotation),0)
	-- Only exact authored matching known decoration keys; unsupported style remains visual-only procedural plant.
	local keys={RiverPlant="Decor_RiverPlant",ReefCoral="Decor_ReefCoral",ViewingBench="Decor_ViewingBench",GlowLamp="Decor_GlowLamp"}
	local key=keys[d.DecorId]
	if key then artOrFallback(ctx,m,key,cf,1,function(a)
		if d.DecorId=="RiverPlant" then addPlant(a,cf,.75)
		elseif d.DecorId=="ReefCoral" then
			block(a,"CoralStand",cf,0,.16,0,1.55,.32,1.55,"Navy")
			for i=1,4 do shape(a,"CoralStem",cf*CFrame.new((i-2.5)*.30,.78,0)*CFrame.Angles(0,0,(i-2.5)*.25),v(.3,1.05,.32),"Coral",{Shape=Enum.PartType.Ball}) end
		elseif d.DecorId=="ViewingBench" then
			block(a,"ViewingSeat",cf,0,.64,0,1.96,.16,.80,"Timber");block(a,"ViewingBack",cf,0,.98,.39,1.94,.60,.16,"Pearl")
			for _,x in ipairs({-.62,.62}) do block(a,"ViewingLeg",cf,x,.30,0,.24,.6,.55,"DeepTeal") end
		elseif d.DecorId=="GlowLamp" then
			block(a,"LampPedestal",cf,0,.38,0,1.18,.76,1.18,"Navy")
			shape(a,"GlowGlobe",cf*CFrame.new(0,1.50,0),v(1.14,1.08,1.14),"CyanLight",{Shape=Enum.PartType.Ball,Material=Enum.Material.Neon})
		end
	end) end
end
-- Count current live authored/fallback visual groups, not historic clones.
local function destroyPlotVisual(ctx,root)
	local nodes=root:GetDescendants();nodes[#nodes+1]=root
	for _,node in ipairs(nodes)do
		local authored=ctx.visualKinds[node]
		if authored==true then ctx.imported-=1 elseif authored==false then ctx.fallback-=1 end
		ctx.visualKinds[node]=nil
	end
	root:Destroy()
end
local function closeExpiredPresentation(entry,generation,catalog)
	entry.minGeneration=generation
	setAttributeIfChanged(entry.model,"Occupied",false)
	setAttributeIfChanged(entry.model,"OwnerUserId",0)
	setAttributeIfChanged(entry.model,"VisitorTarget",0)
	setAttributeIfChanged(entry.model,"VisitorsPerMin",0)
	setAttributeIfChanged(entry.model,"Prestige",0)
	setPropertyIfChanged(entry.namelabel,"Text",entry.model.Name.." • AVAILABLE")
	for _,rm in pairs(entry.roomModels)do
		for _,tid in ipairs(Config.Rooms[rm.Name].Tanks)do
			local tank=rm:FindFirstChild(tid);if tank then applyTankDisplay(tank,nil,catalog)end
		end
	end
end
function Builder.SetPlotState(world,dto)
	-- ONLY server-authoritative AquariumService:GetPublicPlot DTO is supplied by central bootstrap.
	-- No external client handler invokes this method.
	local ctx=live[world];if not ctx or type(dto)~="table" then return false,"WorldNotReady" end
	-- The old static free-starter builder must never materialize a modular
	-- paid plot. Native granular construction has its own verified renderer.
	if dto.GranularConstruction==true or ctx.constructionRuntime then return false,"GranularConstructionRendererRequired"end
	local entry=ctx.plots[dto.PlotId];if not entry then return false,"UnknownPlot" end
	local generation=tonumber(dto.Generation);local revision=tonumber(dto.Revision) or (dto.Occupied~=true and 0 or nil)
	if not generation or not revision or generation%1~=0 or revision%1~=0 or generation<0 or revision<0 then return false,"InvalidRevision" end
	if generation<(entry.minGeneration or entry.generation) or (generation==entry.generation and revision<entry.revision) then return false,"StalePlotState" end
	local owner=tonumber(dto.OwnerUserId) or 0
	local occupied=dto.Occupied==true and owner>0
	local oldOwner=entry.model:GetAttribute("OwnerUserId")
	if generation==entry.generation and oldOwner~=0 and oldOwner~=owner then return false,"OwnerGenerationMismatch" end
	if generation==entry.generation and revision==entry.revision then return true,"Unchanged" end
	local newGeneration=generation~=entry.generation
	if newGeneration then closeExpiredPresentation(entry,generation,ctx.catalog)end
	local rooms={StarterHall=true}
	if occupied and type(dto.Rooms)=="table" then
		for rid,value in pairs(dto.Rooms) do if value==true and Config.Rooms[rid]~=nil then rooms[rid]=true end end
	end
	local valid={}
	if occupied and type(dto.Decorations)=="table" then
		for _,rid in ipairs(Config.RoomOrder) do
			if rooms[rid] then
				for _,socket in ipairs(Config.DecorationSockets(rid)) do
					local d=dto.Decorations[socket.Id]
					if type(d)=="table" and type(d.DecorId)=="string" and (d.Rotation==0 or d.Rotation==90 or d.Rotation==180 or d.Rotation==270) then
						valid[socket.Id]={Data=d,Socket=socket,Room=Config.Rooms[rid]}
					end
				end
			end
		end
	end
	-- All authored art work is staged off-world. A lost/uncloneable template
	-- cannot delete the old room or prematurely acknowledge a revision.
	local stage=nil
	local stagedEntry={cf=entry.cf}
	local function stageRoot()
		if not stage then stage=folder(nil,"PendingPlotVisuals");stagedEntry.rooms=stage end
		return stage
	end
	local replacingRooms,replacingTanks,replacingDecor={},{},{}
	local imported,fallback=ctx.imported,ctx.fallback
	local prepared,prepareError=pcall(function()
		for _,rid in ipairs(Config.RoomOrder) do
			local unlocked=rooms[rid]==true
			local old=entry.roomModels[rid]
			local rm=old
			if newGeneration or not old or old.Parent~=entry.rooms or entry.activeRooms[rid]~=unlocked then
				stageRoot();rm=spawnRoom(ctx,stagedEntry,rid,unlocked)
				replacingRooms[rid]=rm
			end
			if unlocked then
				for _,tid in ipairs(Config.Rooms[rid].Tanks)do
					if Config.Tanks[tid].Optional==true then
						local want=occupied and type(dto.Tanks)=="table" and type(dto.Tanks[tid])=="table"
						local tank=rm:FindFirstChild(tid);local pad=rm:FindFirstChild("OptionalTankPad_"..tid)
						if (want and not tank) or (not want and (tank or not pad)) then
							local roomCF=entry.cf*CFrame.new(Config.Rooms[rid].Center)
							local nextModel=if want then buildTank(ctx,stageRoot(),tid,roomCF)else optionalPad(ctx,stageRoot(),tid,roomCF)
							table.insert(replacingTanks,{Room=rm,Model=nextModel,OldTank=tank,OldPad=pad})
						end
					end
				end
			end
		end
		for id,record in pairs(valid) do
			local old=entry.decorModels[id];local d=record.Data
			if newGeneration or not old or old.Model.Parent~=entry.decor or old.Id~=d.DecorId or old.Rotation~=d.Rotation then
				local m=model(stageRoot(),id,true)
				buildDecoration(ctx,entry,record,m)
				replacingDecor[id]={Id=d.DecorId,Rotation=d.Rotation,Model=m}
			end
		end
	end)
	if not prepared then
		if stage then destroyPlotVisual(ctx,stage)end;ctx.imported,ctx.fallback=imported,fallback
		return false,"PlotVisualPreparationFailed:"..tostring(prepareError)
	end
	if newGeneration then
		for _,d in pairs(entry.decorModels)do destroyPlotVisual(ctx,d.Model)end;entry.decorModels={}
		for _,rm in pairs(entry.roomModels) do destroyPlotVisual(ctx,rm) end
		entry.roomModels={};entry.activeRooms={}
	end
	local topologyChanged=next(replacingRooms)~=nil
	for _,rid in ipairs(Config.RoomOrder)do
		local fresh=replacingRooms[rid]
		if fresh then
			local prior=entry.roomModels[rid];if prior then destroyPlotVisual(ctx,prior)end
			fresh.Parent=entry.rooms;entry.roomModels[rid]=fresh
		end
		entry.activeRooms[rid]=rooms[rid]==true
	end
	for _,change in ipairs(replacingTanks)do
		if change.OldTank then destroyPlotVisual(ctx,change.OldTank)end
		if change.OldPad then destroyPlotVisual(ctx,change.OldPad)end
		change.Model.Parent=change.Room
	end
	if topologyChanged then entry.locksDirty=true end
	for _,rid in ipairs(Config.RoomOrder) do
		local rm=entry.roomModels[rid]
		if entry.activeRooms[rid] then
			for _,tid in ipairs(Config.Rooms[rid].Tanks) do
				local tank=rm:FindFirstChild(tid);local t=occupied and type(dto.Tanks)=="table" and dto.Tanks[tid] or nil
				if tank then
					if Config.Tanks[tid].SelectableWater==true and type(t)=="table" and (t.WaterType=="Freshwater" or t.WaterType=="Saltwater") then
						setAttributeIfChanged(tank,"WaterType",t.WaterType)
						local plaque=tank:FindFirstChild("WaterTypePlaque");local g=plaque and plaque:FindFirstChild("TT_Sign");local txt=g and g:FindFirstChild("Text")
						if plaque then setPropertyIfChanged(plaque,"Color",rgb(t.WaterType=="Saltwater" and "Blue" or "DeepTeal")) end
						if txt and txt:IsA("TextLabel") then setPropertyIfChanged(txt,"Text","DEEP "..string.upper(t.WaterType)) end
					end
					applyTankDisplay(tank,t,ctx.catalog)
				end
			end
		end
	end
	-- Staged replacements cannot erase still-valid decorations on a failed import.
	for id,record in pairs(entry.decorModels)do
		if not valid[id] or replacingDecor[id] then destroyPlotVisual(ctx,record.Model);entry.decorModels[id]=nil end
	end
	for id,record in pairs(replacingDecor)do record.Model.Parent=entry.decor;entry.decorModels[id]=record end
	if stage then stage:Destroy()end
	if entry.locksDirty then updateLocks(ctx,entry,entry.activeRooms);entry.locksDirty=nil end
	setAttributeIfChanged(entry.model,"OwnerUserId",occupied and owner or 0)
	setAttributeIfChanged(entry.model,"PlotGeneration",generation);setAttributeIfChanged(entry.model,"PlotRevision",revision);setAttributeIfChanged(entry.model,"Occupied",occupied)
	setAttributeIfChanged(entry.model,"VisitorTarget",occupied and math.clamp(math.floor(tonumber(dto.VisibleVisitorTarget) or 0),0,8) or 0)
	setAttributeIfChanged(entry.model,"VisitorsPerMin",occupied and math.max(0,tonumber(dto.VisitorsPerMin) or 0) or 0)
	setAttributeIfChanged(entry.model,"Prestige",occupied and math.max(0,tonumber(dto.Prestige) or 0) or 0)
	-- Name is already server-filtered by AquariumService public profile pipeline.
	local ownerName=occupied and tostring(dto.Name or "My Aquarium") or "AVAILABLE"
	setPropertyIfChanged(entry.namelabel,"Text",dto.PlotId.." • "..string.sub(ownerName,1,42))
	setAttributeIfChanged(world,"AuthoredVisualCount",ctx.imported);setAttributeIfChanged(world,"NativeFallbackCount",ctx.fallback)
	entry.generation=generation;entry.minGeneration=generation;entry.revision=revision
	return true
end

-- Separate server-only paid renderer. It never calls the legacy free room
-- path; expired or failed native readiness closes public visitors.
function Builder.SetConstructionPlotState(world,dto,state)
 local ctx=live[world];local runtime=ctx and ctx.constructionRuntime
 if not runtime or type(dto)~="table"then return false,"ConstructionWorldUnavailable"end
 local entry=ctx.plots[dto.PlotId];if not entry then return false,"UnknownPlot"end
 local gen,rev=dto.Generation,dto.Revision
 if type(gen)~="number"or gen%1~=0 or gen<entry.generation or type(rev)~="number"or rev%1~=0 or rev<0 or(gen==entry.generation and rev<entry.revision)then return false,"StalePlotState"end
 local plot=entry.model;local occupied=dto.Occupied==true
 if occupied and(type(state)~="table"or dto.GranularConstruction~=true or state.PlotId~=dto.PlotId or state.Generation~=gen or state.OwnerUserId~=dto.OwnerUserId or state.Revision~=rev)then return false,"MissingConstructionState"end
 if gen==entry.generation and plot:GetAttribute("OwnerUserId")~=0 and plot:GetAttribute("OwnerUserId")~=(occupied and state.OwnerUserId or 0)then return false,"OwnerGenerationMismatch"end
 setAttributeIfChanged(plot,"VisitorTarget",0);setAttributeIfChanged(plot,"VisitorsPerMin",0)
 setAttributeIfChanged(plot,"TT_ConstructionInstalled",false)
 if not occupied then
  local ok=runtime:ClearPlot(plot,gen);if not ok then return false,"ConstructionClearFailed"end
 else
  if type(state.Tanks)~="table"or type(state.PrivateTanks)~="table"or type(state.PublicTanks)~="table"then return false,"InvalidConstructionTankState"end
  -- The native geometry adapter receives only public fish details. Private
  -- first-tank fish remain in the exact owner-only accepted profile; neither
  -- nonowner Workspace inspection nor adapter callbacks get their roster.
  local presentation=table.clone(state);presentation.Tanks={}
  for id,row in pairs(state.Tanks)do if type(row)=="table"then
   if state.PublicTanks[id]==true and state.PrivateTanks[id]==true then presentation.Tanks[id]=row
   elseif state.PrivateTanks[id]==true then presentation.Tanks[id]={RoomId=row.RoomId,WaterType=row.WaterType,SizeClass=row.SizeClass}end
  end end
  local ok,why=runtime:InstallPlot(plot,entry.cf,frozenDisplayCopy(presentation));if not ok then return false,why end
  local rooms=plot:FindFirstChild("Rooms")
  if rooms then for _,room in ipairs(rooms:GetChildren())do
   for _,tank in ipairs(room:GetChildren())do
    local id=tank:GetAttribute("TankId")
    if tank:IsA("Model")and type(id)=="string"and Config.Tanks[id]then
     local matched=tank.Name==id and Config.Tanks[id].RoomId==room.Name
     local row=matched and state.PrivateTanks[id]==true and state.Tanks[id]or nil
     setAttributeIfChanged(tank,"TT_ConstructionPrivateTank",row~=nil)
     setAttributeIfChanged(tank,"TT_ConstructionPrivateGeneration",gen)
     setAttributeIfChanged(tank,"TT_ConstructionPrivateRevision",rev)
     if row then setAttributeIfChanged(tank,"WaterType",row.WaterType)end
     local public=state.PublicTanks[id]==true and tank:GetAttribute("TT_ConstructionPublicTank")==true
      and tank:GetAttribute("TT_ConstructionPublicGeneration")==gen and tank:GetAttribute("TT_ConstructionPublicRevision")==rev
     applyTankDisplay(tank,if public then row else nil,ctx.catalog)
    end
   end
  end end
 end
 entry.generation=gen;entry.revision=rev
 setAttributeIfChanged(plot,"OwnerUserId",occupied and state.OwnerUserId or 0)
 setAttributeIfChanged(plot,"PlotGeneration",gen);setAttributeIfChanged(plot,"PlotRevision",rev);setAttributeIfChanged(plot,"Occupied",occupied)
 setAttributeIfChanged(plot,"TT_ConstructionInstalled",occupied)
 setAttributeIfChanged(plot,"Prestige",occupied and math.max(0,tonumber(dto.Prestige)or 0)or 0)
 setPropertyIfChanged(entry.namelabel,"Text",dto.PlotId.." • "..string.sub(occupied and tostring(dto.Name or "My Aquarium")or "AVAILABLE",1,42))
 return true
end
-- A lease temporarily unavailable cannot leave old public visitors active.
function Builder.SuspendConstructionPlot(world,plotId,generation)
 local ctx=live[world];local entry=ctx and ctx.constructionRuntime and ctx.plots[plotId]
 if not entry or generation~=entry.generation then return false end
 setAttributeIfChanged(entry.model,"VisitorTarget",0);setAttributeIfChanged(entry.model,"VisitorsPerMin",0)
 setAttributeIfChanged(entry.model,"TT_ConstructionInstalled",false)
 return true
end
-- Only actual current physical route proof permits visitor rendering.
function Builder.SetConstructionVisitorState(world,dto)
 local ctx=live[world];local entry=ctx and ctx.constructionRuntime and ctx.plots[dto.PlotId]
 if not entry or entry.generation~=dto.Generation or entry.revision~=dto.Revision or entry.model:GetAttribute("OwnerUserId")~=dto.OwnerUserId or entry.model:GetAttribute("TT_ConstructionInstalled")~=true then return false end
 local verified=false
 if dto.Occupied==true and (tonumber(dto.VisibleVisitorTarget)or 0)>0 then
  local ok,value=pcall(ctx.constructionRuntime.IsPublicReady,ctx.constructionRuntime,dto.OwnerUserId,{Generation=dto.Generation,PlotId=dto.PlotId},dto.Revision);verified=ok and value==true
 end
 setAttributeIfChanged(entry.model,"VisitorTarget",if verified then math.clamp(math.floor(tonumber(dto.VisibleVisitorTarget)or 0),0,8)else 0)
 setAttributeIfChanged(entry.model,"VisitorsPerMin",if verified then math.max(0,tonumber(dto.VisitorsPerMin)or 0)else 0)
 return true
end

function Builder.Destroy(world)
	local ctx=live[world];if not ctx then return false end
	live[world]=nil
	if world.Parent then world:Destroy() end
	return true
end

return Builder
