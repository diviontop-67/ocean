-- Actual frozen artist rig poses + game-authorized aim samples. Cosmetic
-- native alignment is tested without simulating any hit, physics or grant.
local rb=require("@lune/roblox")
CFrame,Vector3=rb.CFrame,rb.Vector3
local Rig=require("../src/submarine/SubmarineVisualRig")
local Aim=require("../src/submarine/SubmarineAimPresentation")
local Rules=require("../src/subcapture/CaptureRules")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function finite(v)return v.X==v.X and v.Y==v.Y and v.Z==v.Z and v.Magnitude<1000 end
local function percentile(t,x)table.sort(t);return t[math.max(1,math.ceil(#t*x))]end
local frames={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
local counts={}
local totalBefore,totalAfter,total,improved=0,0,0,0
for _,id in ipairs(frames)do
 local data=Rig.Get(id);check(data~=nil,"verified artist rig present")
 local d=Rules.Device(id);local errs,beforeErrs={},{};local clamped,slack=0,0
 local base=if id=="GUPPY-01"then "CaptureYaw"else "CaptureBase"
 local allowMove={ScoopPivot=true,ContainmentPivot=true,CaptureContact=id=="MANTA-02"}
 local pose="AimOpen";local original=Rig.Preset(data,pose);local origRoots=Rig.Compose(data,original)
 local pivot=origRoots[base].Position
 for j=0,14 do
  local f=d.MinForward+(d.Reach-.001-d.MinForward)*j/14
  local radial=math.min(f*math.tan(d.Cone),math.sqrt(math.max(0,d.Reach^2-f*f)))
  for ring=0,3 do
   for k=0,15 do
    local a=k*2*math.pi/16
    local r=radial*ring/3*.999
    local p=Vector3.new(math.cos(a)*r,math.sin(a)*r,-f)
    if Rules.ValidateAim(id,p)then
     local out,diag=Aim.Apply(data,original,p,1)
     check(diag and finite(diag.VisualContact),"finite cosmetic endpoint")
     local roots=Rig.Compose(data,out)
     check((roots.CaptureContact.Position-diag.VisualContact).Magnitude<.00002,"diagnostic exact composed artist marker")
     local error=(roots.CaptureContact.Position-p).Magnitude
     check(math.abs(error-diag.Error)<.00002,"honest unreachable slack")
     check((roots[base].Position-pivot).Magnitude<.00002,"mount pivot fixed")
     for name,v in pairs(original)do
      check(finite(out[name].Position),"all art node pivots finite")
      if not allowMove[name]then check((out[name].Position-v.Position).Magnitude<.00002,"fixed hinge/leaf local translation never stretched: "..name)end
     end
     local b=(origRoots.CaptureContact.Position-p).Magnitude
     table.insert(errs,error);table.insert(beforeErrs,b);totalBefore+=b;totalAfter+=error;total+=1
     if error<b-.0001 then improved+=1 end
     if diag.DirectionClamped then clamped+=1 end
     if error>.10 then slack+=1 end
    end
   end
  end
 end
 local default=Rules.DefaultAim(id)
 local _,diagnostic=Aim.Apply(data,original,default,1)
 local defaultMax=if id=="MANTA-02"then 1.1 elseif id=="KRAKEN-04"then .7 else .10
 check(diagnostic.Error<defaultMax,"default aim visually aligned within authored folded range: "..id.." error "..diagnostic.Error)
 local before=percentile(beforeErrs,.95);local after=percentile(errs,.95)
 check(after<before*.66,"meaningful contact alignment gain, not fixed forward: "..id)
 local edge=Vector3.new(2,d.NeutralY,-d.MinForward-1)
 local previous=origRoots.CaptureContact.Position;local maxStep=0
 for i=0,60 do
  local out=Aim.Apply(data,original,edge,i/60)
  local roots=Rig.Compose(data,out)
  maxStep=math.max(maxStep,(roots.CaptureContact.Position-previous).Magnitude);previous=roots.CaptureContact.Position
 end
 check(maxStep<.6,"smooth cosmetic weight fade without disconnected joints "..id)
 check(Aim.Apply(data,original,default,0)==original,"zero weight exact no-op")
 check(Aim.Apply(data,original,Vector3.new(0/0,0,-10),1)==original,"NaN rejected")
 -- Closed device still preserves its separately authored jaw/lip poses.
 local closed=Rig.Preset(data,"Closed");local result=Aim.Apply(data,closed,default,1)
 for name in pairs(closed)do
  if name:match("^Finger_")or name:match("^Pincer_")or name=="ScoopLowerLip"or name:match("^ContainmentPetal_")then
   check(result[name]==closed[name],"closure pose retained independently: "..name)
  end
 end
 counts[id]=#errs
 print(string.format("%s samples=%d defaultErr=%.3f P95 fixed=%.3f new=%.3f max=%.3f unreachable(>.1)=%d directionClamped=%d weightStep=%.3f",id,#errs,diagnostic.Error,before,after,errs[#errs],slack,clamped,maxStep))
end
-- Ordinary net never stretches into the separate 21-stud fictional boss
-- tether. Its long remaining visual gap is intentionally reported.
local k=Rig.Get("KRAKEN-04");local a=Rig.Preset(k,"AimOpen")
local _,q=Aim.Apply(k,a,Vector3.new(0,-.18,-20.8),1)
check(q.Error>8 and q.MaxAuthoredRange<6,"far fictional tether must not stretch ordinary containment mesh")
check(totalAfter<totalBefore*.5 and improved>total*.8,"broad actual authored rig improvement")
print(string.format("V1.2 COSMETIC AIM %d checks, %d allowed targets, mean center error %.3f->%.3f studs, improved %d; approved gameplay volume unchanged",checks,total,totalBefore/total,totalAfter/total,improved))
