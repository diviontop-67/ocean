--!nonstrict
-- Actual specimen visual only. No server rewards, no authoritative catch/fish target
-- registration. Occupied tank attributes are produced only by AquariumService DTO.
local Rules=require(script.Parent.AquariumExhibitRules)
local Config=require(script.Parent.WorldConfig)
local Frustum=require(script.Parent.VisualFrustum)
local function vrEnabled()return game:GetService("VRService").VREnabled end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local Exhibit={};Exhibit.__index=Exhibit
local KEYS={PEBBLEFIN="Fish_Pebblefin_A",DARTFIN="Fish_Dartfin_A",BRISTLEBACK="Fish_Bristleback_A",NEEDLEFIN="Fish_Needlefin_A",ANCHORJAW="Fish_Anchorjaw_A",GLOWGILL="Fish_Glowgill_A",ZEBRAANGELFISH="Fish_ZebraAngelfish_A",MIREMAW="Creature_Miremaw_A"}
local function templates()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local t=v12 and v12:FindFirstChild("Templates")
	return t and t:FindFirstChild("Creatures")
end
local function motionModule()
	local rs=game:GetService("ReplicatedStorage");local shared=rs:FindFirstChild("SubcaptureShared");local m=shared and shared:FindFirstChild("CreatureMotion")
	if m then local ok,result=pcall(require,m);if ok then return result end end
	return nil
end
local function hash(s)
	local h=19;for i=1,#s do h=(h*131+string.byte(s,i))%100003 end;return h/100003*math.pi*2
end
function Exhibit.new(opts)
	opts=opts or {}
	return setmetatable({mobile=opts.mobile==true,templatesProvider=opts.templatesProvider or templates,motion=opts.motion or motionModule(),
		worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,
		cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,
		now=opts.now or function()return workspace:GetServerTimeNow()end,reducedMotion=opts.reducedMotion or function()return false end,vrProvider=opts.vrProvider or vrEnabled,
		onUpgrade=opts.onUpgrade,onTreat=opts.onTreat,modelOps=opts.modelOps,entries={},seenPlots={},last=.6,accum=0,running=false},Exhibit)
end
local function sourceModel(reg,key,mobile,far)
	if not reg then return nil end
	local variants=(mobile or far) and {key.."_LOD1",key,key.."_LOD2"} or {key,key.."_LOD1",key.."_LOD2"}
	for _,k in ipairs(variants) do local m=reg:FindFirstChild(k);if m and (m:IsA("Model") or m:IsA("MeshPart")) then return m,k end end
	return nil
end
function Exhibit:_ensureRoot()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12AquariumExhibits";self.root.Parent=workspace end
end
function Exhibit:_destroy(tank)
	local e=self.entries[tank];if not e then return end
	for _,f in ipairs(e.Fish) do if f.Motion and self.motion and self.motion.Reset then pcall(self.motion.Reset,f.Motion) end;if f.Model then f.Model:Destroy() end end
	self.entries[tank]=nil
end
function Exhibit:_make(tank,bounds,species,sizeClass,count,distance,plotGeneration)
	local key=KEYS[species];if not key then return nil end
	local reg=self.templatesProvider();local source,variant=sourceModel(reg,key,self.mobile,distance>45)
	if not source then return nil end
	self:_ensureRoot()
	local tankBounds=Vector3.new(tonumber(bounds:GetAttribute("BoundsX")) or 0,tonumber(bounds:GetAttribute("BoundsY")) or 0,tonumber(bounds:GetAttribute("BoundsZ")) or 0)
	local maxFish=species=="MIREMAW" and 1 or math.clamp(count,1,self.mobile and 2 or 3)
	local e={Species=species,SizeClass=sizeClass,Count=count,Generation=plotGeneration,Variant=variant,Fish={},Bounds=bounds,Phase=hash(tank:GetFullName()),Featured=tank:GetAttribute("SpecimenFeatured")==true,TreatActive=tank:GetAttribute("TreatActive")==true,ForcePose=true}
 local visualRadius=tankBounds.Magnitude*.5;local boundKnown=finite(visualRadius)and visualRadius>0
	for i=1,maxFish do
		local m=Instance.new("Model");m.Name=species.."_Aquarium_"..i;source:Clone().Parent=m
		local valid=true
		for _,x in ipairs(m:GetDescendants()) do
			if x:IsA("BasePart") then x.Anchored=true;x.CanTouch=false;x.CanQuery=false;x.CanCollide=false;x.CastShadow=not self.mobile
			elseif x:IsA("Script") or x:IsA("LocalScript") or x:IsA("ModuleScript") then x:Destroy() end
		end
		local function getBounds() if self.modelOps then return self.modelOps.Bounds(m) end;return m:GetBoundingBox() end
		local _,size=getBounds()
		local fit=Rules.Fit(size,tankBounds,species,sizeClass)
		if not fit then valid=false end
		if valid then
			-- All source geometry oriented +X nose. Scale against actual mesh dimensions,
			-- never against the catalog nominal length alone.
			local ok=pcall(function()if self.modelOps then self.modelOps.Scale(m,fit.Scale) else m:ScaleTo(m:GetScale()*fit.Scale) end end)
			if not ok then valid=false end
		end
		if not valid then m:Destroy()
		else
			local box=getBounds();local pivot=self.modelOps and self.modelOps.GetPivot(m) or m:GetPivot();local relative=pivot:ToObjectSpace(box)
			local boundMotion=nil
			if self.motion and self.motion.Bind then local ok,val=pcall(self.motion.Bind,m);if ok then boundMotion=val end end
			m.Parent=self.root;e.Fish[#e.Fish+1]={Model=m,Fit=fit,Relative=relative,Motion=boundMotion,Index=i}
   -- Enclose the complete in-tank route plus actual deformed model reach
   -- measured by CreatureMotion. Unknown imported geometry stays awake.
   local radius=boundMotion and boundMotion.VisualRadius
   if finite(radius)and radius>0 and finite(relative.Position.Magnitude)then
    local orbit=math.sqrt(fit.RadiusX^2+fit.RadiusY^2+fit.RadiusZ^2)
    visualRadius=math.max(visualRadius,orbit+relative.Position.Magnitude+radius)
   else boundKnown=false end
		end
	end
	if #e.Fish==0 then return nil end
	e.VisualRadius=boundKnown and visualRadius or nil
 self.entries[tank]=e;return e
end
function Exhibit:_scan(cp)
	local world=self.worldProvider();local plots=world and world:FindFirstChild("Plots")
	if not plots or math.abs(cp.Y-Config.GroundY)>24 then
		for t in pairs(self.entries) do self:_destroy(t) end;self.seenPlots={};return
	end
	if not self.motion then self.motion=motionModule() end
	local candidates={};local nearPlots={}
	for _,plot in ipairs(plots:GetChildren()) do
		local slot=Config.GetPlot(plot.Name)
		if slot and plot:GetAttribute("Occupied")==true then
			local gd=plot:GetAttribute("PlotGeneration");local rooms=plot:FindFirstChild("Rooms")
			local dist=(cp-slot.Position).Magnitude
			if rooms and dist<(self.mobile and 72 or 99) then
				nearPlots[plot]=true
				local prior=self.seenPlots[plot]
				local observed=prior and prior.Generation==gd and prior.Rooms or nil
				local nowRooms={}
				for _,rid in ipairs(Config.RoomOrder) do
					local rm=rooms:FindFirstChild(rid)
					if rm then
						local unlocked=rm:GetAttribute("Unlocked")==true;nowRooms[rid]=unlocked
						if observed and observed[rid]==false and unlocked and self.onUpgrade and dist<=36 then
							local box=self.modelOps and self.modelOps.Bounds(rm) or rm:GetBoundingBox();pcall(self.onUpgrade,box.Position,rid)
						end
						if unlocked then
							for _,tid in ipairs(Config.Rooms[rid].Tanks) do
								local tank=rm:FindFirstChild(tid);local bounds=tank and tank:FindFirstChild("FishBounds")
								local raw=tank and tank:GetAttribute("SpecimenSpeciesId");local species=type(raw)=="string" and string.upper(raw) or nil
								if species and KEYS[species] and bounds and bounds:IsA("BasePart") then
									local td=(bounds.Position-cp).Magnitude
									if td<=(self.mobile and 59 or 91) then
										candidates[#candidates+1]={Tank=tank,Bounds=bounds,Species=species,Size=tostring(tank:GetAttribute("SpecimenSizeClass") or "Standard"),Count=math.floor(math.clamp(tonumber(tank:GetAttribute("SpecimenCount")) or 1,1,25)),Distance=td,Generation=gd}
									end
								end
							end
						end
					end
				end
				self.seenPlots[plot]={Generation=gd,Rooms=nowRooms}
			end
		end
	end
	for p in pairs(self.seenPlots) do if not nearPlots[p] then self.seenPlots[p]=nil end end
	table.sort(candidates,function(a,b)return a.Distance<b.Distance end)
	local budget=self.mobile and 6 or 12;local used=0;local keep={}
	for _,c in ipairs(candidates) do
		if used>=budget then break end
		local desired=math.min(c.Species=="MIREMAW" and 1 or math.min(c.Count,self.mobile and 2 or 3),budget-used)
		local e=self.entries[c.Tank]
		local desiredCount=math.min(c.Count,desired)
		if e and (e.Species~=c.Species or e.SizeClass~=c.Size or e.Generation~=c.Generation or e.Count~=desiredCount) then self:_destroy(c.Tank);e=nil end
		if not e then e=self:_make(c.Tank,c.Bounds,c.Species,c.Size,desiredCount,c.Distance,c.Generation) end
		if e then keep[c.Tank]=true;used+=#e.Fish;e.Bounds=c.Bounds end
	end
	for t in pairs(self.entries) do if not keep[t] then self:_destroy(t) end end
end
function Exhibit:Update(dt)
	if not self.running then return end
	local cam=self.cameraProvider();if not cam then return end
	dt=math.clamp(tonumber(dt) or 0,0,.15)
	self.last+=dt;self.accum+=dt
	if self.last>=.6 then self.last=0;self:_scan(cam.CFrame.Position) end
	local due=self.accum>=(self.mobile and 1/18 or 1/30)
 if due then self.accum=0 end
 local now=self.now();local reduced=self.reducedMotion()==true
 local ok,vr=pcall(self.vrProvider);local view=Frustum.Capture(cam,if ok then vr else nil)
 for tank,e in pairs(self.entries) do
		if not tank.Parent or not e.Bounds.Parent or string.upper(tostring(tank:GetAttribute("SpecimenSpeciesId") or ""))~=e.Species then self:_destroy(tank)
		else
			local cf=e.Bounds.CFrame
			local treat=tank:GetAttribute("TreatActive")==true and (tonumber(tank:GetAttribute("TreatEndsAt")) or 0)>now
			if treat and not e.TreatActive and self.onTreat then pcall(self.onTreat,cf.Position) end
			e.TreatActive=treat
   -- Treatment callbacks and actual tank/occupancy/stream-out checks
   -- above always run; only pose/motion work may sleep. Apex remains
   -- fully animated regardless of camera (large silhouette, centerpiece).
   local asleep=e.Species~="MIREMAW"and not e.ForcePose and Frustum.CanSleep(view,cf.Position,e.VisualRadius,e.LastRenderedCenter,e.VisualRadius)
   if not asleep and (due or e.ForcePose or e.Asleep) then
    local posed=false
    for _,f in ipairs(e.Fish) do
				local p=Rules.Sample(f.Fit,now,e.Phase,f.Index,reduced)
				if p and Rules.Contained(f.Fit,p) then
					local at=cf:PointToWorldSpace(Vector3.new(p.X,p.Y,p.Z));local dir=cf:VectorToWorldSpace(Vector3.new(p.HeadingX,0,p.HeadingZ))
					local pose=CFrame.lookAt(at,at+dir)*CFrame.Angles(0,math.pi/2,0)
					if self.modelOps then self.modelOps.Pivot(f.Model,pose*f.Relative:Inverse()) else f.Model:PivotTo(pose*f.Relative:Inverse()) end
					if f.Motion and self.motion and self.motion.Apply then pcall(self.motion.Apply,f.Motion,e.Species,now,e.Phase+f.Index,"EXHIBIT",treat and .68 or .45,reduced) end
     posed=true
    end
   end
   if posed then e.LastRenderedCenter=cf.Position;e.ForcePose=nil end
  end
  e.Asleep=asleep
 end
 end
end
function Exhibit:Start()
	if self.running then return end;self.running=true
	self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt) self:Update(dt) end)
end
function Exhibit:Stop()
	self.running=false;if self.connection then self.connection:Disconnect();self.connection=nil end
	for tank in pairs(self.entries) do self:_destroy(tank) end;self.seenPlots={}
	if self.root then self.root:Destroy();self.root=nil end
end
return Exhibit
