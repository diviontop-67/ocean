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
function Motion.Bind(model)
	local entries,groups={},{}
	local ok,root=pcall(function() return model:GetPivot() end)
	if not ok then return {Entries={},Groups={},Overflow=true} end
	for _,b in ipairs(model:GetDescendants()) do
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
			end
		end
	end
	return {Entries=entries,Groups=groups,Overflow=false}
end
function Motion.Reset(rig)
	if not rig then return 0 end
	local n=0
	for _,e in ipairs(rig.Entries) do if e.Bone.Parent then e.Bone.Transform=e.Base;n+=1 end end
	rig.Tick=nil;return n
end
function Motion.Apply(rig,species,time,phase,state,speed,reduced,reaction,hz)
	if not rig or rig.Overflow or #rig.Entries==0 then return false,0 end
	local rate=math.clamp(finite(hz,24),8,30);local tick=math.floor(finite(time,0)*rate)
	if rig.Tick==tick and rig.State==state and rig.Reaction==reaction then return true,0 end
	for _,e in ipairs(rig.Entries) do if not e.Bone.Parent then Motion.Reset(rig);return false,0 end end
	rig.Tick=tick;rig.State=state;rig.Reaction=reaction
	local n=0;local t=tick/rate
	for _,g in pairs(rig.Groups) do
		local angle=Motion.Angle(species,g.Kind,g.Index,g.Side,t,phase,state,speed,reduced,reaction)
		for _,e in ipairs(g.Entries) do e.Bone.Transform=e.Base*CF.fromAxisAngle(e.Axis,angle);n+=1 end
	end
	return true,n
end
return Motion
