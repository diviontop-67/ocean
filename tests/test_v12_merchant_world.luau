--!nonstrict
-- Actual WorldBuilder merchant markers and verified R15 mounting; engine
-- avatar acquisition and native Model PivotTo remain Studio validations.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function chk(x,m)n+=1;assert(x,m or tostring(n))end
local root=r.Instance.new("Workspace");local rs=r.Instance.new("Folder")
local names,cache={},{};local queued={};local waitHook
for _,f in ipairs(fs.readDir("src/overhaul_world"))do if f:match("%.luau$")then local k=f:gsub("%.luau$","");names[k]=k end end
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=names},require=load,workspace=root,game={GetService=function(_,s)return s=="ReplicatedStorage"and rs or nil end},Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim,task={spawn=function(f)queued[#queued+1]=f end,wait=function(dt)if waitHook then waitHook(dt)end end}}
 local m=luau.load(fs.readFile("src/overhaul_world/"..k..".luau"),{environment=env})();cache[k]=m;return m
end
local C,B,F=load("WorldConfig"),load("WorldBuilder"),load("VisitorAvatarFactory")
local world,why=B.Build(root,{templates=r.Instance.new("Folder"),catalog=require("../src/aquarium/AquariumCatalog"),allowFallback=true});chk(world,tostring(why))
local markers={}
for _,m in ipairs(world.Merchants:GetChildren())do local p=m.Interact;markers[#markers+1]={Marker=p,Parent=m};chk(p:GetAttribute("MerchantId")==m.Name and p.CanCollide==false and p.Anchored,"exact shared interact marker")
 chk(math.abs(p.CFrame.Position.Z)<C.Island.PromenadeWidth/2,"marker inside promenade")
end
chk(#markers==4,"exact shared vendor count")
for i=1,#markers do for j=i+1,#markers do chk((markers[i].Marker.CFrame.Position-markers[j].Marker.CFrame.Position).Magnitude>24,"nonoverlapping talk radius")end end
for id,plot in pairs(C.PlotCenters)do
 local m=world.Plots:FindFirstChild(id);local p=m.Markers.AquariumContractor
 chk(p:GetAttribute("PlotId")==id and p:GetAttribute("MerchantId")=="AquariumContractor","exact own plot merchant")
 local cf=r.CFrame.new(plot.Position)*r.CFrame.Angles(0,math.rad(plot.Yaw),0)
 local localP=cf:PointToObjectSpace(p.CFrame.Position);local localStand=cf:PointToObjectSpace(p:GetAttribute("MerchantStand"))
 chk((localP-C.Contractor.Interact).Magnitude<.01 and (localStand-C.Contractor.Stand).Magnitude<.01,"both plot orientations exact")
 chk(localP.Z< -33 and localStand.Z< -33 and math.abs(localP.X)>5 and math.abs(localStand.Z)<41,"outside built hall; inside plot, away entry center")
 markers[#markers+1]={Marker=p,Parent=m}
end
chk(#markers==10,"four shared and six per plot")
local avatars=r.Instance.new("Folder");avatars.Parent=rs
local bodyNames={"HumanoidRootPart","Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"}
local function fixture(key,mesh)
 local m=r.Instance.new("Model");m.Name=key
 local h=r.Instance.new("Humanoid");h.RigType=r.Enum.HumanoidRigType.R15;h.Parent=m
 for _,name in ipairs(bodyNames)do local p=r.Instance.new(mesh and name~="HumanoidRootPart"and "MeshPart"or "Part");p.Name=name;p.Size=r.Vector3.one;p.Parent=m end
 for i=1,13 do local j=r.Instance.new("Motor6D");j.Part0=m.HumanoidRootPart;j.Part1=m:FindFirstChild(bodyNames[i+1]);j.Parent=m.HumanoidRootPart end
 m.PrimaryPart=m.HumanoidRootPart;m:SetAttribute("TT_GenuineR15Visitor",true);m:SetAttribute("TT_VisitorGroundOffset",2.8);m.Parent=avatars;return m
end
local fake=fixture("Visitor_Collector_A",false)
chk(F.RefreshMerchants(world,avatars)==0,"fake block body cannot mount")
fake:Destroy()
for _,item in ipairs(C.Merchants)do fixture(item.Outfit,true)end;fixture(C.Contractor.Outfit,true)
local count=0;local function pose(m,cf)count+=1;m.PrimaryPart.CFrame=cf end
-- Native Instance:Clone returns nil for non-Archivable source. Explicit
-- root guard makes this failure local even in the native-shaped Lune fixture.
local one=avatars:FindFirstChild(C.Merchants[1].Outfit);one.Archivable=false
chk(F.RefreshMerchants(world,avatars,{poseAdapter=pose})==9 and count==9,"non-Archivable source only blocks its own merchant")
chk(world.Merchants.FrameDealer.Interact:GetAttribute("MerchantVisualReady")==false,"non-Archivable merchant fails closed")
one.Archivable=true
chk(F.RefreshMerchants(world,avatars,{poseAdapter=pose})==10 and count==10,"all valid merchant rigs actually cloned and posed")
chk(F.RefreshMerchants(world,avatars,{poseAdapter=pose})==10 and count==10,"no duplicate NPC or transform refresh")
for _,e in ipairs(markers)do
 local p=e.Marker
 local m=e.Parent:FindFirstChild("MerchantAvatar_"..p:GetAttribute("MerchantId"))
 chk(m and F.IsGenuineRig(m)and p:GetAttribute("MerchantVisualReady")==true,"real rig evidence sets readiness")
 chk(m.Head:FindFirstChild("MerchantTitle").TextLabel.Text==p:GetAttribute("MerchantLabel"),"distinct visible merchant signage")
 local stand=p:GetAttribute("MerchantStand");chk((m.PrimaryPart.CFrame.Position-(stand+r.Vector3.yAxis*2.8)).Magnitude<.001,"feet aligned with declared ground")
 for _,x in ipairs(m:GetDescendants())do if x:IsA("BasePart")then chk(not x.CanCollide and not x.CanTouch and not x.CanQuery,"never obstruct player routes")end end
end
local e=markers[1];local key="MerchantAvatar_"..e.Marker:GetAttribute("MerchantId")
e.Parent:FindFirstChild(key):Destroy();local wrong=r.Instance.new("Model");wrong.Name=key;wrong.Parent=e.Parent
chk(F.RefreshMerchants(world,avatars,{poseAdapter=pose})==9 and e.Marker:GetAttribute("MerchantVisualReady")==false,"wrong existing clone never retains ready or overwritten")
chk(wrong.Parent==e.Parent,"unrelated name collision preserved");wrong:Destroy()
chk(F.RefreshMerchants(world,avatars,{poseAdapter=pose})==10 and count==11,"removed genuine rig can rebind once")
F.StopMerchants(world)
for _,e in ipairs(markers)do chk(not e.Parent:FindFirstChild("MerchantAvatar_"..e.Marker:GetAttribute("MerchantId"))and e.Marker:GetAttribute("MerchantVisualReady")==false,"clean teardown")end
local late=r.Instance.new("Folder");late.Parent=rs;local elapsed=0
waitHook=function(dt)
 elapsed+=dt
 if elapsed==17 then for _,src in ipairs(avatars:GetChildren())do src:Clone().Parent=late end end
end
chk(F.MountMerchants(world,late,{poseAdapter=pose}),"bounded actual mount startup")
chk(not F.MountMerchants(world,late,{poseAdapter=pose}),"duplicate mounting request rejected")
table.remove(queued,1)()
chk(elapsed==17 and count==21,"delayed genuine avatar after old twelve-second deadline mounts all")
F.StopMerchants(world)
local before=count;chk(F.MountMerchants(world,late,{poseAdapter=pose}))
F.StopMerchants(world);table.remove(queued,1)()
chk(count==before,"shutdown cancels pending native placement")
print("V12 physical world merchants (native geometry and genuine rig contract): "..n.." checks passed")
