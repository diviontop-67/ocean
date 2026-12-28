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
local checks=0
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
local combinations={{"BubbleRepeater","BubbleRepeater"},{"BubbleRepeater","SonicDisruptor"},{"SonicDisruptor","TetherHarpoon"},{"TetherHarpoon","ArcLance"}}
local owner={OwnerUserId=77,Tier=4,FishIndex={},OwnedFrames={['GUPPY-01']={Rank=1}},Gear=Gear.New(77)}
for _,id in ipairs(frameIds)do
 if id~='GUPPY-01'then owner.OwnedFrames[id]={Rank=1};check(Gear.GrantFrame(owner,id),'actual fixed frame grant')end
end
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
 check(not handle:SelectSlot(1)and not frame:FindFirstChild("TT_HangarSelectedHardpoint"),"fixed equipment has no selectable mount ring")
 -- Simulate viewport recenter/orbit move: every actual cloned part moves
 -- as one group. Re-selecting slot reads live exact root, not stale cache.
 local delta=CFrame.new(-8,3,19)*CFrame.Angles(-.11,.24,.02)
 for _,p in ipairs(frame:GetDescendants())do if p:IsA("BasePart")then p.CFrame=delta*p.CFrame end end
 check(not handle:SelectSlot(2)and not frame:FindFirstChild("TT_HangarSelectedHardpoint"),"fixed slot cannot be selected")
 for j=1,2 do local r=handle.Slots[j];check(Module.ValidateTemplate(r.Model,r.WeaponId,mount(frame,axis,id,j),CFrame.new()),"viewport recenter preserves fitted actual geometry")end
 check(not handle:SelectSlot(nil),"no selectable outline")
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
local unownedDto=Gear.View(owner);unownedDto.Loadouts["GUPPY-01"]=nil
local noOwner=Preview.Attach(locked,"GUPPY-01",unownedDto,resolver,2)
check(noOwner and noOwner.Slots[1].Mounted and noOwner.Slots[2].Mounted,"unowned fixed types visible from accepted catalog without granting ownership")
for _,row in ipairs(noOwner.Slots)do check(row.Included==true and row.ItemId==nil and row.Level==nil,"included preview never fabricates owned gear")end;check(not noOwner:SelectSlot(2),"locked preview has no selectable slot");noOwner:Destroy()
local missingData=Preview.Attach(locked,"GUPPY-01",{Loadouts={},Inventory={}},resolver,2);check(missingData and not missingData.Slots[1].Mounted and missingData.Slots[1].Reason=="GearUnavailable","missing accepted fixed data no guessed gear");missingData:Destroy()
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
print(string.format("V1.2 EXACT HANGAR PREVIEW %d checks; four actual frame/gear combinations, both axes, real loadout DTO, no hardpoint selection or fabricated ownership; no fake assets",checks))
