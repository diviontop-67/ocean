--!nonstrict
-- Style B original HD glyph provider. Approved native GUI fallback stays
-- visible until a real image label reports loaded. A verified static source
-- is optional; local EditableImage generation is private Studio-client QA
-- only with explicit opt-in. No asset publishing, settings or gameplay.
local P={};P.__index=P
local MAX_BINDINGS=64
local MAX_PACKED=300000
local MAX_PAGE_BYTES=1024*1024*4
local SCAN_INTERVAL=1.3
local LOAD_TIMEOUT=4
local function integer(x,lo,hi)return type(x)=="number"and x==x and x%1==0 and x>=lo and x<=hi end
local function hex(b)
 local out={}
 for i=0,buffer.len(b)-1 do out[i+1]=string.format("%02x",buffer.readu8(b,i))end
 return table.concat(out)
end
local function destroyInstance(o)o:Destroy()end
local function destroy(o)if o then pcall(destroyInstance,o)end end
local function sameParent(o,parent)return o.Parent==parent end
local function parentIs(o,parent)
 local ok,val=pcall(sameParent,o,parent);return ok and val
end
local function attachedUnchecked(parent,scope)
 return parent:IsA("GuiObject")and parent.Parent~=nil
  and (not scope or (scope.Parent~=nil and parent:IsDescendantOf(scope)))
end
local function bindingAlive(parent,b,scope)
 return attachedUnchecked(parent,scope)and b.Label.Parent==parent and b.Page.Ready
end
local function imageLoaded(label)return label.IsLoaded end
local function setVisible(node,visible)node.Visible=visible end
local function hideRaster(label)label.ImageTransparency=1 end
local function applyEnabled(label,enabled)
 label.ImageColor3=enabled and Color3.new(1,1,1)or Color3.fromRGB(155,171,186)
 label.ImageTransparency=enabled and 0 or .20
end
-- Fixed lazy module dispatch. Never resolve arbitrary network/user names.
local function privateQaData(name)
 -- In a normal place these optional data modules are server-only. The
 -- explicit offline Studio QA copy contains them beside this provider.
 local parent=script.Parent
 local child=parent and parent:FindFirstChild(name)
 if not child or not child:IsA("ModuleScript") or child.Parent~=parent then return nil end
 return require(child)
end
local function loadPage(i)
 if i==1 then return privateQaData("HudAtlasPage1")end
 if i==2 then return privateQaData("HudAtlasPage2")end
 return nil
end
local function loadPart(i,j)
 if i==1 then
  if j==1 then return privateQaData("HudAtlasPayload1_1")elseif j==2 then return privateQaData("HudAtlasPayload1_2")
  elseif j==3 then return privateQaData("HudAtlasPayload1_3")elseif j==4 then return privateQaData("HudAtlasPayload1_4")end
 elseif i==2 then
  if j==1 then return privateQaData("HudAtlasPayload2_1")elseif j==2 then return privateQaData("HudAtlasPayload2_2")
  elseif j==3 then return privateQaData("HudAtlasPayload2_3")end
 end
 return nil
end
function P.new(opts)
 opts=opts or {}
 local self=setmetatable({Enabled=false,LocalQA=false,Static={},Dynamic={},Bindings={},Desired={},Blocked={},Count=0,DesiredCount=0,Stopped=false,Now=opts.Now or os.clock,NextStatic=-math.huge},P)
 local withStatic=type(opts.TemplatesProvider)=="function"
 if not withStatic and opts.AllowLocalQA~=true then return self end
 local valid,run=pcall(function()return opts.RunService or game:GetService("RunService")end)
 if not valid or not run then return self end
 local ok,client=pcall(function()return run:IsClient()end)
 if not ok or not client then return self end
 if opts.AllowLocalQA==true then
  local got,studio=pcall(function()return run:IsStudio()end)
  self.LocalQA=got and studio==true
 end
 if not withStatic and not self.LocalQA then return self end
 local ready,err=pcall(function()
  self.Manifest=opts.Manifest or require(script.Parent.HudAtlasManifest)
  assert(type(self.Manifest)=="table"and self.Manifest.TileSize==128 and self.Manifest.PageCount==2 and type(self.Manifest.Icons)=="table"and type(self.Manifest.Pages)=="table")
  self.TemplatesProvider=opts.TemplatesProvider;self.Scope=opts.Root
  self.MakeLabel=opts.MakeLabel or function()return Instance.new("ImageLabel")end
  self.LoadPage=opts.LoadPage or loadPage
  self.LoadPart=opts.LoadPart or loadPart
  self.EncodingProvider=function()return opts.EncodingService or game:GetService("EncodingService")end
  self.AssetProvider=function()return opts.AssetService or game:GetService("AssetService")end
  self.FromObject=opts.FromObject or function(image)return Content.fromObject(image)end
 end)
 if not ready then self.Reason=tostring(err);return self end
 self.Enabled=true
 self:_syncStatic(self.Now())
 return self
end
-- Only a unique canonical holder in the actual verified local/replicated
-- Templates folder may identify previously approved published art. The
-- source PNG hash and dimensions are importer attestation metadata, not a
-- claim that this client re-downloads or hashes arbitrary external assets.
function P:_attached(parent)
 local ok,inside=pcall(attachedUnchecked,parent,self.Scope);return ok and inside
end
function P:_verifiedStatic(i)
 if not self.TemplatesProvider then return nil end
 local meta=self.Manifest.Pages[i];if type(meta)~="table"then return nil end
 local ok,holder,image=pcall(function()
  local templates=self.TemplatesProvider()
  if not templates or not templates.Parent then return nil end
  local folder=templates:FindFirstChild("HudAtlases")
  if not folder or not folder:IsA("Folder")then return nil end
  local found=nil
  for _,child in ipairs(folder:GetChildren())do
   if child.Name=="HudAtlas"..i then if found then return nil end;found=child end
  end
  if not found or found.Parent~=folder or not found:IsA("ImageLabel")or found:GetAttribute("TT_VerifiedHudAtlas")~=true
    or found:GetAttribute("TT_HudAtlasPNG_SHA256")~=meta.PngSHA256
    or found:GetAttribute("TT_HudAtlasWidth")~=meta.Width or found:GetAttribute("TT_HudAtlasHeight")~=meta.Height then return nil end
  local ref=found.Image
  if type(ref)~="string"or #ref>36 or not ref:match("^rbxassetid://[1-9]%d*$")then return nil end
  return found,ref
 end)
 if not ok or not holder then return nil end
 return {Mode="Static",Holder=holder,URI=image,Width=meta.Width,Height=meta.Height,Ready=true}
end
function P:_syncStatic(now)
 if now<self.NextStatic then return false end
 self.NextStatic=now+SCAN_INTERVAL
 for i=1,2 do
  local nextPage=self:_verifiedStatic(i);local old=self.Static[i]
  if old and nextPage and old.Holder==nextPage.Holder and old.URI==nextPage.URI then
   -- Exact unchanged source; no texture rebind or allocation.
  else
   if old then old.Ready=false end
   self.Static[i]=nextPage
  end
 end
 return true
end
-- Private QA only: verify entire exact immutable RGBA page before allocating
-- an EditableImage; no request on live/server/default/missing native assets.
function P:_dynamic(i)
 if not self.LocalQA or not integer(i,1,2)then return nil end
 local prior=self.Dynamic[i];if prior then return prior.Ready and prior or nil end
 local entry={Ready=false,Mode="LocalQA"};self.Dynamic[i]=entry
 local candidate=nil
 local ok,err=pcall(function()
  -- Private Studio QA only: verify the decoder exists before loading up to
  -- 300 KB of optional data. Ordinary/live clients never enter this branch.
  local encoding=self.EncodingProvider();assert(encoding~=nil,"EncodingService unavailable")
  local m=self.LoadPage(i);local expected=self.Manifest.Pages[i]
  assert(type(m)=="table"and type(expected)=="table"and m.Width==expected.Width and m.Height==expected.Height)
  assert(integer(m.Width,1,1024)and integer(m.Height,1,1024)and integer(m.RGBABytes,4,MAX_PAGE_BYTES)and m.RGBABytes==m.Width*m.Height*4)
  assert(integer(m.PackedBytes,1,MAX_PACKED)and integer(m.Base64Bytes,4,4*math.ceil(MAX_PACKED/3)))
  assert(integer(m.PartCount,1,6)and type(m.SHA256)=="string"and #m.SHA256==64 and not m.SHA256:find("[^0-9a-f]"))
  assert(type(m.PackedSHA256)=="string"and #m.PackedSHA256==64 and not m.PackedSHA256:find("[^0-9a-f]"))
  local chunks={};local chars=0
  for j=1,m.PartCount do
   local part=self.LoadPart(i,j);assert(type(part)=="table"and #part<=24)
   for _,s in ipairs(part)do assert(type(s)=="string"and #s<=4096 and #s>0);chars+=#s;assert(chars<=m.Base64Bytes);chunks[#chunks+1]=s end
  end
  assert(chars==m.Base64Bytes)
  local packed=encoding:Base64Decode(buffer.fromstring(table.concat(chunks)))
  assert(typeof(packed)=="buffer"and buffer.len(packed)==m.PackedBytes)
  local packedHash=encoding:ComputeBufferHash(packed,Enum.HashAlgorithm.Sha256)
  assert(typeof(packedHash)=="buffer"and buffer.len(packedHash)==32 and hex(packedHash)==m.PackedSHA256)
  local bytes=encoding:DecompressBuffer(packed,Enum.CompressionAlgorithm.Zstd)
  assert(typeof(bytes)=="buffer"and buffer.len(bytes)==m.RGBABytes)
  local hash=encoding:ComputeBufferHash(bytes,Enum.HashAlgorithm.Sha256)
  assert(typeof(hash)=="buffer"and buffer.len(hash)==32 and hex(hash)==m.SHA256)
  local size=Vector2.new(m.Width,m.Height)
  candidate=self.AssetProvider():CreateEditableImage({Size=size})
  assert(candidate~=nil,"EditableImage allocation unavailable")
  candidate:WritePixelsBuffer(Vector2.zero,size,bytes)
  local content=self.FromObject(candidate);assert(content~=nil)
  entry.Content=content;entry.Width=m.Width;entry.Height=m.Height;entry.Image=candidate;entry.Ready=true
 end)
 if not ok then destroy(candidate);entry.Error=tostring(err);return nil end
 return entry
end
function P:_page(i)
 local static=self.Static[i];if static and static.Ready then return static end
 return self:_dynamic(i)
end
local function restoreFallback(b)
 for node,visible in pairs(b.Saved)do if parentIs(node,b.Parent)then pcall(setVisible,node,visible)end end
 b.Saved={}
end
function P:_release(parent,block)
 local b=self.Bindings[parent];if not b then return end
 self.Bindings[parent]=nil;self.Count-=1
 restoreFallback(b)
 destroy(b.Label)
 if block then self.Blocked[parent]={Key=b.Key,Page=b.Page}end
end
function P:_prune(parent)
 self:_release(parent,false)
 if self.Desired[parent]then self.Desired[parent]=nil;self.DesiredCount-=1 end
 self.Blocked[parent]=nil
end
function P:SetEnabled(parent,enabled)
 local desired=self.Desired[parent];if desired then desired.Enabled=enabled~=false end
 local b=self.Bindings[parent];if not b then return false end
 enabled=enabled~=false;b.Enabled=enabled
 if b.Ready and b.AppliedEnabled~=enabled then
  local ok=pcall(applyEnabled,b.Label,enabled)
  if not ok then self:_release(parent,true);return false end
  b.AppliedEnabled=enabled
 end
 return true
end
local function hideFallback(b)
 for _,o in ipairs(b.Parent:GetChildren())do
  if o~=b.Label and o:IsA("GuiObject")then
   if b.Saved[o]==nil then b.Saved[o]=o.Visible end
   if o.Visible then o.Visible=false end
  end
 end
end
local function commitFallback(self,b)
 hideFallback(b)
 b.Ready=true
 assert(self:SetEnabled(b.Parent,b.Enabled))
end
function P:_commit(b)
 if b.Ready or not b.Label.IsLoaded or not b.Page.Ready then return false end
 local ok=pcall(commitFallback,self,b)
 if not ok then self:_release(b.Parent,true);return false end
 return true
end
function P:_bind(parent,desired)
 if not desired or not self.Enabled or self.Stopped or not self:_attached(parent)then return false end
 local row=desired.Row;local page=self:_page(row.Page)
 local prior=self.Bindings[parent]
 if prior and prior.Key==desired.Key and prior.Page==page and prior.Page.Ready and parentIs(prior.Label,parent)then
  if prior.Ready then local ok=pcall(hideFallback,prior);if not ok then self:_release(parent,true);return false end end
  return self:SetEnabled(parent,desired.Enabled)
 end
 if prior then self:_release(parent,false)end
 if not page or row.X+128>page.Width or row.Y+128>page.Height or self.Count>=MAX_BINDINGS then return false end
 local blocked=self.Blocked[parent]
 if blocked and blocked.Key==desired.Key and blocked.Page==page then return false end
 self.Blocked[parent]=nil
 local label=nil
 local ok=pcall(function()
  label=self.MakeLabel()
  label.Name="TT_HudRasterStyleB";label.BackgroundTransparency=1;label.BorderSizePixel=0
  label.Active=false;label.Selectable=false;label.Interactable=false;label.ZIndex=parent.ZIndex+1
  label.Position=UDim2.fromScale(0,0);label.Size=UDim2.fromScale(1,1);label.Visible=true;label.ImageTransparency=1
  label.ScaleType=Enum.ScaleType.Stretch;label.ResampleMode=Enum.ResamplerMode.Default
  label.ImageRectOffset=Vector2.new(row.X,row.Y);label.ImageRectSize=Vector2.new(128,128)
  if page.Mode=="Static"then label.Image=page.URI else label.ImageContent=page.Content end
  label.Parent=parent
 end)
 if not ok then destroy(label);self.Blocked[parent]={Key=desired.Key,Page=page};return false end
 local b={Parent=parent,Key=desired.Key,Label=label,Page=page,Saved={},Enabled=desired.Enabled,Ready=false,Deadline=self.Now()+LOAD_TIMEOUT}
 self.Bindings[parent]=b;self.Count+=1
 local good=pcall(P._commit,self,b)
 if not good then self:_release(parent,true);return false end
 return self.Bindings[parent]~=nil
end
function P:Draw(parent,key,enabled)
 if not self.Enabled or self.Stopped or not parent or type(key)~="string"or not self:_attached(parent)then return false end
 local row=self.Manifest.Icons[key]
 if type(row)~="table"or not integer(row.Page,1,2)or not integer(row.X,0,1023)or not integer(row.Y,0,1023)or row.W~=128 or row.H~=128 then self:_prune(parent);return false end
 local d=self.Desired[parent]
 if d and d.Key~=key then self:_release(parent,false);self.Blocked[parent]=nil end
 if not d and self.DesiredCount>=MAX_BINDINGS then return false end
 if not d then self.DesiredCount+=1;d={};self.Desired[parent]=d end
 d.Key=key;d.Row=row;d.Enabled=enabled~=false
 return self:_bind(parent,d)
end
local function removal(rows,parent,block)
 rows=rows or {};rows[#rows+1]={Parent=parent,Block=block};return rows
end
function P:Update()
 if self.Stopped or not self.Enabled then return end
 local now=self.Now();local scanned=self:_syncStatic(now);local remove=nil
 for parent,b in pairs(self.Bindings)do
  -- The whole attachment/readiness qualification stays protected; stable
  -- functions and arguments replace per-binding closures and nested pcalls.
  local ok,alive=pcall(bindingAlive,parent,b,self.Scope)
  if not ok or not alive then remove=removal(remove,parent,false)
  elseif not b.Ready then
   local good=pcall(P._commit,self,b)
   if not good or not b.Ready and now>=b.Deadline then remove=removal(remove,parent,true)end
  else
   local good,loaded=pcall(imageLoaded,b.Label)
   if not good then remove=removal(remove,parent,true)
   elseif not loaded then
    -- A previously verified image may transiently lose residency. Restore
    -- exact original visuals, keep one label, and allow the bounded normal
    -- load deadline to recover; persistent failures still block this page.
    restoreFallback(b);b.Ready=false;b.AppliedEnabled=nil;b.Deadline=now+LOAD_TIMEOUT
    local hidden=pcall(hideRaster,b.Label)
    if not hidden then remove=removal(remove,parent,true)end
   end
  end
 end
 if remove then for _,r in ipairs(remove)do self:_release(r.Parent,r.Block)end end
 -- Missing/late verified source has zero image work. Rebind a bounded
 -- eligible set only on the existing slow source scan, not every frame.
 if scanned then
  local prune={}
  for parent,d in pairs(self.Desired)do
   if not self:_attached(parent)then prune[#prune+1]=parent
   else
    local b=self.Bindings[parent]
    if not b or (self.Static[d.Row.Page]and b.Page~=self.Static[d.Row.Page])then self:_bind(parent,d)end
   end
  end
  for _,parent in ipairs(prune)do self:_prune(parent)end
 end
end
function P:Release(parent)self:_prune(parent)end
function P:Destroy()
 if self.Stopped then return end
 self.Stopped=true;self.Enabled=false
 local all={};for parent in pairs(self.Bindings)do all[#all+1]=parent end
 for _,parent in ipairs(all)do self:_release(parent,false)end
 for _,page in pairs(self.Dynamic)do destroy(page.Image);page.Image=nil;page.Content=nil;page.Ready=false end
 self.Static={};self.Dynamic={};self.Desired={};self.Blocked={};self.DesiredCount=0
end
return P
