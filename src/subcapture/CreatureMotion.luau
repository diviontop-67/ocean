--!nonstrict
-- Shared local-only authored rig motion. Rest basis is measured from actual
-- imported Bones, so the same rig works in field, pod and aquarium. No
-- animation IDs, no gameplay ownership or per-bone connections.
local Motion={}
local TAU=math.pi*2
local CF=if script then CFrame else require("@lune/roblox").CFrame
local Profiles={
	PEBBLEFIN={Hz=1.8,Body=6,Tail=18,Fin=10},
	DARTFIN={Hz=3.1,Body=3.5,Tail=25,Fin=7},
	BRISTLEBACK={Hz=1.3,Body=3,Tail=12,Fin=19},
	NEEDLEFIN={Hz=2.7,Body=4,Tail=21,Fin=8},
	ANCHORJAW={Hz=1.4,Body=8,Tail=17,Fin=13},
	GLOWGILL={Hz=1.6,Body=5.5,Tail=18,Fin=21},
 ZEBRAANGELFISH={Hz=1.35,Body=4,Tail=12,Fin=14},
	MIREMAW={Hz=.65,Body=19,Tail=27,Fin=9},
}
Motion.Profiles=Profiles
function Motion.Classify(name)
	if type(name)~="string" then return nil end
	local n=string.lower(name):gsub("%.%d%d%d$",""):gsub("[%s%.%-]","_")
	local ix=tonumber(n:match("^spine_?(%d+)$"))
	if ix and ix>=2 and ix<=8 then return "Body",ix-1,1 end
	ix=tonumber(n:match("^tail_?(%d+)$"))
	if ix and ix>=1 and ix<=6 then return "Tail",ix,1 end
	local side=n:match("^pectoral_?([lr])$")
	if side then return "Fin",1,side=="l" and -1 or 1 end
	side=n:match("^pelvic_?([lr])$")
	if side then return "Fin",2,side=="l" and -1 or 1 end
	if n=="dorsal" or n=="anal" then return "Fin",3,n=="dorsal" and 1 or -1 end
	return nil
end
local function finite(n,fallback) return type(n)=="number" and n==n and math.abs(n)<math.huge and n or fallback end
function Motion.Angle(species,kind,index,side,time,phase,state,speed,reduced,reaction)
	local p=Profiles[species] or Profiles.PEBBLEFIN
	time=finite(time,0);phase=finite(phase,0);speed=math.clamp(finite(speed,1),0,2)
	local amp=.55+.38*speed
	local hz=p.Hz
	if state=="EXHIBIT" then amp*=.63;hz*=.72
	elseif state=="POD" then amp*=.36;hz*=.68
	elseif state=="TELL" then amp*=.75;hz*=.55
	elseif state=="ACTIVE" then amp*=1.5;hz*=1.16
	elseif state=="ESCAPE" then amp*=1.48;hz*=1.28
	elseif state=="RECOVERY" then amp*=.55;hz*=.72
	elseif state=="STUNNED" then amp*=.12;hz*=.58
	elseif state=="RESTRAINED" or state=="HOLDING" or state=="CAPTURE" then amp*=1.2;hz*=.78 end
	if reduced then amp*=.70 end
	local f=time*hz*TAU+phase
	local bend
	if kind=="Body" then bend=p.Body*(.48+index*.14)*math.sin(f-index*.73)
	elseif kind=="Tail" then bend=p.Tail*(.55+index*.17)*math.sin(f-1.1-index*.78)
	elseif kind=="Fin" then bend=p.Fin*side*(.25+.75*math.sin(f*1.8+index*.6))
	else return 0 end
	if state=="TELL" and species=="DARTFIN" and kind=="Tail" then bend+=side*8
	elseif state=="TELL" and species=="BRISTLEBACK" and kind=="Fin" then bend+=side*14
	elseif (state=="RESTRAINED" or state=="HOLDING") and species=="MIREMAW" and kind=="Body" then bend*=1.3 end
	if reaction and state~="STUNNED" then bend+=math.sin(time*TAU*8+index)*3 end
	return math.rad(math.clamp(bend*amp,-42,42))
end
-- Optional artist-authored jaw/lure movement is a cosmetic pose only.
-- The caller supplies a validated accepted reaction row, never a contact,
-- player hit, or guessed elapsed transition. Stale cues return neutral.
function Motion.BossPose(state,row,fresh,acceptedTransfer)
 if fresh~=true or acceptedTransfer then return nil end
 if type(row)=="table"and row.SpeciesId=="MIREMAW"then
  local progress=math.clamp(finite(row.Progress,0),0,1)
  if state=="TELL"and row.Mode=="TELL" then return {Mode="TELL",Progress=progress}end
  if state=="ACTIVE"and row.Mode=="ACTIVE" then return {Mode="ACTIVE",Progress=progress}end
  local beat=row.Beat
  if type(beat)=="table"then
   local name=beat.Kind
   local hold=(name=="Clamp"or name=="Lift"or name=="Roll"or name=="Dive")
    and state=="HOLDING"and (row.Mode=="HOLDING"or row.Mode=="BEAT")
   local release=name=="Release"and row.Mode=="BEAT"and (state=="RECOVERY"or state=="STUNNED")
   if hold or release then return {Mode=name,Progress=math.clamp(finite(beat.Progress,0),0,1)}end
  end
 end
 if state=="CRUISE"or state=="RECOVERY"or state=="STUNNED"then return {Mode=state,Progress=0}end
 return nil
end
function Motion.BossAngles(time,phase,pose,reduced)
 if type(pose)~="table"then return 0,0 end
 local f=finite(time,0)*.65*TAU+finite(phase,0)
 local p=math.clamp(finite(pose.Progress,0),0,1)
 local mode=pose.Mode;local jaw,lure=0,0
 if mode=="CRUISE"then jaw=1.1+.65*math.sin(f);lure=1.65*math.sin(f+.4)
 elseif mode=="RECOVERY"then jaw=.6+.40*math.sin(f);lure=1.0*math.sin(f+.4)
 elseif mode=="STUNNED"then jaw=.2;lure=.28*math.sin(f*.58)
 elseif mode=="TELL"then jaw=1.1+4.5*p;lure=2.5*math.sin(f+.4)
 elseif mode=="ACTIVE"then jaw=3.7+1.9*math.sin(math.pi*p);lure=2.5*math.sin(f+.4)
 elseif mode=="Clamp"or mode=="Lift"or mode=="Roll"or mode=="Dive"then
  -- The real accepted hold changes posture, never a fabricated jaw-to-hull
  -- constraint or unverified collision animation. Subtle natural articulation.
  jaw=.45+1.0*math.sin(f)^2;lure=1.8*math.sin(f+.4)
 elseif mode=="Release"then jaw=1.0+3.4*math.sin(math.pi*p);lure=2.0*math.sin(f+.4)
 end
 local scale=if reduced then .70 else 1
 return math.rad(math.clamp(jaw,0,6)*scale),math.rad(math.clamp(lure,-2.5,2.5)*scale)
end
local function finiteVector(v)
 return typeof(v)=="Vector3" and finite(v.X,nil)~=nil and finite(v.Y,nil)~=nil and finite(v.Z,nil)~=nil
end
-- All procedural Bone transforms keep their measured base translation and
-- append rotations only. Bound any weighted vertex by its rest-box distance,
-- rest distance to the influencing bone, and the complete animated chain's
-- maximum reach from model pivot. Unknown native topology fails open.
function Motion.VisualRadius(model,root,descendants)
 local ok,result=pcall(function()
  root=root or model:GetPivot();descendants=descendants or model:GetDescendants()
  local box,size=model:GetBoundingBox();local pivot=root.Position
  if not finiteVector(pivot)or not finiteVector(box.Position)or not finiteVector(size)or size.X<=0 or size.Y<=0 or size.Z<=0 then return nil end
  local restRadius=(box.Position-pivot).Magnitude+size.Magnitude*.5
  local reachCache={};local visiting={}
  local function reach(node,depth)
   if not node or depth>64 or visiting[node] then return nil end
   if reachCache[node]~=nil then return reachCache[node]end
   local radius
   if node:IsA("BasePart")then radius=(node.CFrame.Position-pivot).Magnitude
   elseif node:IsA("Bone")then
    visiting[node]=true;local parentRadius=reach(node.Parent,depth+1);visiting[node]=nil
    local offset=(node.CFrame*node.Transform).Position
    if parentRadius==nil or not finiteVector(offset)then return nil end
    radius=parentRadius+offset.Magnitude
   else return nil end
   if finite(radius,nil)==nil then return nil end
   reachCache[node]=radius;return radius
  end
  local bound=restRadius
  for _,node in ipairs(descendants)do
   if node:IsA("Bone")then
    local rest=node.WorldCFrame.Position;local animated=reach(node,1)
    if animated==nil or not finiteVector(rest)then return nil end
    bound=math.max(bound,restRadius+(rest-pivot).Magnitude+animated)
   end
  end
  return if finite(bound,nil)~=nil and bound>0 then bound else nil
 end)
 return if ok then result else nil
end
function Motion.Bind(model,capability)
	local entries,groups={},{}
 local extras,plates={},{}
 local optional=type(capability)=="table"and capability.Mode=="Approved"and capability.BossExtras==true and capability.LeafCount==2
	local ok,root=pcall(function() return model:GetPivot() end)
	if not ok then return {Entries={},Groups={},Overflow=true} end
	local descendants=model:GetDescendants()
	for _,b in ipairs(descendants) do
		if b:IsA("Bone") then
			local kind,index,side=Motion.Classify(b.Name)
			if kind then
				if #entries>=48 then return {Entries={},Groups={},Overflow=true} end
				local success,entry=pcall(function()
					-- Authored mesh +X nose, Blender converted +Y up in Roblox.
					local worldAxis=kind=="Fin" and root.RightVector or root.UpVector
					return {Bone=b,Axis=b.WorldCFrame:VectorToObjectSpace(worldAxis).Unit,Base=b.Transform}
				end)
				if not success then return {Entries={},Groups={},Overflow=true} end
				table.insert(entries,entry)
				local key=kind.."/"..index.."/"..side
				local g=groups[key]
				if not g then g={Kind=kind,Index=index,Side=side,Entries={}};groups[key]=g end
				table.insert(g.Entries,entry)
   elseif optional and (b.Name=="Jaw"or b.Name=="Lure")then
    local success,entry=pcall(function()
     -- Blender +Y (jaw pitch) converts to source local -Z; lure yaw
     -- is source up. Measure the cloned Bone rest basis, not euler guesses.
     local worldAxis=if b.Name=="Jaw"then root.LookVector else root.UpVector
     return {Bone=b,Axis=b.WorldCFrame:VectorToObjectSpace(worldAxis).Unit,Base=b.Transform,Kind=b.Name}
    end)
    if success then table.insert(extras,entry)else optional=false end
   elseif optional and (b.Name=="PlateAnchor_01"or b.Name=="PlateAnchor_02")then
    plates[b.Name]=plates[b.Name]or{};table.insert(plates[b.Name],b)
			end
		end
	end
 local jaw,lure=0,0
 for _,e in ipairs(extras)do if e.Kind=="Jaw"then jaw+=1 else lure+=1 end end
 -- Both actual imported skin leaves must contain their exact extras. A
 -- partial clone is ordinary body animation, never one half of a mouth.
 if not optional or jaw~=2 or lure~=2 or #(plates.PlateAnchor_01 or{})~=2 or #(plates.PlateAnchor_02 or{})~=2 then extras={};plates={}end
	return {Entries=entries,Groups=groups,ExtraEntries=extras,Plates=plates,Overflow=false,VisualRadius=Motion.VisualRadius(model,root,descendants)}
end
function Motion.Reset(rig)
	if not rig then return 0 end
	local n=0
	for _,e in ipairs(rig.Entries) do if e.Bone.Parent then e.Bone.Transform=e.Base;n+=1 end end
 for _,e in ipairs(rig.ExtraEntries or{})do if e.Bone.Parent then e.Bone.Transform=e.Base;n+=1 end end
	rig.Tick=nil;rig.BossMode=nil;return n
end
function Motion.Apply(rig,species,time,phase,state,speed,reduced,reaction,hz,bossPose)
	if not rig or rig.Overflow or #rig.Entries==0 then return false,0 end
	local rate=math.clamp(finite(hz,24),8,30);local tick=math.floor(finite(time,0)*rate)
 local extras=rig.ExtraEntries or{}
 local pose=if species=="MIREMAW"and #extras>0 and type(bossPose)=="table"then bossPose else nil
 local mode=pose and pose.Mode or nil
	if rig.Tick==tick and rig.State==state and rig.Reaction==reaction and rig.BossMode==mode and rig.Reduced==reduced then return true,0 end
	for _,e in ipairs(rig.Entries) do if not e.Bone.Parent then Motion.Reset(rig);return false,0 end end
 for _,e in ipairs(extras)do if not e.Bone.Parent then Motion.Reset(rig);return false,0 end end
	rig.Tick=tick;rig.State=state;rig.Reaction=reaction;rig.BossMode=mode;rig.Reduced=reduced
	local n=0;local t=tick/rate
	for _,g in pairs(rig.Groups) do
		local angle=Motion.Angle(species,g.Kind,g.Index,g.Side,t,phase,state,speed,reduced,reaction)
		for _,e in ipairs(g.Entries) do e.Bone.Transform=e.Base*CF.fromAxisAngle(e.Axis,angle);n+=1 end
	end
 if #extras>0 then
  local jaw,lure=Motion.BossAngles(t,phase,pose,reduced)
  for _,e in ipairs(extras)do
   e.Bone.Transform=e.Base*CF.fromAxisAngle(e.Axis,if e.Kind=="Jaw"then jaw else lure);n+=1
  end
 end
	return true,n
end
-- Read only the verified actual duplicate skin anchors. The server-provided
-- plate point remains the gameplay/aim/VFX anchor; never return a substitute
-- when imported geometry is partial or misaligned.
function Motion.BossPlateAligned(rig,progress,serverPoint,tolerance)
 if not rig or not rig.Plates or not finiteVector(serverPoint)or not finite(progress,nil)or progress%1~=0 or progress<0 or progress>2 then return false end
 local key=if progress<1 then "PlateAnchor_01"else "PlateAnchor_02"
 local ps=rig.Plates[key];if not ps or #ps~=2 then return false end
 local limit=math.clamp(finite(tolerance,.6),.05,.9)
 for _,b in ipairs(ps)do
  local ok,p=pcall(function()return b.Parent and b.TransformedWorldCFrame.Position end)
  if not ok or not finiteVector(p)or (p-serverPoint).Magnitude>limit then return false end
 end
 return true
end
return Motion
