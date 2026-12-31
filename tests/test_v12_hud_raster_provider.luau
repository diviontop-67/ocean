-- Actual optional Style B provider, exact generated Zstd payload and
-- source hashes. Inject only engine capabilities lacking in Lune
-- (EditableImage, Content, live image readiness); no real asset fetch/IDs.
local rb=require("@lune/roblox")
local luau=require("@lune/luau")
local fs=require("@lune/fs")
local serde=require("@lune/serde")
local Manifest=require("../src/overhaul_ui/HudAtlasManifest")
local P=luau.load(fs.readFile("src/overhaul_ui/HudRasterPreview.luau"),{environment={Enum=rb.Enum,Vector2=rb.Vector2,Color3=rb.Color3,UDim2=rb.UDim2,Instance=rb.Instance}})()
local n=0;local function ck(x,msg)n+=1;assert(x,msg or ("check "..n))end
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lut={};for i=1,#alphabet do lut[string.byte(alphabet,i)]=i-1 end
local function base64decode(b)
 local s=buffer.tostring(b);assert(#s%4==0)
 local pad=if s:sub(-2)=="=="then 2 elseif s:sub(-1)=="="then 1 else 0
 local out=buffer.create(#s/4*3-pad);local j=0
 for i=1,#s,4 do
  local a,b0,c,d=string.byte(s,i,i+3)
  local x=lut[a]*2^18+lut[b0]*2^12+(lut[c]or 0)*2^6+(lut[d]or 0)
  buffer.writeu8(out,j,math.floor(x/65536)%256);j+=1
  if j<buffer.len(out)then buffer.writeu8(out,j,math.floor(x/256)%256);j+=1 end
  if j<buffer.len(out)then buffer.writeu8(out,j,x%256);j+=1 end
 end
 return out
end
local function hashBytes(raw)
 local s=serde.hash("sha256",raw);assert(#s==64)
 local b=buffer.create(32)
 for i=0,31 do buffer.writeu8(b,i,assert(tonumber(s:sub(i*2+1,i*2+2),16)))end
 return b
end
local calls={Decode=0,Decompress=0,Hash=0,Allocate=0,Write=0,Destroy=0,Label=0}
local encoding={
 Base64Decode=function(_,b)calls.Decode+=1;return base64decode(b)end,
 DecompressBuffer=function(_,b,algorithm)calls.Decompress+=1;ck(algorithm==rb.Enum.CompressionAlgorithm.Zstd);return buffer.fromstring(serde.decompress("zstd",buffer.tostring(b)))end,
 ComputeBufferHash=function(_,b,algorithm)calls.Hash+=1;ck(algorithm==rb.Enum.HashAlgorithm.Sha256);return hashBytes(buffer.tostring(b))end,
}
local allowAllocate=true;local images={}
local asset={CreateEditableImage=function(_,o)
 calls.Allocate+=1;if not allowAllocate then return nil end
 local img={Size=o.Size}
 function img:WritePixelsBuffer(origin,size,b)
  calls.Write+=1;ck(origin==rb.Vector2.zero and size==self.Size and buffer.len(b)==size.X*size.Y*4)
  self.Hash=serde.hash("sha256",buffer.tostring(b))
 end
 function img:Destroy()calls.Destroy+=1;self.Dead=true end
 images[#images+1]=img;return img
end}
local now=1700000000;local loadNow=false
local function label()
 calls.Label+=1
 local l={IsLoaded=loadNow}
 function l:IsA(k)return k=="GuiObject" end
 function l:Destroy()self.Parent=nil;self.Destroyed=true end
 return l
end
local function parent(scope)
 local p={ZIndex=6,Parent=scope or true}
 local a={Visible=true,Id="ApprovedArt"};local b={Visible=false,Id="ExistingHidden"}
 a.Parent=p;b.Parent=p
 function a:IsA(k)return k=="GuiObject"end;function b:IsA(k)return k=="GuiObject"end
 function p:IsA(k)return k=="GuiObject"end
 function p:IsDescendantOf(o)return self.Parent==o end
 p.Children={a,b};function p:GetChildren()return table.clone(self.Children)end
 return p,a,b
end
local pages={require("../src/overhaul_ui/HudAtlasPage1"),require("../src/overhaul_ui/HudAtlasPage2")}
local function make(opts)
 opts=opts or {}
 return P.new({AllowLocalQA=opts.Allow==true,RunService={IsStudio=function()return opts.Studio~=false end,IsClient=function()return opts.Client~=false end},
  TemplatesProvider=opts.Templates,Root=opts.Root,EncodingService=opts.Encoding or encoding,AssetService=asset,Manifest=Manifest,
  LoadPage=opts.LoadPage or function(i)return pages[i]end,
  LoadPart=function(i,j)return require("../src/overhaul_ui/HudAtlasPayload"..i.."_"..j)end,
  MakeLabel=label,FromObject=function(i)return {Object=i}end,Now=function()return now end})
end
local p,a,b=parent()
for _,opts in ipairs({{Allow=false},{Allow=true,Studio=false},{Allow=true,Client=false}})do
 local q=make(opts);ck(not q.Enabled and not q:Draw(p,"Dock"));q:Destroy()
end
ck(calls.Decode==0 and calls.Allocate==0 and a.Visible and not b.Visible,"no capability when default off/server/live")
-- Explicit local private QA exact payload, one page per shared icon group.
local q=make({Allow=true});ck(q.Enabled and q.LocalQA)
ck(q:Draw(p,"Dock",true));local bind=q.Bindings[p];local l=bind.Label
ck(not bind.Ready and l.ImageTransparency==1 and a.Visible and not b.Visible,"fallback retained until loaded")
ck(l.ImageRectOffset==rb.Vector2.new(Manifest.Icons.Dock.X,Manifest.Icons.Dock.Y)and l.ImageRectSize==rb.Vector2.new(128,128))
ck(l.ResampleMode==rb.Enum.ResamplerMode.Default and l.Active==false and not l.Selectable and not l.Interactable)
ck(calls.Decode==1 and calls.Allocate==1 and calls.Write==1 and calls.Hash==2)
l.IsLoaded=true;q:Update()
ck(bind.Ready and l.ImageTransparency==0 and not a.Visible and not b.Visible,"actual ready image replaces only glyph")
ck(q:Draw(p,"Dock",false)and q.Bindings[p].Label==l and l.ImageTransparency==.2 and calls.Allocate==1)
q:SetEnabled(p,true);ck(l.ImageTransparency==0)
local p2,a2,b2=parent();loadNow=true
ck(q:Draw(p2,"AttackFist",true));ck(q.Bindings[p2].Ready and not a2.Visible and q.Bindings[p2].Page==bind.Page)
ck(calls.Allocate==1 and calls.Decode==1 and calls.Write==1,"one shared page per client")
local p3=parent();ck(q:Draw(p3,"Health",true));ck(calls.Allocate==2 and calls.Decode==2 and calls.Write==2,"second page lazy once")
ck(images[1].Hash==pages[1].SHA256 and images[2].Hash==pages[2].SHA256,"both exact raw hash proof")
for k,row in pairs(Manifest.Icons)do
 ck(row.Page>=1 and row.Page<=2 and row.X>=4 and row.Y>=4 and row.X+128<=680 and row.Y+128<=544 and row.W==128 and row.H==128)
end
q:Release(p);ck(a.Visible and not b.Visible and l.Destroyed,"exact original visible state restored")
p2.Parent=nil;q:Update();ck(q.Bindings[p2]==nil and a2.Visible and not b2.Visible,"stream-out cleanup")
q:Destroy();ck(q.Count==0 and calls.Destroy==2 and images[1].Dead and images[2].Dead,"all pages destroyed")
-- Dynamic timeout, allocation failure, corrupted packed/raw hash, missing API.
loadNow=false;now+=1;local timeout=make({Allow=true});local p4,a4=parent();ck(timeout:Draw(p4,"Dock"));now+=4.1;timeout:Update();ck(timeout.Bindings[p4]==nil and a4.Visible)
local made=calls.Label;ck(not timeout:Draw(p4,"Dock")and calls.Label==made,"same failed binding not retried every UI refresh")
timeout:Destroy()
allowAllocate=false;local memory=make({Allow=true});local p5,a5=parent();local count=calls.Allocate;ck(not memory:Draw(p5,"Dock")and a5.Visible)
ck(not memory:Draw(p5,"AttackFist")and calls.Allocate==count+1,"failed shared page never thrashes memory")
memory:Destroy();allowAllocate=true
for _,hashKey in ipairs({"SHA256","PackedSHA256"})do
 local bad=make({Allow=true,LoadPage=function(i)local m=table.clone(pages[i]);m[hashKey]=string.rep("0",64);return m end})
 local parent0,old=parent();count=calls.Allocate;local before=calls.Decompress
 ck(not bad:Draw(parent0,"Dock")and old.Visible and calls.Allocate==count,"hash mismatch before image allocation")
 if hashKey=="PackedSHA256"then ck(calls.Decompress==before,"bad compressed bytes refused before decompression")end
 bad:Destroy()
end
local noApi=make({Allow=true,Encoding={}});local p7,a7=parent();ck(not noApi:Draw(p7,"Dock")and a7.Visible);noApi:Destroy()
-- Real native Lune source holders, fake engine loaded state only. No static
-- URI invented by production, and zero EditableImage/EncodingService calls.
local replicated=rb.Instance.new("Folder");local templates=rb.Instance.new("Folder");templates.Parent=replicated
local folder=rb.Instance.new("Folder");folder.Name="HudAtlases";folder.Parent=templates
local function holder(i,id)
 local h=rb.Instance.new("ImageLabel");h.Name="HudAtlas"..i;h.Image=id;h.Parent=folder
 local m=Manifest.Pages[i];h:SetAttribute("TT_VerifiedHudAtlas",true);h:SetAttribute("TT_HudAtlasPNG_SHA256",m.PngSHA256)
 h:SetAttribute("TT_HudAtlasWidth",m.Width);h:SetAttribute("TT_HudAtlasHeight",m.Height);return h
end
local scope={Parent=true}
local static=make({Studio=false,Allow=true,Templates=function()return templates end,Root=scope})
ck(static.Enabled and not static.LocalQA)
local other=parent({Parent=true});ck(not static:Draw(other,"Dock"),"another UI root never acquired")
local target,old,hidden=parent(scope)
local baseCount,baseDecode,baseLabel=calls.Allocate,calls.Decode,calls.Label
ck(not static:Draw(target,"Dock",true)and old.Visible and static.DesiredCount==1,"late source remembered, no image label")
for _=1,12 do now+=.18;static:Update()end
ck(calls.Label==baseLabel and calls.Allocate==baseCount and calls.Decode==baseDecode,"no absent-source allocation or native API")
local first=holder(1,"rbxassetid://123456") -- fixture-only positive URI
first:SetAttribute("TT_VerifiedHudAtlas",false);now+=1.4;static:Update();ck(static.Bindings[target]==nil and old.Visible)
first:SetAttribute("TT_VerifiedHudAtlas",true);first:SetAttribute("TT_HudAtlasPNG_SHA256","no")
now+=1.4;static:Update();ck(static.Bindings[target]==nil and old.Visible)
first:SetAttribute("TT_HudAtlasPNG_SHA256",Manifest.Pages[1].PngSHA256);first:SetAttribute("TT_HudAtlasWidth",681)
now+=1.4;static:Update();ck(static.Bindings[target]==nil and old.Visible)
first:SetAttribute("TT_HudAtlasWidth",680);first.Image="rbxassetid://0"
now+=1.4;static:Update();ck(static.Bindings[target]==nil and old.Visible)
first.Image="rbxassetid://123456";now+=1.4;static:Update();local st=static.Bindings[target]
ck(st and not st.Ready and old.Visible and st.Label.Image==first.Image and st.Label.ImageContent==nil,"actual verified static source binds with fallback still visible")
st.Label.IsLoaded=true;static:Update();ck(st.Ready and not old.Visible and not hidden.Visible)
local newChild={Visible=true,Parent=target};function newChild:IsA(k)return k=="GuiObject"end
table.insert(target.Children,newChild);ck(static:Draw(target,"Dock")and not newChild.Visible and static.Bindings[target]==st,"late native fallback child suppressed, existing label retained")
-- Duplicate holder is ambiguous, restore exact native art.
local duplicate=holder(1,"rbxassetid://123457");now+=1.4;static:Update();ck(not static.Bindings[target]and old.Visible and not hidden.Visible and newChild.Visible and st.Label.Destroyed)
duplicate:Destroy();first:Destroy();local second=holder(1,"rbxassetid://99999");now+=1.4;static:Update();local b1=static.Bindings[target]
ck(b1 and b1.Label.Image==second.Image and not b1.Ready and old.Visible,"replacement source independent pending")
b1.Label.IsLoaded=true;static:Update();ck(b1.Ready and not old.Visible)
b1.Label.IsLoaded=false;static:Update();ck(static.Bindings[target]==b1 and not b1.Ready and old.Visible and not hidden.Visible and newChild.Visible and b1.Label.ImageTransparency==1,"lost native image immediately restores exact fallback")
made=calls.Label;now+=1.4;static:Update();ck(calls.Label==made and static.Bindings[target]==b1,"transient loss never thrashes labels")
b1.Label.IsLoaded=true;static:Update();ck(b1.Ready and not old.Visible and not newChild.Visible and calls.Label==made,"same verified label recovers before deadline")
b1.Label.IsLoaded=false;static:Update();ck(old.Visible and not hidden.Visible and newChild.Visible)
now+=4.1;static:Update();ck(not static.Bindings[target] and old.Visible and b1.Label.Destroyed,"persistent loss is bounded by normal load deadline")
now+=1.4;static:Update();ck(calls.Label==made,"same timed-out page remains blocked without thrashing labels")
second.Image="rbxassetid://123457";now+=1.4;static:Update();ck(static.Bindings[target]~=nil,"new exact verified image may retry")
static:Release(target);ck(old.Visible and not hidden.Visible and newChild.Visible and static.DesiredCount==0)
-- A bounded pending desired registry never allocates on missing page.
local targets={};for i=1,64 do local x=parent(scope);targets[i]=x;static:Draw(x,"Health")end
ck(static.DesiredCount==64 and static.Count==0)
local over=parent(scope);ck(not static:Draw(over,"Health")and static.DesiredCount==64)
for _,x in ipairs(targets)do x.Parent=nil end;now+=1.4;static:Update();ck(static.DesiredCount==0)
ck(calls.Allocate==baseCount and calls.Decode==baseDecode,"static/late/invalid path cannot reach EditableImage/encoding")
static:Destroy();replicated:Destroy()
print("Style B actual HD static/private raster source/cache/fallback lifecycle",n,"checks")
