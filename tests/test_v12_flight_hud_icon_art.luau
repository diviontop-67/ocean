-- Actual original dedicated flight pictograms. Existing original art is an
-- independent approved source; no native published images or image IDs.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local serde,process=require("@lune/serde"),require("@lune/process")
local A=luau.load(fs.readFile("src/overhaul_ui/OverhaulUIHudIconArt.luau"),{environment={Instance=r.Instance,Color3=r.Color3,ColorSequence=r.ColorSequence,UDim=r.UDim,UDim2=r.UDim2,Vector2=r.Vector2,Enum=r.Enum}})()
local n=0;local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local data={Icons={},Counts={}}
local count=0
for key in pairs(A.Keys)do
 count+=1
 local f=r.Instance.new("Frame");f.ZIndex=6;f.Size=r.UDim2.fromOffset(44,44)
 check(A.Draw(f,key));check(f:GetAttribute("TT_HudIconArtKey")==key)
 local rows={};local c=0
 for _,x in ipairs(f:GetChildren())do
  check(x:IsA("Frame")and x.Active==false and x.Selectable==false and x.Interactable==false,"noninteractive icon primitive")
  check(x.ZIndex==f.ZIndex+1)
  check(x:GetAttribute("TT_IconInk")~=true,"no near-black outer silhouette layer")
  local p,s=x.Position,x.Size;local c0=x.BackgroundColor3;local a=x.AnchorPoint
  check(p.X.Offset==0 and p.Y.Offset==0 and s.X.Offset==0 and s.Y.Offset==0)
  check(s.X.Scale>0 and s.Y.Scale>0)
  local row={Position={p.X.Scale,p.Y.Scale},Size={s.X.Scale,s.Y.Scale},Anchor={a.X,a.Y},Color={c0.R,c0.G,c0.B},Rotation=x.Rotation,Z=x.ZIndex,Order=tonumber(x.Name:match("HudArt_(%d+)"))}
  local corner=x:FindFirstChildOfClass("UICorner");if corner then row.Radius=corner.CornerRadius.Scale end
  local stroke=x:FindFirstChildOfClass("UIStroke");if stroke then row.Stroke={Thickness=stroke.Thickness,Color={stroke.Color.R,stroke.Color.G,stroke.Color.B}};check(stroke.Thickness<=.91 and stroke.Thickness>=.88);check(math.max(stroke.Color.R,stroke.Color.G,stroke.Color.B)>.26,"thin tinted glyph outline")end
  local g=x:FindFirstChildOfClass("UIGradient");if g then row.Gradient={Rotation=g.Rotation,Keys={}};for _,k in ipairs(g.Color.Keypoints)do row.Gradient.Keys[#row.Gradient.Keys+1]={k.Time,k.Value.R,k.Value.G,k.Value.B}end end
  local a0=math.rad(x.Rotation);local hw=(math.abs(math.cos(a0))*s.X.Scale+math.abs(math.sin(a0))*s.Y.Scale)*.5;local hh=(math.abs(math.sin(a0))*s.X.Scale+math.abs(math.cos(a0))*s.Y.Scale)*.5
  check(p.X.Scale-hw>=-.04 and p.X.Scale+hw<=1.04 and p.Y.Scale-hh>=-.04 and p.Y.Scale+hh<=1.04,"bounded artwork "..key.." "..x.Name)
  rows[#rows+1]=row;c+=1
 end
 table.sort(rows,function(a,b)return a.Order<b.Order end)
 data.Icons[key]=rows;data.Counts[key]={Frames=c,Nodes=#f:GetDescendants()}
 check(c>=3 and c<=110,"bounded dedicated icon shape count "..key)
 local before=#f:GetDescendants();check(A.Draw(f,key));check(#f:GetDescendants()==before)
 f:Destroy()
end
check(count==20)
local unknown=r.Instance.new("Frame");check(not A.Draw(unknown,"Unknown"));check(#unknown:GetDescendants()==0);unknown:Destroy()
if process.env.TT_HUD_ICON_EXPORT then fs.writeFile(process.env.TT_HUD_ICON_EXPORT,serde.encode("json",data,true))end
print("Actual dedicated flight HUD icon art: "..n.." checks; "..count.." variants")
