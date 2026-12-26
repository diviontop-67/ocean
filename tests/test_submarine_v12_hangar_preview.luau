-- Actual exact artist manifests and real GearCatalog.View private owner
-- DTO. Native-shaped MeshPart fixture, both import axes. No gameplay
-- purchase/equipment mutation, no fake model or hardpoint transform.
local rb=require("@lune/roblox")
local serde=require("@lune/serde")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Fleet=require("../src/submarine/SubmarineVisualRig")
local Module=require("../src/submarine/SubmarineModuleRig")
local Preview=require("../src/submarine/SubmarineHangarPreview")
local Gear=require("../src/aquarium/GearCatalog")
local checks,maxErr=0,0
local function check(v,m)checks+=1;assert(v,m)end
local function vec(a)return Vector3.new(table.unpack(a))end
local function makeTemplate(data,name,rootName,axis,pos)
 local model=Instance.new("Model");model.Name=name;model:SetAttribute("TT_SubAxis",axis)
 local marker=Instance.new("Part");marker.Name=rootName;marker.CFrame=pos;marker.Parent=model;model.PrimaryPart=marker
 local basis=if axis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 for n,d in pairs(data.Meshes)do
  local p=Instance.new("MeshPart");p.Name=n;p.Size=vec(d.Bounds.size)
  p.CFrame=pos*basis*d.IdleRoot*CFrame.new(vec(d.Bounds.center));p.Parent=model
 end
 return model
end
local frameIds={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
local combinations={{"BubbleRepeater","BubbleRepeater"},{"BubbleRepeater","TetherHarpoon"},{"SonicDisruptor","ArcLance"},{"ArcLance","ArcLance"}}
local owner={OwnerUserId=77,Tier=4,FishIndex={},OwnedFrames={},Gear=Gear.New(77)}
local serial=2
for i,id in ipairs(frameIds)do
 owner.OwnedFrames[id]={Rank=1}
 local load={};owner.Gear.Loadouts[id]=load
 for slot,weapon in ipairs(combinations[i])do
  local item
  if i==1 and slot==1 then item="Gear_77_1"else
   item="Gear_77_"..serial;serial+=1;owner.Gear.Items[item]={ItemId=item,WeaponId=weapon,Level=1,Proficiency=0}
  end
  load["Slot"..slot]=item
 end
end
owner.Gear.NextId=serial
check(Gear.Validate(owner,77),"actual durable gear fixtures obey all rank capacities and unique assignment")
local dto=Gear.View(owner);local dtoBefore=serde.encode("json",dto)
local templates={}
for i,id in ipairs(Gear.Order)do
 local model=makeTemplate(Module.Get(id),id,"ModuleRoot",if i%2==0 then "RuntimeNegZ"else "AuthorPosX",CFrame.new(6+i,-9,4)*CFrame.Angles(.12,-.2,.1))
 local scriptMarker=Instance.new("LocalScript");scriptMarker.Name="UnsafePreviewScript";scriptMarker.Parent=model
 templates[id]=model
end
local function resolver(id)return templates[id]end
local function mount(frame,axis,id,slot)
 local base=frame.SubRoot.CFrame*(if axis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new())
 return base*Fleet.Get(id).Nodes[if slot==1 then "Hardpoint_L"else "Hardpoint_R"].IdleRoot
end
local function ringProof(h,frame,axis,id,slot)
 local goal=mount(frame,axis,id,slot)
 local p=Vector3.zero
 for _,part in ipairs(h.Ring)do check(part.Transparency<.3 and part.Anchored and not part.CanCollide and not part.CanQuery,"local preview only ring");p+=part.CFrame.Position end
 p/=#h.Ring
 local err=(p-goal:PointToWorldSpace(Vector3.new(0,.075,0))).Magnitude;maxErr=math.max(maxErr,err)
 check(err<.00015,"exact physical selected mount highlight centered")
end
for i,id in ipairs(frameIds)do for _,axis in ipairs({"AuthorPosX","RuntimeNegZ"})do
 local frame=makeTemplate(Fleet.Get(id),id,"SubRoot",axis,CFrame.new(11*i,7,-12)*CFrame.Angles(.15,.33,.27))
 local left=frame:FindFirstChild("Hardpoint_L_ProtectiveCap",true);local right=frame:FindFirstChild("Hardpoint_R_ProtectiveCap",true)
 check(left and right,"actual two authored caps")
 local originalLeft,originalRight=left.Transparency,right.Transparency
 local handle,reason=Preview.Attach(frame,id,dto,resolver,1);check(handle~=nil,"actual exact frame template accepted "..tostring(reason))
 for j=1,2 do
  local r=handle.Slots[j];check(r.Mounted and r.Model.Parent==frame,"exact owned assigned gear visibly mounted")
  check(r.ItemId==dto.Loadouts[id]["Slot"..j]and r.WeaponId==combinations[i][j],"no guessed/fake gear identity")
  check(Module.ValidateTemplate(r.Model,r.WeaponId,mount(frame,axis,id,j),CFrame.new()),"all actual decorative leaves seated at exact artist hardpoint")
  check(not r.Model:FindFirstChild("UnsafePreviewScript",true),"preview strips embedded scripts")
  check(templates[r.WeaponId]:FindFirstChild("UnsafePreviewScript")~=nil,"source template never mutated")
  for _,p in ipairs(r.Model:GetDescendants())do if p:IsA("BasePart")then check(p.Anchored and not p.CanQuery and not p.CanCollide and not p.CanTouch,"pure inert Viewport art")end end
 end
 check(left.Transparency==1 and right.Transparency==1,"only occupied caps hidden")
 ringProof(handle,frame,axis,id,1)
 -- Simulate viewport recenter/orbit move: every actual cloned part moves
 -- as one group. Re-selecting slot reads live exact root, not stale cache.
 local delta=CFrame.new(-8,3,19)*CFrame.Angles(-.11,.24,.02)
 for _,p in ipairs(frame:GetDescendants())do if p:IsA("BasePart")then p.CFrame=delta*p.CFrame end end
 check(handle:SelectSlot(2),"selected slot switches physical highlight")
 ringProof(handle,frame,axis,id,2)
 for j=1,2 do local r=handle.Slots[j];check(Module.ValidateTemplate(r.Model,r.WeaponId,mount(frame,axis,id,j),CFrame.new()),"viewport recenter preserves fitted actual geometry")end
 handle:SelectSlot(nil);for _,p in ipairs(handle.Ring)do check(p.Transparency==1,"unselected outline hidden")end
 handle:Destroy()
 check(left.Transparency==originalLeft and right.Transparency==originalRight,"cleanup restores original caps")
 check(frame:FindFirstChild("TT_HangarMountedModule_1")==nil and frame:FindFirstChild("TT_HangarMountedModule_2")==nil and frame:FindFirstChild("TT_HangarSelectedHardpoint")==nil,"cleanup destroys only owned preview descendants")
 frame:Destroy()
end end
check(serde.encode("json",dto)==dtoBefore,"private DTO retained unchanged")
-- Missing module import must retain the actual empty cap and never create
-- a pretend gadget, but exact selected empty mount can still be shown.
local locked=makeTemplate(Fleet.Get("GUPPY-01"),"Locked","SubRoot","RuntimeNegZ",CFrame.new())
local absent=Preview.Attach(locked,"GUPPY-01",dto,function()return nil end,1)
check(absent and not absent.Slots[1].Mounted and absent.Slots[1].Reason=="ModuleTemplateUnavailable","missing actual module not invented")
check(locked:FindFirstChild("Hardpoint_L_ProtectiveCap",true).Transparency<1,"unavailable import retains empty cap")
absent:Destroy()
local noOwner=Preview.Attach(locked,"GUPPY-01",{Loadouts={},Inventory={}},resolver,2)
check(noOwner and noOwner.Slots[1].Reason=="NoOwnedLoadout"and noOwner.Slots[2].Reason=="NoOwnedLoadout","locked frame only real base art")
noOwner:Destroy()
local stale=Gear.View(owner);stale.Inventory[stale.Loadouts["GUPPY-01"].Slot1].EquippedFrameId="MANTA-02"
local invalid=Preview.Attach(locked,"GUPPY-01",stale,resolver,1)
check(invalid and invalid.Slots[1].Reason=="StaleOwnedItem"and not invalid.Slots[1].Mounted and invalid.Slots[2].Mounted,"stale owned assignment rejected independently")
invalid:Destroy()
local bad=templates.BubbleRepeater:Clone()
local leaf=bad:FindFirstChildWhichIsA("MeshPart",true);leaf.Size*=2
local invalidScale=Preview.Attach(locked,"GUPPY-01",dto,function()return bad end,1)
check(invalidScale and not invalidScale.Slots[1].Mounted and not invalidScale.Slots[2].Mounted,"wrong-scale module import rejected")
invalidScale:Destroy();bad:Destroy()
local frameLeaf=locked:FindFirstChildWhichIsA("MeshPart",true);frameLeaf:Destroy()
local badFrame=Preview.Attach(locked,"GUPPY-01",dto,resolver,1)
check(badFrame==nil,"missing authored frame mesh fails closed")
locked:Destroy()
for _,m in pairs(templates)do m:Destroy()end
print(string.format("V1.2 EXACT HANGAR PREVIEW %d checks; four actual frame/gear combinations, both axes, real loadout DTO, max physical highlight center error %.8f studs; no fake assets",checks,maxErr))
