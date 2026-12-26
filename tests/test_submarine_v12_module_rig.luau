-- Actual exact artist module rig data, with Lune real Instance MeshPart,
-- Motor6D and CFrame fixtures. Pure decorative game visual animation.
local rb=require("@lune/roblox")
local fs=require("@lune/fs");local serde=require("@lune/serde")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require("../src/submarine/SubmarineModuleRig")
local checks,maxErr=0,0
local function check(b,m)checks+=1;assert(b,m)end
local function cf(a)return CFrame.new(table.unpack(a))end
local function v(a)return Vector3.new(table.unpack(a))end
local keys={"BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance"}
local function compose(raw,name,index,cache)
 if cache[name]then return cache[name]end
 local d=raw.rigNodes[name]
 local localCF=cf(raw.animationSamples30Hz[name]and raw.animationSamples30Hz[name][index]or d.parentLocalCFrame)
 local result=if d.parent then compose(raw,d.parent,index,cache)*localCF else localCF
 cache[name]=result;return result
end
for _,id in ipairs(keys)do
 local data=Rig.Get(id);check(data and data.LeafCount>0,"exact module data")
 local raw=serde.decode("json",fs.readFile("assets/models/submarine/modules/"..data.Source))
 check(raw.cosmeticOnly==true and raw.itemId==id and data.SampleCount==36,"exact verified art identity")
 check(math.abs(Rig.Duration(id)-35/30)<1e-6,"authored clip length")
 for i=1,36 do
  local roots=Rig.Sample(id,(i-1)/35);local cache={}
  for n,actual in pairs(roots)do
   local expected=compose(raw,n,i,cache)
   local err=(actual.Position-expected.Position).Magnitude;maxErr=math.max(maxErr,err)
   check(err<.00005 and(actual.LookVector-expected.LookVector).Magnitude<.00005,"actual sampled local hierarchy matches artist")
  end
 end
 local idle,last=Rig.Sample(id,0),Rig.Sample(id,1)
 for n,p in pairs(idle)do check((p.Position-last[n].Position).Magnitude<.00002,"settled clip returns to neutral")end
 for _,axis in ipairs({"AuthorPosX","RuntimeNegZ"})do
  local carrier=Instance.new("Model");local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(12,-10,31)*CFrame.Angles(.1,.6,-.2);root.Parent=carrier
  local goal=root.CFrame*CFrame.new(-2.1,2.6,1.15)
  local clone=Instance.new("Model");clone.Name="ActualModule";clone:SetAttribute("TT_SubAxis",axis)
  local marker=Instance.new("Part");marker.Name="ModuleRoot";marker.CFrame=CFrame.new(-5,8,7)*CFrame.Angles(.2,-.45,.1);marker.Parent=clone
  local basis=if axis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
  local parts={marker}
  for n,d in pairs(data.Meshes)do
   local p=Instance.new("MeshPart");p.Name=n;p.Size=v(d.Bounds.size);p.CFrame=marker.CFrame*basis*d.IdleRoot*CFrame.new(v(d.Bounds.center));p.Parent=clone;parts[#parts+1]=p
  end
  check(Rig.ValidateTemplate(clone,id),"entire native-shaped import template validates")
  local first=parts[2];local cloneLeaf=first:Clone();first:Destroy()
  check(not Rig.ValidateTemplate(clone,id),"missing actual mesh rejected");cloneLeaf.Parent=clone
  cloneLeaf.Size*=1.8;check(not Rig.ValidateTemplate(clone,id),"bad scale fails closed")
  cloneLeaf.Size/=1.8;parts[2]=cloneLeaf
  local delta=if axis=="AuthorPosX"then goal*CFrame.Angles(0,math.pi*.5,0)*marker.CFrame:Inverse()else goal*marker.CFrame:Inverse()
  for _,p in ipairs(parts)do p.CFrame=delta*p.CFrame end
  clone.Parent=carrier
  local ok,moving=Rig.Bind(root,clone,id,goal);check(ok,"actual module mount and native bind")
  local num=0
  for _,n in ipairs(clone:GetDescendants())do if n:IsA("Motor6D")then
   check(n.Part0==root and moving[n.Part1] and n.Parent==n.Part1,"clone-owned visual motor");num+=1
  end end
  check(num==data.LeafCount,"only exact animated leaves get motors")
  local binding=Rig.ClientBinding(root,clone,id);check(binding and Rig.IsLive(binding),"actual client binding")
  local start=root.CFrame;local largest=0
  for i=0,36 do
   local ok,roots=Rig.PoseClient(binding,i/36);check(ok,"actual native cosmetic pose")
   for name,e in pairs(binding.Entries)do
    local actual=e.Rest*e.Motor.Transform;local expected=binding.Mount*roots[name]*e.Offset
    local err=(actual.Position-expected.Position).Magnitude;maxErr=math.max(maxErr,err)
    check(err<.00005,"actual Motor6D transform matches exact imported mesh offset")
    largest=math.max(largest,e.Motor.Transform.Position.Magnitude)
   end
  end
  check(largest>.02 and largest<.40,"small actual authored decorative pulse visible, no arbitrary stretch")
  check(root.CFrame==start,"cosmetic rig never writes carrier")
  local _,reduced=Rig.PoseClient(binding,.38,.45)
  local full=Rig.Sample(id,.38);local neutral=Rig.Sample(id,0)
  local expectedOrigin=neutral.EffectOrigin.Position:Lerp(full.EffectOrigin.Position,.45)
  check((reduced.EffectOrigin.Position-expectedOrigin).Magnitude<.00005,"reduced-motion visual effect origin stays attached")
  for name,e in pairs(binding.Entries)do
   check(((e.Rest*e.Motor.Transform).Position-(binding.Mount*reduced[name]*e.Offset).Position).Magnitude<.00005,"reduced hierarchy matches actual motor")
  end
  Rig.PoseClient(binding,.5,0)
  for _,e in pairs(binding.Entries)do check(e.Motor.Transform==CFrame.new(),"reduced visual motion weight exact off")end
  Rig.PoseClient(binding,.4);Rig.ResetClient(binding)
  for _,e in pairs(binding.Entries)do check(e.Motor.Transform==CFrame.new(),"reset is purely cosmetic")end
  local motor=next(binding.Entries);binding.Entries[motor].Motor:Destroy()
  check(not Rig.IsLive(binding)and not Rig.PoseClient(binding,.5),"streamed/removed leaf fails closed")
  carrier:Destroy()
 end
 print(id,data.LeafCount,"moving leaves /",data.SampleCount,"exact authored poses")
end
check(Rig.Sample("Unknown",.5)==nil,"not arbitrary gadget")
print(string.format("V1.2 FANTASY MODULE VISUAL RIG %d checks, maximum native artist pose error %.8f studs",checks,maxErr))
