-- Independent Style B spatial contract. The established tests retain all
-- capture/game input/authority checks; these prove the distinct arrangement.
local L=require("../src/overhaul_ui/OverhaulUILayout")
local n=0;local function ck(a,m)n+=1;assert(a,m or ("check "..n))end
local inputInsets={Left=4,Right=4,Top=36,Bottom=12}
for _,case in ipairs({{1366,768,"Keyboard"},{844,390,"Touch"},{640,360,"Touch"},{720,320,"Touch"},{1920,1080,"Keyboard"},{1024,600,"Touch"}})do
 local m=L.layout(case[1],case[2],inputInsets,case[3],"Flight")
 ck(m.StyleB and m.VoyageHud,"distinct source arrangement engaged at target size")
 ck(m.Status.Y==m.Safe.Y+3 and m.Status.X==m.Safe.X+3 and m.MapMini.Y==m.Safe.Y+3 and m.MapMini.X+m.MapMini.W==m.Safe.X+m.Safe.W-3)
 ck(not m.Wallet and not m.More and not m.Map and not m.Region and not m.Objective and not m.Attack)
 for _,key in ipairs({"Sonar","Primary","Secondary","Weapon1","Weapon2","Ability"})do ck(L.inside(m[key],m.Safe)and m[key].W>=44 and m[key].H>=44)end
 if m.Touch then
  ck(not m.Cargo and not m.Index and not m.Journal and m.LeftStick.X<m.Safe.X+20)
  ck(m.Weapon2.Y==m.Weapon1.Y and m.Weapon1.W>=72 and m.Weapon2.W>=72 and m.Primary.W>=56 and m.Weapon1.Y+m.Weapon1.H+10<=m.Primary.Y)
  ck(m.Sonar.X+m.Sonar.W+10<=m.Secondary.X and m.Secondary.X+m.Secondary.W+10<=m.Primary.X)
 else
  ck(m.UniformActions and m.Cargo and m.Index and m.Journal and m.DesktopGearRow)
  local last=m.Sonar
  for _,key in ipairs({"Ability","Secondary","Primary","Weapon1","Weapon2"})do local a=m[key];ck(a.W==72 and a.H==72 and a.Y==last.Y and last.X+last.W+12==a.X);last=a end
 end
 local q=L.layout(case[1],case[2],inputInsets,case[3],"Capture",{Challenge=true})
 ck(q.StyleB and q.Challenge and q.Challenge.H==58 and not q.MapMini and q.Status.Y==m.Status.Y and q.Pods.Y==m.Pods.Y)
 ck(q.Primary.H==54 and q.Secondary.H==54 and q.Primary.Y==q.Secondary.Y)
end
print("Style B independent canonical desktop/mobile/capture arrangement",n)
