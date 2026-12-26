-- Real native-shaped icon GUI instances, actual artist layers and colors.
-- The optional JSON export is rasterized for an offline contact sheet, not
-- an imagined UI screenshot or an uploaded Roblox asset.
local fs=require("@lune/fs");local luau=require("@lune/luau");local roblox=require("@lune/roblox")
local process=require("@lune/process");local serde=require("@lune/serde")
local C=roblox.Color3.fromRGB
local Art=luau.load(fs.readFile("src/overhaul_ui/OverhaulUIIconArt.luau"),{environment={
 Instance=roblox.Instance,Color3=roblox.Color3,ColorSequence=roblox.ColorSequence,
 UDim=roblox.UDim,UDim2=roblox.UDim2,Vector2=roblox.Vector2,Enum=roblox.Enum,
}})()
local n=0;local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local function eq(a,b,m)check(a==b,m or (tostring(a).." != "..tostring(b)))end
local P={Ink=C(244,246,242),White=C(255,255,255),HudText=C(239,246,240),DarkInk=C(13,27,33)}
local registry={}
for key in pairs(Art.Keys)do registry[#registry+1]=key end;table.sort(registry)
local export={};local counts={};local total=0;local maxFrames=0;local maxNodes=0
local function snapshot(root)
 local out={}
 for _,f in ipairs(root:GetChildren())do
  check(f:IsA("Frame")and f.Active==false and f.Selectable==false,"passive icon geometry")
  local p,sz=f.Position,f.Size;local color=f.BackgroundColor3;local anchor=f.AnchorPoint
  local row={Position={p.X.Scale,p.Y.Scale},Size={sz.X.Scale,sz.Y.Scale},Anchor={anchor.X,anchor.Y},
   Color={color.R,color.G,color.B},Rotation=f.Rotation,Z=f.ZIndex,Order=tonumber(f.Name:match("Art_(%d+)"))}
  local corner=f:FindFirstChildOfClass("UICorner")
  if corner then row.Radius=corner.CornerRadius.Scale end
  local stroke=f:FindFirstChildOfClass("UIStroke")
  if stroke then row.Stroke={Thickness=stroke.Thickness,Color={stroke.Color.R,stroke.Color.G,stroke.Color.B}}end
  local grad=f:FindFirstChildOfClass("UIGradient")
  if grad then
   row.Gradient={Rotation=grad.Rotation,Keys={}}
   for _,k in ipairs(grad.Color.Keypoints)do row.Gradient.Keys[#row.Gradient.Keys+1]={k.Time,k.Value.R,k.Value.G,k.Value.B}end
  end
  check(p.X.Offset==0 and p.Y.Offset==0 and sz.X.Offset==0 and sz.Y.Offset==0,"all geometry scales with icon box")
  check(sz.X.Scale>0 and sz.Y.Scale>0)
  eq(f.ZIndex,root.ZIndex+1,"all native icon art remains below modal layer; hierarchy order breaks ties")
  -- Actual rotated envelope remains inside allocation or antialias margin.
  local a=math.rad(f.Rotation);local hw=(math.abs(math.cos(a))*sz.X.Scale+math.abs(math.sin(a))*sz.Y.Scale)*.5
  local hh=(math.abs(math.sin(a))*sz.X.Scale+math.abs(math.cos(a))*sz.Y.Scale)*.5
  check(p.X.Scale-hw>=-.035 and p.X.Scale+hw<=1.035 and p.Y.Scale-hh>=-.035 and p.Y.Scale+hh<=1.035,"shape envelope: "..f.Name)
  out[#out+1]=row
 end
 table.sort(out,function(a,b)return a.Z<b.Z or(a.Z==b.Z and a.Order<b.Order)end)
 return out
end
for _,key in ipairs(registry)do
 local root=roblox.Instance.new("Frame");root.Name="Icon_"..key;root.ZIndex=6;root.Size=roblox.UDim2.fromOffset(24,24)
 check(Art.Draw(root,key,P.Ink,P),"implemented "..key)
 eq(root:GetAttribute("TT_IllustratedIcon"),true);eq(root:GetAttribute("TT_IconArtKey"),key)
 local row=snapshot(root);local nodes=#root:GetDescendants()
 check( #row>=3 and #row<=(if key=="Fish"then 60 else 14),"bounded distinct primitive count "..key..":"..#row)
 check(nodes<=(if key=="Fish"then 67 else 36),"small icon total instance cap "..key..":"..nodes)
 total+=#row;maxFrames=math.max(maxFrames,#row);maxNodes=math.max(maxNodes,nodes)
 counts[key]={Frames=#row,Nodes=nodes};export[key]=row
 local colors,strokes={},0
 for _,f in ipairs(root:GetDescendants())do
  check(f:IsA("Frame")or f:IsA("UICorner")or f:IsA("UIStroke")or f:IsA("UIGradient"),"no image/asset/network nodes")
  if f:IsA("Frame")then colors[tostring(f.BackgroundColor3)]=true
  elseif f:IsA("UIStroke")then colors[tostring(f.Color)]=true;check(f.Thickness>=.8 and f.Thickness<=1.8 and f.Transparency==0);strokes+=1 end
 end
 check((function()local c=0;for _ in pairs(colors)do c+=1 end;return c end)()>=3,"not a single monochrome glyph "..key)
 check(strokes>0 or key=="Hull"or key=="Health"or key=="Shield"or key=="Settings"or key=="Ability"or key=="ArcLance","thick native or joined ink silhouette")
 local first=root:GetChildren()[1];local original=first.BackgroundColor3
 check(Art.Draw(root,key,P.Ink,P));eq(#root:GetDescendants(),nodes,"no duplicate geometry on reuse")
 check(Art.SetEnabled(root,false));check(Art.SetEnabled(root,false));eq(root:GetAttribute("TT_IconEnabled"),false);eq(#root:GetDescendants(),nodes)
 check(Art.SetEnabled(root,true));eq(first.BackgroundColor3,original);eq(#root:GetDescendants(),nodes)
 root:Destroy()
end
-- The latest fish is a joined vector outline, not a cloud of circles or
-- separate tail rectangles. Reconstruct the actual rendered native bands at
-- their analytic source resolution and prove both silhouette and enamel
-- connected, interior covered, tapered waist/snout and real fork notch.
do
 local fish=roblox.Instance.new("Frame");fish.ZIndex=6;fish.Size=roblox.UDim2.fromOffset(24,24)
 check(Art.Draw(fish,"Fish",P.Ink,P));eq(fish.Size,roblox.UDim2.fromOffset(24,24),"same allocated hit-area size")
 local rects={Outline={},Enamel={}}
 for _,node in ipairs(fish:GetChildren())do
  local role=node:GetAttribute("TT_FishVectorBand")
  if rects[role]then
   local pos,sz=node.Position,node.Size
   rects[role][#rects[role]+1]={pos.X.Scale-sz.X.Scale*.5,pos.Y.Scale-sz.Y.Scale*.5,pos.X.Scale+sz.X.Scale*.5,pos.Y.Scale+sz.Y.Scale*.5}
  end
 end
 eq(#rects.Outline,29);eq(#rects.Enamel,23)
 local NX,NY=128,32;local masks={Outline={},Enamel={}}
 local function idx(x,y)return y*NX+x+1 end
 for role,bands in pairs(rects)do
  for y=0,NY-1 do for x=0,NX-1 do
   local px=.5+((x+.5)/NX-.5)*.88;local py=.5+((y+.5)/NY-.5)*.88
   for _,b in ipairs(bands)do if px>=b[1]and px<=b[3]and py>=b[2]and py<=b[4]then masks[role][idx(x,y)]=true;break end end
  end end
 end
 local function components(mask)
  local seen={};local count,points=0,0
  for i in pairs(mask)do
   points+=1
   if not seen[i]then
    count+=1;local queue={i};seen[i]=true;local cursor=1
    while cursor<=#queue do
     local j=queue[cursor];cursor+=1;local xx=(j-1)%NX;local yy=math.floor((j-1)/NX)
     local function add(x,y)
      if x>=0 and x<NX and y>=0 and y<NY then local z=idx(x,y);if mask[z]and not seen[z]then seen[z]=true;queue[#queue+1]=z end end
     end
     add(xx+1,yy);add(xx-1,yy);add(xx,yy+1);add(xx,yy-1)
    end
   end
  end
  return count,points
 end
 local nOutline,pOutline=components(masks.Outline);local nFill,pFill=components(masks.Enamel)
 eq(nOutline,1,"whole contour including fork and fins continuously connected");eq(nFill,1,"filled art itself continuously connected")
 check(pOutline>1000 and pFill>600 and pFill<pOutline)
 for i in pairs(masks.Enamel)do check(masks.Outline[i]==true,"enamel always inside the one ink silhouette")end
 local function height(x)local c=0;for y=0,NY-1 do if masks.Outline[idx(math.floor(x*NX),y)]then c+=1 end end;return c end
 check(height(.55)>height(.28)*2 and height(.55)>height(.90)*2,"tapered body, not a uniform pill")
 local column=math.floor(.10*NX)
 check(masks.Outline[idx(column,10)]and masks.Outline[idx(column,20)]and not masks.Outline[idx(column,16)],"recognizable open fork tail notch")
 fish:Destroy()
end
-- A collection cell can legitimately use accepted rarity or undiscovered
-- muted hue; that information survives multicolor artwork (fixed ink/eye).
for _,shade in ipairs({C(118,145,152),C(202,157,255),C(255,151,75)})do
 local root=roblox.Instance.new("Frame");root.ZIndex=6
 check(Art.Draw(root,"Fish",shade,P))
 local found=false;for _,f in ipairs(root:GetChildren())do if f.BackgroundColor3==shade then found=true end end
 check(found,"exact caller's accepted rarity/unknown color preserved")
 root:Destroy()
end
local bad=roblox.Instance.new("Frame");check(not Art.Draw(bad,"Unknown",nil,P));eq(#bad:GetChildren(),0);check(not Art.SetEnabled(bad,false));bad:Destroy()
check(#registry>=35)
if process.env.TT_ICON_ART_EXPORT then fs.writeFile(process.env.TT_ICON_ART_EXPORT,serde.encode("json",{Icons=export,Counts=counts},true))end
print("Original illustrated native GUI icon art:",n,"checks;",#registry,"icons;",total,"total frames;",maxFrames,"max frames,",maxNodes,"max descendants per icon")
